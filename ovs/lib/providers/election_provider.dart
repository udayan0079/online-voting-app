import 'package:flutter/material.dart';
import '../core/services/voting_firebase_service.dart';
import '../models/election_model.dart';
import '../models/user_model.dart';

class ElectionProvider extends ChangeNotifier {
  bool _isLoading = false;
  String? _errorMessage;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  Stream<List<ElectionModel>> streamHostedElections(UserModel user) {
    return VotingFirebaseService.streamMyHostedElections(
      uid: user.uid,
      memberId: user.memberId,
    );
  }

  Stream<List<ElectionModel>> streamJoinedElections(UserModel user) {
    return VotingFirebaseService.streamJoinedElections(
      uid: user.uid,
      memberId: user.memberId,
    );
  }

  Stream<ElectionModel?> streamElectionDetail(String electionCode, UserModel user) {
    return VotingFirebaseService.streamElectionByCode(
      electionCode,
      uid: user.uid,
      memberId: user.memberId,
    );
  }

  Future<Map<String, dynamic>> searchElectionByCode(String code, {String? uid}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final res = await VotingFirebaseService.searchElectionByCode(code, currentUid: uid);
    _isLoading = false;
    if (res['success'] != true) {
      _errorMessage = res['message']?.toString();
    }
    notifyListeners();
    return res;
  }

  Future<Map<String, dynamic>> createElection({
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
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final res = await VotingFirebaseService.createElection(
      creator: creator,
      title: title,
      electionType: electionType,
      category: category,
      organizationName: organizationName,
      description: description,
      startTime: startTime,
      endTime: endTime,
      candidates: candidates,
      allowedVoters: allowedVoters,
    );

    _isLoading = false;
    if (res['success'] != true) {
      _errorMessage = res['message']?.toString();
    }
    notifyListeners();
    return res;
  }

  Future<bool> closeElectionEarly(String electionCode) async {
    return await VotingFirebaseService.closeElectionEarly(electionCode);
  }

  Future<bool> extendElectionTime(String electionCode, DateTime newEndTime) async {
    return await VotingFirebaseService.extendElectionTime(electionCode, newEndTime);
  }

  Future<bool> deleteElection(String electionCode) async {
    return await VotingFirebaseService.deleteElection(electionCode);
  }
}
