import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ovs/core/services/blockchain_service.dart';
import 'package:ovs/core/services/voting_firebase_service.dart';
import 'package:ovs/models/allowed_voter_model.dart';
import 'package:ovs/models/blockchain_model.dart';
import 'package:ovs/models/user_model.dart';
import 'package:ovs/providers/auth_provider.dart';
import 'package:ovs/providers/election_provider.dart';
import 'package:ovs/providers/voting_provider.dart';
import 'package:ovs/screens/auth/auth_screen.dart';

void main() {
  group('Blockchain Integrity & Tamper Resistance Tests', () {
    test('Genesis and mined ballot blocks pass full SHA-256 chain verification', () {
      final genesis = BlockchainBlock.createGenesisBlock(orgCode: 'V8K2P9');
      final block1 = BlockchainBlock.mineBlock(
        index: 1,
        previousHash: genesis.hash,
        voteData: {
          'type': 'SEALED_BALLOT',
          'electionCode': 'V8K2P9',
          'receiptCode': 'VOTE-112233AABBCCDD',
        },
        difficulty: 1,
      );

      final result = BlockchainService.verifyChainIntegrity([genesis, block1]);
      expect(result['isValid'], isTrue);
      expect(result['totalBlocks'], equals(2));
      expect(block1.hash.startsWith('0'), isTrue);
    });

    test('Tampering with block voteData invalidates blockchain audit', () {
      final genesis = BlockchainBlock.createGenesisBlock(orgCode: 'CR2026');
      final block1 = BlockchainBlock.mineBlock(
        index: 1,
        previousHash: genesis.hash,
        voteData: {
          'type': 'SEALED_BALLOT',
          'electionCode': 'CR2026',
          'receiptCode': 'VOTE-ORIGINAL123',
        },
        difficulty: 1,
      );

      final tamperedBlock1 = BlockchainBlock(
        index: block1.index,
        timestamp: block1.timestamp,
        previousHash: block1.previousHash,
        voteData: {
          'type': 'SEALED_BALLOT',
          'electionCode': 'CR2026',
          'receiptCode': 'VOTE-HACKED999',
        },
        nonce: block1.nonce,
        hash: block1.hash,
      );

      final result = BlockchainService.verifyChainIntegrity([genesis, tamperedBlock1]);
      expect(result['isValid'], isFalse);
      expect(result['tamperedBlock'], equals(1));
    });
  });

  group('Unified Election Parsing & Winner Resolution Tests', () {
    test('Parses active election, computes percentages, and identifies winner on conclusion', () {
      final now = DateTime.now();
      final model = VotingFirebaseService.parseElectionData(
        'CR8K2P',
        {
          'electionCode': 'CR8K2P',
          'title': 'CSE Batch 26 CR Election',
          'electionType': 'Class / CR Election',
          'category': 'Class Representative (CR)',
          'startTime': now.subtract(const Duration(hours: 3)).toIso8601String(),
          'endTime': now.subtract(const Duration(minutes: 1)).toIso8601String(),
          'totalVotes': 10,
          'allowedVoterCount': 12,
          'isManualClosed': false,
          'candidates': [
            {'id': 'cand_1', 'name': 'Ayesha', 'companyId': '22235103301', 'voteCount': 7},
            {'id': 'cand_2', 'name': 'Rafi', 'companyId': '22235103302', 'voteCount': 3},
          ],
        },
        hasVoted: true,
        receipt: 'VOTE-778899AABB',
        isUserAllowed: true,
      );

      expect(model.status, equals('COMPLETED'));
      expect(model.isTie, isFalse);
      expect(model.winner?.name, equals('Ayesha'));
      expect(model.winner?.votePercentage, closeTo(70.0, 0.01));
      expect(model.hasVoted, isTrue);
      expect(model.isUserAllowed, isTrue);
    });

    test('Detects tie cleanly when top candidates have equal votes', () {
      final now = DateTime.now();
      final model = VotingFirebaseService.parseElectionData(
        'HR2026',
        {
          'electionCode': 'HR2026',
          'title': 'HR Lead Poll',
          'category': 'HR Representative',
          'startTime': now.subtract(const Duration(hours: 2)).toIso8601String(),
          'endTime': now.subtract(const Duration(seconds: 10)).toIso8601String(),
          'totalVotes': 8,
          'candidates': [
            {'id': 'cand_1', 'name': 'Nabil', 'companyId': 'EMP1', 'voteCount': 4},
            {'id': 'cand_2', 'name': 'Sadia', 'companyId': 'EMP2', 'voteCount': 4},
          ],
        },
      );

      expect(model.status, equals('COMPLETED'));
      expect(model.isTie, isTrue);
      expect(model.winner, isNull);
    });

    test('Normalizes UserModel memberId and AllowedVoterModel IDs uppercase', () {
      final user = UserModel.fromJson({
        'uid': 'u123',
        'name': 'Takbir',
        'email': 'TAKBIR@GMAIL.COM',
        'memberId': ' emp-101 ',
        'idType': 'Employee ID',
      });
      final allowed = AllowedVoterModel.fromJson({'memberId': ' emp-101 ', 'hasVoted': false});

      expect(user.email, equals('takbir@gmail.com'));
      expect(user.memberId, equals('EMP-101'));
      expect(allowed.memberId, equals('EMP-101'));
    });
  });

  group('UI Widget Smoke Tests', () {
    testWidgets('AuthScreen renders Gmail login options and Employee/Student ID fields in create mode', (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider()),
            ChangeNotifierProvider(create: (_) => ElectionProvider()),
            ChangeNotifierProvider(create: (_) => VotingProvider()),
          ],
          child: const MaterialApp(home: AuthScreen()),
        ),
      );

      expect(find.text('Continue with Main Gmail (Google)'), findsOneWidget);
      expect(find.text('Create Account'), findsOneWidget);

      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();

      expect(find.text('Your Employee ID or Student ID'), findsOneWidget);
      expect(find.text('Employee ID'), findsAtLeastNWidgets(1));
      expect(find.text('Student ID'), findsAtLeastNWidgets(1));
    });
  });
}
