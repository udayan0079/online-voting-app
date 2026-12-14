import 'package:flutter/material.dart';
import '../core/services/voting_firebase_service.dart';
import '../models/user_model.dart';

class AuthProvider extends ChangeNotifier {
  UserModel? _currentUser;
  bool _isLoading = false;
  String? _errorMessage;

  // Temporary pending data when Gmail is signed in but Employee/Student ID hasn't been entered yet
  String? _pendingUid;
  String? _pendingEmail;
  String? _pendingName;
  String? _pendingPhotoUrl;

  UserModel? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _currentUser != null && _currentUser!.hasCompleteProfile;
  bool get needsProfileSetup =>
      _pendingUid != null && (_currentUser == null || !_currentUser!.hasCompleteProfile);

  String? get pendingUid => _pendingUid;
  String? get pendingEmail => _pendingEmail;
  String? get pendingName => _pendingName;
  String? get pendingPhotoUrl => _pendingPhotoUrl;

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  /// Called on SplashScreen to restore active Gmail + profile session
  Future<String> restoreSession() async {
    final res = await VotingFirebaseService.restoreCurrentUser();
    if (res['authenticated'] == true) {
      if (res['needsProfileSetup'] == true) {
        _pendingUid = res['uid']?.toString();
        _pendingEmail = res['email']?.toString();
        _pendingName = res['name']?.toString();
        _pendingPhotoUrl = res['photoUrl']?.toString();
        _currentUser = null;
        notifyListeners();
        return 'NEEDS_PROFILE';
      } else {
        _currentUser = res['user'] as UserModel;
        _pendingUid = null;
        notifyListeners();
        return 'READY';
      }
    }
    _currentUser = null;
    _pendingUid = null;
    notifyListeners();
    return 'SIGNED_OUT';
  }

  /// Continue with Google (Main Gmail 1-Tap Sign-In)
  Future<String> signInWithGoogle() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final res = await VotingFirebaseService.signInWithGoogle();
    _isLoading = false;

    if (res['success'] == true) {
      if (res['needsProfileSetup'] == true) {
        _pendingUid = res['uid']?.toString();
        _pendingEmail = res['email']?.toString();
        _pendingName = res['name']?.toString();
        _pendingPhotoUrl = res['photoUrl']?.toString();
        notifyListeners();
        return 'NEEDS_PROFILE';
      } else {
        _currentUser = res['user'] as UserModel;
        _pendingUid = null;
        notifyListeners();
        return 'READY';
      }
    } else {
      if (res['canceled'] != true) {
        _errorMessage = res['message']?.toString() ?? 'Google sign-in failed.';
      }
      notifyListeners();
      return 'FAILED';
    }
  }

  /// Sign Up with Gmail, Password, and Employee/Student ID
  Future<bool> signUpWithGmail({
    required String fullName,
    required String email,
    required String password,
    required String memberId,
    required String idType,
    String organization = '',
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final res = await VotingFirebaseService.signUpWithGmail(
      fullName: fullName,
      email: email,
      password: password,
      memberId: memberId,
      idType: idType,
      organization: organization,
    );

    _isLoading = false;

    if (res['success'] == true) {
      _currentUser = res['user'] as UserModel;
      _pendingUid = null;
      notifyListeners();
      return true;
    } else {
      _errorMessage = res['message']?.toString() ?? 'Account creation failed.';
      notifyListeners();
      return false;
    }
  }

  /// Sign In with Gmail & Password
  Future<String> signInWithGmail({
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final res = await VotingFirebaseService.signInWithGmail(
      email: email,
      password: password,
    );

    _isLoading = false;

    if (res['success'] == true) {
      if (res['needsProfileSetup'] == true) {
        _pendingUid = res['uid']?.toString();
        _pendingEmail = res['email']?.toString();
        _pendingName = res['name']?.toString();
        _pendingPhotoUrl = res['photoUrl']?.toString();
        notifyListeners();
        return 'NEEDS_PROFILE';
      } else {
        _currentUser = res['user'] as UserModel;
        _pendingUid = null;
        notifyListeners();
        return 'READY';
      }
    } else {
      _errorMessage = res['message']?.toString() ?? 'Sign in failed.';
      notifyListeners();
      return 'FAILED';
    }
  }

  /// Complete or Update Employee/Student ID Profile
  Future<bool> saveProfile({
    required String fullName,
    required String memberId,
    required String idType,
    String organization = '',
  }) async {
    final uid = _currentUser?.uid ?? _pendingUid;
    final email = _currentUser?.email ?? _pendingEmail ?? '';
    final photoUrl = _currentUser?.photoUrl ?? _pendingPhotoUrl ?? '';

    if (uid == null || uid.isEmpty) {
      _errorMessage = 'Session expired. Please sign in again.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final res = await VotingFirebaseService.saveUserProfile(
      uid: uid,
      email: email,
      fullName: fullName,
      memberId: memberId,
      idType: idType,
      organization: organization,
      photoUrl: photoUrl,
    );

    _isLoading = false;

    if (res['success'] == true) {
      _currentUser = res['user'] as UserModel;
      _pendingUid = null;
      notifyListeners();
      return true;
    } else {
      _errorMessage = res['message']?.toString() ?? 'Could not save profile.';
      notifyListeners();
      return false;
    }
  }

  Future<Map<String, dynamic>> sendPasswordReset(String email) async {
    return await VotingFirebaseService.sendPasswordReset(email);
  }

  Future<void> logout() async {
    await VotingFirebaseService.signOut();
    _currentUser = null;
    _pendingUid = null;
    _pendingEmail = null;
    _pendingName = null;
    _pendingPhotoUrl = null;
    _errorMessage = null;
    notifyListeners();
  }
}
