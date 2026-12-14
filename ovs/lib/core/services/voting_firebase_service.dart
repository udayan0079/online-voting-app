import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../models/allowed_voter_model.dart';
import '../../models/candidate_model.dart';
import '../../models/election_model.dart';
import '../../models/user_model.dart';
import '../storage/storage_service.dart';
import 'blockchain_service.dart';

class VotingFirebaseService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const String _androidWebClientId =
      '338602350872-677qqsv07vcp7bfdjavt3hh602hss6gh.apps.googleusercontent.com';
  static bool _googleInitialized = false;

  static Future<void> _ensureGoogleInit() async {
    if (!_googleInitialized) {
      await GoogleSignIn.instance.initialize(
        serverClientId: kIsWeb ? null : _androidWebClientId,
      );
      _googleInitialized = true;
    }
  }

  static String _generateReceipt(String electionCode, String uid, String candidateId) {
    final rand = Random.secure().nextInt(999999);
    final raw = '$electionCode-$uid-$candidateId-${DateTime.now().microsecondsSinceEpoch}-$rand';
    final hash = sha256.convert(utf8.encode(raw)).toString().substring(0, 14).toUpperCase();
    return 'VOTE-$hash';
  }

  static String _mapAuthError(Object e) {
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'user-not-found':
          return 'No account found with this Gmail address. Please create an account first.';
        case 'wrong-password':
        case 'invalid-credential':
          return 'Incorrect Gmail or password. Please try again.';
        case 'email-already-in-use':
          return 'An account already exists for this Gmail address. Please sign in instead.';
        case 'weak-password':
          return 'Password is too weak. Please enter at least 6 characters.';
        case 'invalid-email':
          return 'Please enter a valid Gmail address.';
        case 'operation-not-allowed':
        case 'configuration-not-found':
          return 'Firebase Authentication is not enabled yet in Firebase Console (smartvote-corp-2026 -> Authentication -> Sign-in method -> Enable Google & Email/Password).';
        case 'network-request-failed':
          return 'Network error. Please check your internet connection.';
        case 'too-many-requests':
          return 'Too many attempts. Please wait a moment and try again.';
        case 'popup-closed-by-user':
        case 'cancelled-popup-request':
          return 'Google sign-in popup was closed before completing.';
        case 'popup-blocked':
          return 'Browser blocked the Google sign-in popup. Please allow popups for localhost.';
        case 'unauthorized-domain':
          return 'Add this domain to Firebase Console -> Authentication -> Settings -> Authorized domains.';
        default:
          final msg = e.message ?? e.code;
          if (msg.contains('CONFIGURATION_NOT_FOUND')) {
            return 'Firebase Authentication is not enabled yet in Firebase Console (smartvote-corp-2026 -> Authentication -> Sign-in method -> Enable Google & Email/Password).';
          }
          return msg;
      }
    }
    final str = e.toString();
    if (str.contains('CONFIGURATION_NOT_FOUND')) {
      return 'Firebase Authentication is not enabled yet in Firebase Console (smartvote-corp-2026 -> Authentication -> Sign-in method -> Enable Google & Email/Password).';
    }
    return str;
  }

  // ---------------------------------------------------------------------------
  // AUTHENTICATION & USER PROFILE (GMAIL + EMPLOYEE / STUDENT ID)
  // ---------------------------------------------------------------------------

  static User? get currentFirebaseUser => _auth.currentUser;

  /// Fetch current user profile from Firestore if authenticated
  static Future<Map<String, dynamic>> restoreCurrentUser() async {
    try {
      final fbUser = _auth.currentUser;
      if (fbUser == null) {
        return {'authenticated': false};
      }

      final doc = await _db.collection('users').doc(fbUser.uid).get();
      if (!doc.exists || doc.data() == null) {
        return {
          'authenticated': true,
          'needsProfileSetup': true,
          'uid': fbUser.uid,
          'email': (fbUser.email ?? '').toLowerCase(),
          'name': fbUser.displayName ?? '',
          'photoUrl': fbUser.photoURL ?? '',
        };
      }

      final user = UserModel.fromJson({...doc.data()!, 'uid': fbUser.uid});
      if (!user.hasCompleteProfile) {
        return {
          'authenticated': true,
          'needsProfileSetup': true,
          'uid': fbUser.uid,
          'email': user.email.isNotEmpty ? user.email : (fbUser.email ?? '').toLowerCase(),
          'name': user.name.isNotEmpty ? user.name : (fbUser.displayName ?? ''),
          'photoUrl': user.photoUrl.isNotEmpty ? user.photoUrl : (fbUser.photoURL ?? ''),
        };
      }

      await StorageService.saveUser(user);
      await StorageService.saveToken('fb_${user.uid}');
      return {
        'authenticated': true,
        'needsProfileSetup': false,
        'user': user,
      };
    } catch (e) {
      final cached = StorageService.getUser();
      if (_auth.currentUser != null && cached != null && cached.hasCompleteProfile) {
        return {
          'authenticated': true,
          'needsProfileSetup': false,
          'user': cached,
        };
      }
      return {'authenticated': false, 'error': e.toString()};
    }
  }

  /// Continue with Google (Main Gmail Sign-In)
  static Future<Map<String, dynamic>> signInWithGoogle() async {
    try {
      final UserCredential userCred;

      if (kIsWeb) {
        // On Web browsers (Chrome/Edge), use Firebase Auth Google Popup directly
        // so no external google-signin-client_id meta tag is required.
        userCred = await _signInWithGoogleWebPopup();
      } else {
        // Always use native Google Sign-In / Credential Manager on mobile.
        // Never fall back to Firebase signInWithProvider(), because launching Chrome
        // Custom Tabs to firebaseapp.com/__/auth/handler triggers sessionStorage
        // "missing initial state" errors on storage-partitioned Android browsers.
        try {
          await _ensureGoogleInit();
          final googleUser = await GoogleSignIn.instance.authenticate(
            scopeHint: const ['email', 'profile'],
          );
          final idToken = googleUser.authentication.idToken;
          if (idToken == null || idToken.isEmpty) {
            return {
              'success': false,
              'message': 'Google Sign-In did not return an ID token. Please try again or use Gmail & Password below.',
            };
          }

          String? accessToken;
          try {
            final authz = await googleUser.authorizationClient.authorizationForScopes(
              const ['email', 'profile'],
            );
            accessToken = authz?.accessToken;
          } catch (_) {}

          final credential = GoogleAuthProvider.credential(
            idToken: idToken,
            accessToken: accessToken,
          );
          userCred = await _auth.signInWithCredential(credential);
        } on GoogleSignInException catch (gErr) {
          if (gErr.code == GoogleSignInExceptionCode.canceled ||
              gErr.code == GoogleSignInExceptionCode.interrupted) {
            return {'success': false, 'canceled': true, 'message': 'Google sign-in canceled.'};
          }
          return {'success': false, 'message': _mapGoogleSignInError(gErr)};
        }
      }

      final fbUser = userCred.user;
      if (fbUser == null) {
        return {'success': false, 'message': 'Google sign-in did not return a user account.'};
      }

      return await _resolveFirebaseUserResult(fbUser);
    } catch (e) {
      return {'success': false, 'message': _mapAuthError(e)};
    }
  }

  static String _mapGoogleSignInError(GoogleSignInException gErr) {
    final desc = (gErr.description ?? '').trim();
    final lower = desc.toLowerCase();
    if (lower.contains('no credential')) {
      return 'No Google account is available on this device for 1-tap sign-in. '
          'Please add a Gmail account in your phone Settings or sign in with Gmail & Password below.';
    }
    if (gErr.code == GoogleSignInExceptionCode.clientConfigurationError ||
        gErr.code == GoogleSignInExceptionCode.providerConfigurationError) {
      return 'Google Sign-In configuration error ($desc). Please verify Google provider is enabled in Firebase Console or use Gmail & Password.';
    }
    if (desc.isNotEmpty) {
      return 'Google Sign-In failed: $desc';
    }
    return 'Google Sign-In failed (${gErr.code.name}). Please try again.';
  }

  static Future<UserCredential> _signInWithGoogleWebPopup() async {
    final provider = GoogleAuthProvider();
    provider.addScope('email');
    provider.addScope('profile');
    provider.setCustomParameters({'prompt': 'select_account'});
    return await _auth.signInWithPopup(provider);
  }

  /// Create account with Gmail + Password + Employee/Student ID
  static Future<Map<String, dynamic>> signUpWithGmail({
    required String fullName,
    required String email,
    required String password,
    required String memberId,
    required String idType,
    String organization = '',
  }) async {
    try {
      final cleanEmail = email.trim().toLowerCase();
      final cleanName = fullName.trim();
      final cleanMemberId = memberId.trim().toUpperCase();

      final cred = await _auth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );

      final fbUser = cred.user;
      if (fbUser == null) {
        return {'success': false, 'message': 'Account creation failed.'};
      }

      await fbUser.updateDisplayName(cleanName);

      final userModel = UserModel(
        uid: fbUser.uid,
        name: cleanName,
        email: cleanEmail,
        memberId: cleanMemberId,
        idType: idType,
        organization: organization.trim(),
        photoUrl: fbUser.photoURL ?? '',
      );

      await _db.collection('users').doc(fbUser.uid).set({
        ...userModel.toJson(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await StorageService.saveUser(userModel);
      await StorageService.saveToken('fb_${fbUser.uid}');

      return {
        'success': true,
        'needsProfileSetup': false,
        'user': userModel,
      };
    } catch (e) {
      return {'success': false, 'message': _mapAuthError(e)};
    }
  }

  /// Sign in with Gmail + Password
  static Future<Map<String, dynamic>> signInWithGmail({
    required String email,
    required String password,
  }) async {
    try {
      final cleanEmail = email.trim().toLowerCase();
      final cred = await _auth.signInWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );

      final fbUser = cred.user;
      if (fbUser == null) {
        return {'success': false, 'message': 'Login failed.'};
      }

      return await _resolveFirebaseUserResult(fbUser);
    } catch (e) {
      return {'success': false, 'message': _mapAuthError(e)};
    }
  }

  static Future<Map<String, dynamic>> _resolveFirebaseUserResult(User fbUser) async {
    final doc = await _db.collection('users').doc(fbUser.uid).get();
    if (!doc.exists || doc.data() == null) {
      return {
        'success': true,
        'needsProfileSetup': true,
        'uid': fbUser.uid,
        'email': (fbUser.email ?? '').toLowerCase(),
        'name': fbUser.displayName ?? '',
        'photoUrl': fbUser.photoURL ?? '',
      };
    }

    final user = UserModel.fromJson({...doc.data()!, 'uid': fbUser.uid});
    if (!user.hasCompleteProfile) {
      return {
        'success': true,
        'needsProfileSetup': true,
        'uid': fbUser.uid,
        'email': user.email.isNotEmpty ? user.email : (fbUser.email ?? '').toLowerCase(),
        'name': user.name.isNotEmpty ? user.name : (fbUser.displayName ?? ''),
        'photoUrl': user.photoUrl.isNotEmpty ? user.photoUrl : (fbUser.photoURL ?? ''),
      };
    }

    await StorageService.saveUser(user);
    await StorageService.saveToken('fb_${user.uid}');
    return {
      'success': true,
      'needsProfileSetup': false,
      'user': user,
    };
  }

  /// Complete or update user's Employee / Student ID profile
  static Future<Map<String, dynamic>> saveUserProfile({
    required String uid,
    required String email,
    required String fullName,
    required String memberId,
    required String idType,
    String organization = '',
    String photoUrl = '',
  }) async {
    try {
      final cleanId = memberId.trim().toUpperCase();
      final cleanName = fullName.trim();
      final cleanEmail = email.trim().toLowerCase();

      if (cleanName.isEmpty || cleanId.isEmpty) {
        return {'success': false, 'message': 'Name and Employee/Student ID are required.'};
      }

      if (_auth.currentUser != null && _auth.currentUser!.displayName != cleanName) {
        try {
          await _auth.currentUser!.updateDisplayName(cleanName);
        } catch (_) {}
      }

      final user = UserModel(
        uid: uid,
        name: cleanName,
        email: cleanEmail,
        memberId: cleanId,
        idType: idType,
        organization: organization.trim(),
        photoUrl: photoUrl,
      );

      await _db.collection('users').doc(uid).set({
        ...user.toJson(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      await StorageService.saveUser(user);
      await StorageService.saveToken('fb_$uid');

      return {
        'success': true,
        'user': user,
      };
    } catch (e) {
      return {'success': false, 'message': 'Failed to save profile: $e'};
    }
  }

  static Future<Map<String, dynamic>> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
      return {
        'success': true,
        'message': 'Password reset link sent to ${email.trim().toLowerCase()}. Check your Gmail inbox or spam folder.',
      };
    } catch (e) {
      return {'success': false, 'message': _mapAuthError(e)};
    }
  }

  static Future<void> signOut() async {
    if (!kIsWeb) {
      try {
        await _ensureGoogleInit();
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    try {
      await _auth.signOut();
    } catch (_) {}
    await StorageService.clearSession();
  }

  // ---------------------------------------------------------------------------
  // ELECTION CREATION & UNIQUE ELECTION CODE GENERATION
  // ---------------------------------------------------------------------------

  static Future<String> _generateUniqueCode() async {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rand = Random.secure();

    for (int attempt = 0; attempt < 15; attempt++) {
      final buffer = StringBuffer();
      for (int i = 0; i < 6; i++) {
        buffer.write(chars[rand.nextInt(chars.length)]);
      }
      final code = buffer.toString();
      final doc = await _db.collection('elections').doc(code).get();
      if (!doc.exists) {
        return code;
      }
    }
    return 'SV${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
  }

  /// Create an election and generate a shareable Election Code
  static Future<Map<String, dynamic>> createElection({
    required UserModel creator,
    required String title,
    required String electionType,
    required String category,
    required String organizationName,
    required String description,
    required DateTime startTime,
    required DateTime endTime,
    required List<Map<String, dynamic>> candidates,
    required List<Map<String, String>> allowedVoters,
  }) async {
    try {
      if (candidates.length < 2) {
        return {'success': false, 'message': 'Please add at least 2 candidates.'};
      }

      if (allowedVoters.isEmpty) {
        return {'success': false, 'message': 'Please allow at least 1 Employee/Student ID to vote.'};
      }

      final electionCode = await _generateUniqueCode();
      final electionRef = _db.collection('elections').doc(electionCode);

      final formattedCandidates = candidates.asMap().entries.map((entry) {
        final idx = entry.key;
        final c = entry.value;
        return {
          'id': 'cand_${idx + 1}',
          'name': (c['name'] ?? '').toString().trim(),
          'companyId': (c['companyId'] ?? '').toString().trim().toUpperCase(),
          'photoUrl': (c['photoUrl'] ?? '').toString().trim(),
          'logoUrl': (c['logoUrl'] ?? '').toString().trim(),
          'symbolName': (c['symbolName'] ?? '').toString().trim(),
          'bio': (c['bio'] ?? '').toString().trim(),
          'voteCount': 0,
        };
      }).toList();

      // Deduplicate allowed voter IDs
      final Map<String, Map<String, String>> deduped = {};
      for (final v in allowedVoters) {
        final cleanId = (v['memberId'] ?? '').trim().toUpperCase();
        if (cleanId.isEmpty) continue;
        deduped[cleanId] = {
          'memberId': cleanId,
          'note': (v['note'] ?? '').trim(),
        };
      }

      if (deduped.isEmpty) {
        return {'success': false, 'message': 'Please enter valid Employee/Student IDs.'};
      }

      // 1. Write election main document
      await electionRef.set({
        'electionCode': electionCode,
        'title': title.trim(),
        'electionType': electionType.trim(),
        'category': category.trim(),
        'organizationName': organizationName.trim(),
        'description': description.trim(),
        'creatorUid': creator.uid,
        'creatorName': creator.name,
        'creatorEmail': creator.email,
        'creatorMemberId': creator.memberId,
        'startTime': Timestamp.fromDate(startTime),
        'endTime': Timestamp.fromDate(endTime),
        'candidates': formattedCandidates,
        'totalVotes': 0,
        'allowedVoterCount': deduped.length,
        'isManualClosed': false,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // 2. Write allowed_voters subcollection in chunked batches (max 400 per batch)
      final entries = deduped.values.toList();
      for (int i = 0; i < entries.length; i += 400) {
        final batch = _db.batch();
        final chunk = entries.sublist(i, i + 400 > entries.length ? entries.length : i + 400);
        for (final entry in chunk) {
          final voterDoc = electionRef.collection('allowed_voters').doc(entry['memberId']);
          batch.set(voterDoc, {
            'memberId': entry['memberId'],
            'note': entry['note'],
            'hasVoted': false,
            'addedAt': FieldValue.serverTimestamp(),
          });
        }
        await batch.commit();
      }

      // 3. Track in user's joined/created codes & cache
      await StorageService.addRecentElectionCode(electionCode);
      await _recordUserJoinedElection(creator.uid, electionCode);

      // 4. Initialize Blockchain Genesis Block asynchronously
      try {
        await BlockchainService.ensureGenesisBlock(electionCode);
      } catch (_) {}

      return {
        'success': true,
        'electionCode': electionCode,
        'message': 'Election created! Share code $electionCode with eligible voters.',
      };
    } catch (e) {
      return {'success': false, 'message': 'Failed to create election: $e'};
    }
  }

  static Future<void> _recordUserJoinedElection(String uid, String code) async {
    if (uid.isEmpty || code.isEmpty) return;
    try {
      await _db
          .collection('users')
          .doc(uid)
          .collection('joined_elections')
          .doc(code.trim().toUpperCase())
          .set({
        'electionCode': code.trim().toUpperCase(),
        'lastOpenedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // SEARCH & REAL-TIME ELECTION STREAMS
  // ---------------------------------------------------------------------------

  /// Search election by unique Election Code
  static Future<Map<String, dynamic>> searchElectionByCode(
    String code, {
    String? currentUid,
  }) async {
    try {
      final cleanCode = code.trim().toUpperCase().replaceAll(' ', '');
      if (cleanCode.isEmpty) {
        return {'success': false, 'message': 'Please enter an Election Code.'};
      }

      final doc = await _db.collection('elections').doc(cleanCode).get();
      if (!doc.exists || doc.data() == null) {
        return {
          'success': false,
          'message': 'No election found with code "$cleanCode". Check the code and try again.',
        };
      }

      await StorageService.addRecentElectionCode(cleanCode);
      if (currentUid != null && currentUid.isNotEmpty) {
        await _recordUserJoinedElection(currentUid, cleanCode);
      }

      return {
        'success': true,
        'electionCode': cleanCode,
      };
    } catch (e) {
      return {'success': false, 'message': 'Search error: $e'};
    }
  }

  /// Real-time stream of a single election (live vote counts, winner, eligibility, voted state)
  static Stream<ElectionModel?> streamElectionByCode(
    String electionCode, {
    required String uid,
    required String memberId,
  }) {
    final cleanCode = electionCode.trim().toUpperCase();
    final cleanMember = memberId.trim().toUpperCase();

    return _db.collection('elections').doc(cleanCode).snapshots().asyncMap((snap) async {
      if (!snap.exists || snap.data() == null) return null;
      return await _enrichElectionSnapshot(snap.id, snap.data()!, uid: uid, memberId: cleanMember);
    });
  }

  /// Real-time stream of elections hosted/created by the current user
  static Stream<List<ElectionModel>> streamMyHostedElections({
    required String uid,
    required String memberId,
  }) {
    return _db
        .collection('elections')
        .where('creatorUid', isEqualTo: uid)
        .snapshots()
        .asyncMap((snap) async {
      final list = <ElectionModel>[];
      for (final doc in snap.docs) {
        list.add(await _enrichElectionSnapshot(doc.id, doc.data(), uid: uid, memberId: memberId));
      }
      list.sort((a, b) => b.startTime.compareTo(a.startTime));
      return list;
    });
  }

  /// Real-time stream of joined / searched / created elections for Vote tab
  static Stream<List<ElectionModel>> streamJoinedElections({
    required String uid,
    required String memberId,
  }) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('joined_elections')
        .snapshots()
        .asyncMap((snap) async {
      final Set<String> codes = snap.docs.map((d) => d.id.toUpperCase()).toSet();
      codes.addAll(StorageService.getRecentElectionCodes());

      if (codes.isEmpty) return <ElectionModel>[];

      final list = <ElectionModel>[];
      for (final code in codes) {
        try {
          final elDoc = await _db.collection('elections').doc(code).get();
          if (elDoc.exists && elDoc.data() != null) {
            list.add(await _enrichElectionSnapshot(elDoc.id, elDoc.data()!, uid: uid, memberId: memberId));
          }
        } catch (_) {}
      }
      list.sort((a, b) => b.startTime.compareTo(a.startTime));
      return list;
    });
  }

  static Future<ElectionModel> _enrichElectionSnapshot(
    String id,
    Map<String, dynamic> data, {
    required String uid,
    required String memberId,
  }) async {
    final cleanMember = memberId.trim().toUpperCase();
    bool isAllowed = false;
    bool hasVoted = false;
    String? receipt;

    final elRef = _db.collection('elections').doc(id);

    if (cleanMember.isNotEmpty) {
      try {
        final allowedDoc = await elRef.collection('allowed_voters').doc(cleanMember).get();
        isAllowed = allowedDoc.exists;
      } catch (_) {}
    }

    if (uid.isNotEmpty) {
      try {
        final uidVote = await elRef.collection('votes_by_uid').doc(uid).get();
        if (uidVote.exists) {
          hasVoted = true;
          receipt = uidVote.data()?['receiptCode']?.toString();
        }
      } catch (_) {}
    }

    if (!hasVoted && cleanMember.isNotEmpty) {
      try {
        final memberVote = await elRef.collection('votes_by_member').doc(cleanMember).get();
        if (memberVote.exists) {
          hasVoted = true;
          receipt = memberVote.data()?['receiptCode']?.toString();
        }
      } catch (_) {}
    }

    return parseElectionData(
      id,
      data,
      hasVoted: hasVoted,
      receipt: receipt,
      isUserAllowed: isAllowed,
    );
  }

  static ElectionModel parseElectionData(
    String id,
    Map<String, dynamic> data, {
    bool hasVoted = false,
    String? receipt,
    bool isUserAllowed = false,
  }) {
    DateTime startTime = DateTime.now();
    if (data['startTime'] is Timestamp) {
      startTime = (data['startTime'] as Timestamp).toDate();
    } else if (data['startTime'] is String) {
      startTime = DateTime.tryParse(data['startTime']) ?? DateTime.now();
    }

    DateTime endTime = DateTime.now().add(const Duration(hours: 2));
    if (data['endTime'] is Timestamp) {
      endTime = (data['endTime'] as Timestamp).toDate();
    } else if (data['endTime'] is String) {
      endTime = DateTime.tryParse(data['endTime']) ?? DateTime.now();
    }

    final isManualClosed = data['isManualClosed'] == true;
    final now = DateTime.now();

    String status = 'UPCOMING';
    if (isManualClosed || !now.isBefore(endTime)) {
      status = 'COMPLETED';
    } else if (!now.isBefore(startTime)) {
      status = 'ACTIVE';
    }

    final rawCandidates = (data['candidates'] as List? ?? []);
    final totalVotes = (data['totalVotes'] is num)
        ? (data['totalVotes'] as num).toInt()
        : int.tryParse(data['totalVotes']?.toString() ?? '0') ?? 0;

    int maxVotes = -1;
    CandidateModel? winner;
    bool isTie = false;

    final candidates = rawCandidates.map((c) {
      final cMap = <String, dynamic>{};
      if (c is Map) {
        c.forEach((k, v) => cMap[k.toString()] = v);
      }
      final cand = CandidateModel.fromJson(cMap);
      final percentage = totalVotes > 0 ? (cand.voteCount / totalVotes) * 100 : 0.0;
      final enriched = CandidateModel(
        id: cand.id,
        name: cand.name,
        companyId: cand.companyId,
        photoUrl: cand.photoUrl,
        logoUrl: cand.logoUrl,
        symbolName: cand.symbolName,
        bio: cand.bio,
        voteCount: cand.voteCount,
        votePercentage: percentage,
      );

      if (cand.voteCount > maxVotes) {
        maxVotes = cand.voteCount;
        winner = enriched;
        isTie = false;
      } else if (cand.voteCount == maxVotes && maxVotes > 0) {
        isTie = true;
      }
      return enriched;
    }).toList();

    return ElectionModel(
      id: id,
      electionCode: (data['electionCode'] ?? id).toString().toUpperCase(),
      title: (data['title'] ?? 'Election').toString(),
      electionType: (data['electionType'] ?? 'Company Election').toString(),
      category: (data['category'] ?? 'General').toString(),
      organizationName: (data['organizationName'] ?? '').toString(),
      description: (data['description'] ?? '').toString(),
      creatorUid: (data['creatorUid'] ?? '').toString(),
      creatorName: (data['creatorName'] ?? '').toString(),
      creatorEmail: (data['creatorEmail'] ?? '').toString(),
      startTime: startTime,
      endTime: endTime,
      candidates: candidates,
      totalVotes: totalVotes,
      allowedVoterCount: (data['allowedVoterCount'] is num)
          ? (data['allowedVoterCount'] as num).toInt()
          : 0,
      status: status,
      isManualClosed: isManualClosed,
      hasVoted: hasVoted,
      voteReceipt: receipt,
      isUserAllowed: isUserAllowed,
      winner: totalVotes > 0 && !isTie ? winner : null,
      isTie: totalVotes > 0 ? isTie : false,
    );
  }

  // ---------------------------------------------------------------------------
  // ALLOWED VOTERS MANAGEMENT (PER ELECTION)
  // ---------------------------------------------------------------------------

  static Stream<List<AllowedVoterModel>> streamAllowedVoters(String electionCode) {
    final cleanCode = electionCode.trim().toUpperCase();
    return _db
        .collection('elections')
        .doc(cleanCode)
        .collection('allowed_voters')
        .snapshots()
        .map((snap) {
      final list = snap.docs.map((d) => AllowedVoterModel.fromJson(d.data())).toList();
      list.sort((a, b) => a.memberId.compareTo(b.memberId));
      return list;
    });
  }

  static Future<Map<String, dynamic>> addAllowedVoters(
    String electionCode,
    List<Map<String, String>> entries,
  ) async {
    try {
      final cleanCode = electionCode.trim().toUpperCase();
      final elRef = _db.collection('elections').doc(cleanCode);

      final Map<String, Map<String, String>> deduped = {};
      for (final item in entries) {
        final id = (item['memberId'] ?? '').trim().toUpperCase();
        if (id.isEmpty) continue;
        deduped[id] = {
          'memberId': id,
          'note': (item['note'] ?? '').trim(),
        };
      }

      if (deduped.isEmpty) {
        return {'success': false, 'message': 'No valid IDs provided.'};
      }

      final values = deduped.values.toList();
      for (int i = 0; i < values.length; i += 400) {
        final batch = _db.batch();
        final chunk = values.sublist(i, i + 400 > values.length ? values.length : i + 400);
        for (final entry in chunk) {
          final docRef = elRef.collection('allowed_voters').doc(entry['memberId']);
          batch.set(
            docRef,
            {
              'memberId': entry['memberId'],
              'note': entry['note'],
              'addedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
        }
        await batch.commit();
      }

      // Sync exact allowedVoterCount & touch updatedAt so active voter listeners refresh
      final allSnap = await elRef.collection('allowed_voters').get();
      await elRef.update({
        'allowedVoterCount': allSnap.docs.length,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      return {
        'success': true,
        'added': deduped.length,
        'total': allSnap.docs.length,
      };
    } catch (e) {
      return {'success': false, 'message': 'Error adding IDs: $e'};
    }
  }

  static Future<bool> removeAllowedVoter(String electionCode, String memberId) async {
    try {
      final cleanCode = electionCode.trim().toUpperCase();
      final cleanId = memberId.trim().toUpperCase();
      final elRef = _db.collection('elections').doc(cleanCode);

      final doc = await elRef.collection('allowed_voters').doc(cleanId).get();
      if (doc.exists && doc.data()?['hasVoted'] == true) {
        return false; // Cannot remove a voter who has already cast their ballot
      }

      await elRef.collection('allowed_voters').doc(cleanId).delete();
      final allSnap = await elRef.collection('allowed_voters').get();
      await elRef.update({
        'allowedVoterCount': allSnap.docs.length,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // ATOMIC VOTING & RECEIPT VERIFICATION
  // ---------------------------------------------------------------------------

  static Future<Map<String, dynamic>> castVote({
    required String electionCode,
    required String candidateId,
    required UserModel voter,
  }) async {
    try {
      final cleanCode = electionCode.trim().toUpperCase();
      final cleanMember = voter.memberId.trim().toUpperCase();
      if (cleanMember.isEmpty) {
        return {
          'success': false,
          'message': 'Please set your Employee ID or Student ID in your profile before voting.',
        };
      }

      final elRef = _db.collection('elections').doc(cleanCode);
      final allowedRef = elRef.collection('allowed_voters').doc(cleanMember);
      final uidVoteRef = elRef.collection('votes_by_uid').doc(voter.uid);
      final memberVoteRef = elRef.collection('votes_by_member').doc(cleanMember);

      final txResult = await _db.runTransaction((tx) async {
        final elSnap = await tx.get(elRef);
        if (!elSnap.exists || elSnap.data() == null) {
          return {'success': false, 'message': 'Election not found.'};
        }

        final data = elSnap.data()!;
        final startTime = (data['startTime'] as Timestamp).toDate();
        final endTime = (data['endTime'] as Timestamp).toDate();
        final isManualClosed = data['isManualClosed'] == true;
        final now = DateTime.now();

        if (isManualClosed || !now.isBefore(endTime)) {
          return {'success': false, 'message': 'Voting has ended for this election.'};
        }
        if (now.isBefore(startTime)) {
          return {'success': false, 'message': 'Voting has not started yet.'};
        }

        // Strict Whitelist Check: Creator MUST have allowed this Employee/Student ID
        final allowedSnap = await tx.get(allowedRef);
        if (!allowedSnap.exists) {
          return {
            'success': false,
            'message':
                'Access Denied: Your ID ($cleanMember) is not on the election creator\'s allowed voter list.',
          };
        }

        // Dual Anti-Double-Vote Lock (Gmail UID AND Employee/Student ID)
        final uidVoteSnap = await tx.get(uidVoteRef);
        if (uidVoteSnap.exists) {
          return {
            'success': false,
            'message': 'You have already voted in this election with this Gmail account.',
            'receipt': uidVoteSnap.data()?['receiptCode'],
          };
        }

        final memberVoteSnap = await tx.get(memberVoteRef);
        if (memberVoteSnap.exists) {
          return {
            'success': false,
            'message': 'A ballot has already been cast using ID $cleanMember.',
            'receipt': memberVoteSnap.data()?['receiptCode'],
          };
        }

        // Update candidate count
        final rawCandidates = List<Map<String, dynamic>>.from(
          (data['candidates'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
        );
        String candidateName = '';
        bool foundCandidate = false;

        for (final c in rawCandidates) {
          if (c['id'] == candidateId) {
            c['voteCount'] = ((c['voteCount'] as num?)?.toInt() ?? 0) + 1;
            candidateName = (c['name'] ?? '').toString();
            foundCandidate = true;
            break;
          }
        }

        if (!foundCandidate) {
          return {'success': false, 'message': 'Selected candidate not found.'};
        }

        final receipt = _generateReceipt(cleanCode, voter.uid, candidateId);
        final receiptRef = elRef.collection('receipts').doc(receipt);

        // 1. Update election tallies
        tx.update(elRef, {
          'candidates': rawCandidates,
          'totalVotes': FieldValue.increment(1),
          'updatedAt': FieldValue.serverTimestamp(),
        });

        // 2. Mark allowed voter participation
        tx.update(allowedRef, {
          'hasVoted': true,
          'votedAt': FieldValue.serverTimestamp(),
        });

        // 3. Record double-vote locks (secret ballot - no candidateId stored here!)
        tx.set(uidVoteRef, {
          'receiptCode': receipt,
          'memberId': cleanMember,
          'votedAt': FieldValue.serverTimestamp(),
        });
        tx.set(memberVoteRef, {
          'receiptCode': receipt,
          'uid': voter.uid,
          'votedAt': FieldValue.serverTimestamp(),
        });

        // 4. Write public verification receipt
        tx.set(receiptRef, {
          'receiptCode': receipt,
          'electionCode': cleanCode,
          'electionTitle': (data['title'] ?? 'Election').toString(),
          'votedAt': FieldValue.serverTimestamp(),
        });

        return {
          'success': true,
          'message': 'Vote cast successfully!',
          'receipt': receipt,
          'candidateName': candidateName,
          'electionTitle': (data['title'] ?? 'Election').toString(),
        };
      });

      if (txResult['success'] == true) {
        await StorageService.addRecentElectionCode(cleanCode);
        await _recordUserJoinedElection(voter.uid, cleanCode);

        // Append SHA-256 sealed block to election blockchain
        try {
          await BlockchainService.recordVoteBlock(
            electionCode: cleanCode,
            electionTitle: txResult['electionTitle']?.toString() ?? 'Election',
            receiptCode: txResult['receipt']?.toString() ?? '',
          );
        } catch (_) {}
      }

      return txResult;
    } catch (e) {
      return {'success': false, 'message': 'Voting error: $e'};
    }
  }

  /// Verify any receipt across a given election code or globally
  static Future<Map<String, dynamic>> verifyReceipt({
    required String receiptCode,
    String? electionCode,
  }) async {
    try {
      final cleanReceipt = receiptCode.trim().toUpperCase();
      if (cleanReceipt.isEmpty) {
        return {'success': false, 'message': 'Please enter a receipt code.'};
      }

      if (electionCode != null && electionCode.trim().isNotEmpty) {
        final cleanEl = electionCode.trim().toUpperCase();
        final doc = await _db
            .collection('elections')
            .doc(cleanEl)
            .collection('receipts')
            .doc(cleanReceipt)
            .get();

        if (doc.exists && doc.data() != null) {
          final data = doc.data()!;
          final votedAt = (data['votedAt'] as Timestamp?)?.toDate();
          return {
            'success': true,
            'message':
                'Verified! Receipt $cleanReceipt is sealed in election "${data['electionTitle']}" (Code: $cleanEl)${votedAt != null ? ' at ${votedAt.toLocal()}' : ''}.',
          };
        }
      }

      // Check across recent elections on this device
      for (final code in StorageService.getRecentElectionCodes()) {
        final doc = await _db
            .collection('elections')
            .doc(code)
            .collection('receipts')
            .doc(cleanReceipt)
            .get();
        if (doc.exists && doc.data() != null) {
          final data = doc.data()!;
          final votedAt = (data['votedAt'] as Timestamp?)?.toDate();
          return {
            'success': true,
            'message':
                'Verified! Receipt $cleanReceipt is sealed in election "${data['electionTitle']}" (Code: $code)${votedAt != null ? ' at ${votedAt.toLocal()}' : ''}.',
          };
        }
      }

      return {
        'success': false,
        'message':
            'Receipt "$cleanReceipt" was not found. Enter the Election Code alongside the receipt to check any election.',
      };
    } catch (e) {
      return {'success': false, 'message': 'Verification error: $e'};
    }
  }

  // ---------------------------------------------------------------------------
  // HOST CONTROLS: CLOSE EARLY / EXTEND / DELETE
  // ---------------------------------------------------------------------------

  static Future<bool> closeElectionEarly(String electionCode) async {
    try {
      await _db.collection('elections').doc(electionCode.trim().toUpperCase()).update({
        'isManualClosed': true,
        'endTime': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> extendElectionTime(String electionCode, DateTime newEndTime) async {
    try {
      await _db.collection('elections').doc(electionCode.trim().toUpperCase()).update({
        'isManualClosed': false,
        'endTime': Timestamp.fromDate(newEndTime),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> deleteElection(String electionCode) async {
    try {
      final cleanCode = electionCode.trim().toUpperCase();
      await _db.collection('elections').doc(cleanCode).delete();
      await StorageService.removeRecentElectionCode(cleanCode);
      return true;
    } catch (_) {
      return false;
    }
  }
}
