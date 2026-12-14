class AllowedVoterModel {
  final String memberId;
  final String note;
  final bool hasVoted;
  final DateTime? votedAt;

  AllowedVoterModel({
    required this.memberId,
    this.note = '',
    this.hasVoted = false,
    this.votedAt,
  });

  factory AllowedVoterModel.fromJson(Map<String, dynamic> json) {
    DateTime? votedTime;
    final rawVoted = json['votedAt'];
    if (rawVoted != null) {
      if (rawVoted is DateTime) {
        votedTime = rawVoted;
      } else {
        try {
          // Supports Firestore Timestamp .toDate() dynamically
          votedTime = (rawVoted as dynamic).toDate() as DateTime?;
        } catch (_) {
          votedTime = DateTime.tryParse(rawVoted.toString());
        }
      }
    }

    return AllowedVoterModel(
      memberId: (json['memberId'] ?? '').toString().trim().toUpperCase(),
      note: (json['note'] ?? '').toString(),
      hasVoted: json['hasVoted'] == true,
      votedAt: votedTime,
    );
  }
}
