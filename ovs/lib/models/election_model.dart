import 'candidate_model.dart';

class ElectionModel {
  final String id; // Same as unique electionCode (uppercase)
  final String electionCode;
  final String title;
  final String electionType; // Company Election, Class / CR Election, etc.
  final String category; // HR Representative, Class Representative (CR), etc.
  final String organizationName;
  final String description;
  final String creatorUid;
  final String creatorName;
  final String creatorEmail;
  final DateTime startTime;
  final DateTime endTime;
  final List<CandidateModel> candidates;
  final int totalVotes;
  final int allowedVoterCount;
  final String status; // 'UPCOMING', 'ACTIVE', 'COMPLETED'
  final bool isManualClosed;
  final bool hasVoted;
  final String? voteReceipt;
  final bool isUserAllowed;
  final CandidateModel? winner;
  final bool isTie;

  ElectionModel({
    required this.id,
    required this.electionCode,
    required this.title,
    this.electionType = 'Company Election',
    required this.category,
    this.organizationName = '',
    this.description = '',
    this.creatorUid = '',
    this.creatorName = '',
    this.creatorEmail = '',
    required this.startTime,
    required this.endTime,
    required this.candidates,
    this.totalVotes = 0,
    this.allowedVoterCount = 0,
    required this.status,
    this.isManualClosed = false,
    this.hasVoted = false,
    this.voteReceipt,
    this.isUserAllowed = false,
    this.winner,
    this.isTie = false,
  });

  bool get isActive => status == 'ACTIVE';
  bool get isUpcoming => status == 'UPCOMING';
  bool get isCompleted => status == 'COMPLETED';

  Duration get remainingTime {
    final now = DateTime.now();
    if (now.isBefore(startTime)) {
      return startTime.difference(now);
    }
    if (now.isBefore(endTime) && !isManualClosed) {
      return endTime.difference(now);
    }
    return Duration.zero;
  }

  double get turnoutPercentage {
    if (allowedVoterCount <= 0) return 0;
    final pct = (totalVotes / allowedVoterCount) * 100;
    return pct > 100 ? 100 : pct;
  }
}
