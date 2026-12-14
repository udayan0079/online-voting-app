import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/blockchain_model.dart';

class BlockchainService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Stream real-time blockchain blocks for an election
  static Stream<List<BlockchainBlock>> streamChain(String electionCode) {
    final cleanCode = electionCode.trim().toUpperCase();
    return _db
        .collection('elections')
        .doc(cleanCode)
        .collection('blockchain')
        .orderBy('index', descending: false)
        .snapshots()
        .map((snapshot) {
      if (snapshot.docs.isEmpty) {
        return [];
      }
      return snapshot.docs.map((doc) => BlockchainBlock.fromJson(doc.data())).toList();
    });
  }

  /// Ensure Genesis Block exists for an election
  static Future<BlockchainBlock> ensureGenesisBlock(String electionCode) async {
    final cleanCode = electionCode.trim().toUpperCase();
    final genesisDoc = await _db
        .collection('elections')
        .doc(cleanCode)
        .collection('blockchain')
        .doc('block_0')
        .get();

    if (genesisDoc.exists && genesisDoc.data() != null) {
      return BlockchainBlock.fromJson(genesisDoc.data()!);
    }

    final genesisBlock = BlockchainBlock.createGenesisBlock(orgCode: cleanCode);
    await _db
        .collection('elections')
        .doc(cleanCode)
        .collection('blockchain')
        .doc('block_0')
        .set(genesisBlock.toJson());

    return genesisBlock;
  }

  /// Mine and append a cryptographically sealed ballot block
  static Future<BlockchainBlock> recordVoteBlock({
    required String electionCode,
    required String electionTitle,
    required String receiptCode,
  }) async {
    final cleanCode = electionCode.trim().toUpperCase();
    await ensureGenesisBlock(cleanCode);

    final latestDocs = await _db
        .collection('elections')
        .doc(cleanCode)
        .collection('blockchain')
        .orderBy('index', descending: true)
        .limit(1)
        .get();

    final BlockchainBlock latestBlock = latestDocs.docs.isNotEmpty
        ? BlockchainBlock.fromJson(latestDocs.docs.first.data())
        : await ensureGenesisBlock(cleanCode);

    final newIndex = latestBlock.index + 1;
    // Anonymized secret ballot block payload (no candidate or voter identity exposed)
    final voteData = {
      'type': 'SEALED_BALLOT',
      'electionCode': cleanCode,
      'electionTitle': electionTitle,
      'receiptCode': receiptCode,
    };

    final newBlock = BlockchainBlock.mineBlock(
      index: newIndex,
      previousHash: latestBlock.hash,
      voteData: voteData,
      difficulty: 1,
    );

    await _db
        .collection('elections')
        .doc(cleanCode)
        .collection('blockchain')
        .doc('block_$newIndex')
        .set(newBlock.toJson());

    return newBlock;
  }

  /// Verifies unbroken SHA-256 hash chain across all blocks
  static Map<String, dynamic> verifyChainIntegrity(List<BlockchainBlock> chain) {
    if (chain.isEmpty) {
      return {
        'isValid': true,
        'totalBlocks': 0,
        'message': 'Blockchain ledger initialized. Ready for incoming ballots.',
        'tamperedBlock': -1,
      };
    }

    final genesis = chain[0];
    if (genesis.index != 0 || !genesis.isValid()) {
      return {
        'isValid': false,
        'totalBlocks': chain.length,
        'message': 'Genesis Block (#0) failed hash verification!',
        'tamperedBlock': 0,
      };
    }

    for (int i = 1; i < chain.length; i++) {
      final current = chain[i];
      final previous = chain[i - 1];

      if (!current.isValid()) {
        return {
          'isValid': false,
          'totalBlocks': chain.length,
          'message': 'Block #${current.index} hash mismatch detected!',
          'tamperedBlock': current.index,
        };
      }

      if (current.previousHash != previous.hash) {
        return {
          'isValid': false,
          'totalBlocks': chain.length,
          'message': 'Chain link broken between Block #${previous.index} and Block #${current.index}.',
          'tamperedBlock': current.index,
        };
      }
    }

    return {
      'isValid': true,
      'totalBlocks': chain.length,
      'message': 'All ${chain.length} blocks verified intact with SHA-256 cryptographic hashes.',
      'tamperedBlock': -1,
    };
  }
}
