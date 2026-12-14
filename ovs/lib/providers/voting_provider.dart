import 'package:flutter/material.dart';
import '../core/services/voting_firebase_service.dart';
import '../models/user_model.dart';

class VotingProvider extends ChangeNotifier {
  bool _isCasting = false;
  String? _errorMessage;

  bool get isCasting => _isCasting;
  String? get errorMessage => _errorMessage;

  Future<Map<String, dynamic>> castVote({
    required String electionCode,
    required String candidateId,
    required UserModel voter,
  }) async {
    _isCasting = true;
    _errorMessage = null;
    notifyListeners();

    final res = await VotingFirebaseService.castVote(
      electionCode: electionCode,
      candidateId: candidateId,
      voter: voter,
    );

    _isCasting = false;
    if (res['success'] != true) {
      _errorMessage = res['message']?.toString();
    }
    notifyListeners();
    return res;
  }

  Future<Map<String, dynamic>> verifyReceipt({
    required String receiptCode,
    String? electionCode,
  }) async {
    return await VotingFirebaseService.verifyReceipt(
      receiptCode: receiptCode,
      electionCode: electionCode,
    );
  }
}
