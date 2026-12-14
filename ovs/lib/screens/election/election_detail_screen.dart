import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/constants/app_theme.dart';
import '../../models/candidate_model.dart';
import '../../models/election_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/election_provider.dart';
import '../../providers/voting_provider.dart';
import '../../widgets/candidate_tile.dart';
import '../../widgets/countdown_timer_widget.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/status_badge.dart';
import '../blockchain/blockchain_explorer_screen.dart';
import 'allowed_voters_screen.dart';

class ElectionDetailScreen extends StatefulWidget {
  final String electionCode;

  const ElectionDetailScreen({super.key, required this.electionCode});

  @override
  State<ElectionDetailScreen> createState() => _ElectionDetailScreenState();
}

class _ElectionDetailScreenState extends State<ElectionDetailScreen> {
  String? _selectedCandidateId;
  Timer? _statusRefreshTimer;
  Stream<ElectionModel?>? _electionStream;
  String? _streamKey;
  ElectionModel? _cachedElection;
  String? _lastComputedStatus;

  String _computeLiveStatus(ElectionModel el) {
    final now = DateTime.now();
    if (el.isManualClosed || !now.isBefore(el.endTime)) {
      return 'COMPLETED';
    } else if (!now.isBefore(el.startTime)) {
      return 'ACTIVE';
    }
    return 'UPCOMING';
  }

  @override
  void initState() {
    super.initState();
    // Silently watch status transitions (UPCOMING -> ACTIVE -> COMPLETED) without rebuilding until state actually changes
    _statusRefreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final current = _cachedElection;
      if (!mounted || current == null) return;
      final newStatus = _computeLiveStatus(current);
      if (newStatus != _lastComputedStatus) {
        setState(() {
          _lastComputedStatus = newStatus;
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final user = Provider.of<AuthProvider>(context).currentUser;
    if (user != null) {
      final newKey = '${widget.electionCode.toUpperCase()}_${user.uid}_${user.memberId}';
      if (_streamKey != newKey) {
        _streamKey = newKey;
        _electionStream = Provider.of<ElectionProvider>(context, listen: false)
            .streamElectionDetail(widget.electionCode, user);
      }
    }
  }

  @override
  void dispose() {
    _statusRefreshTimer?.cancel();
    super.dispose();
  }

  void _copyCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Election Code "$code" copied!'), duration: const Duration(seconds: 2)),
    );
  }

  void _shareElection(ElectionModel el) {
    Share.share(
      'Vote now in "${el.title}" (${el.category})!\nOpen SmartVote app and search Election Code: ${el.electionCode}',
    );
  }

  Future<void> _castVote(ElectionModel el) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    if (user == null) return;

    if (_selectedCandidateId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please tap on a candidate to select them first.'),
          backgroundColor: AppTheme.danger,
        ),
      );
      return;
    }

    final selectedCandidate = el.candidates.firstWhere((c) => c.id == _selectedCandidateId);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Confirm Secret Ballot', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('You are casting your official vote for:', style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.primary),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    selectedCandidate.name,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.primary),
                  ),
                  if (selectedCandidate.symbolName.isNotEmpty)
                    Text(
                      'Symbol: ${selectedCandidate.symbolName}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.accent),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Once cast, your vote is final and cryptographically sealed. Nobody can see who you voted for.',
              style: TextStyle(fontSize: 11.5, color: AppTheme.danger, height: 1.35),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cast Vote Now'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final votingProvider = Provider.of<VotingProvider>(context, listen: false);
    final res = await votingProvider.castVote(
      electionCode: el.electionCode,
      candidateId: selectedCandidate.id,
      voter: user,
    );

    if (!mounted) return;
    if (res['success'] == true) {
      final receipt = res['receipt']?.toString() ?? '';
      setState(() => _selectedCandidateId = null);
      _showVoteSuccessDialog(receipt, selectedCandidate.name, el.title);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Could not submit vote.'),
          backgroundColor: AppTheme.danger,
        ),
      );
    }
  }

  void _showVoteSuccessDialog(String receipt, String candidateName, String title) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: AppTheme.success.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.verified_rounded, color: AppTheme.success, size: 38),
            ),
            const SizedBox(height: 14),
            const Text(
              'Ballot Cast & Sealed!',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppTheme.textMain),
            ),
            const SizedBox(height: 6),
            Text(
              'Your secret vote for $candidateName in "$title" has been recorded live.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted, height: 1.4),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.bgLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                children: [
                  const Text('CRYPTOGRAPHIC RECEIPT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppTheme.textMuted)),
                  const SizedBox(height: 4),
                  SelectableText(
                    receipt,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'monospace',
                      color: AppTheme.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: receipt));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Receipt copied!'), duration: Duration(seconds: 2)),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 15),
                    label: const Text('Copy', style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('View Live Poll', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _closeEarly(ElectionModel el) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End Election & Announce Winner?'),
        content: const Text(
          'This will stop voting immediately and announce the official winner based on live vote counts.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('End & Announce'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await Provider.of<ElectionProvider>(context, listen: false).closeElectionEarly(el.electionCode);
    }
  }

  Future<void> _extendMinutes(ElectionModel el, int minutes) async {
    final base = el.endTime.isAfter(DateTime.now()) ? el.endTime : DateTime.now();
    await Provider.of<ElectionProvider>(context, listen: false).extendElectionTime(
      el.electionCode,
      base.add(Duration(minutes: minutes)),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Extended election by $minutes minutes!'), backgroundColor: AppTheme.success),
      );
    }
  }

  Future<void> _deleteElection(ElectionModel el) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Election?'),
        content: const Text('This removes the election from public search. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final ok = await Provider.of<ElectionProvider>(context, listen: false).deleteElection(el.electionCode);
      if (ok && mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final votingProvider = Provider.of<VotingProvider>(context);
    final user = auth.currentUser;

    if (user == null) {
      return const Scaffold(body: Center(child: Text('Please sign in first.')));
    }

    return Scaffold(
      backgroundColor: AppTheme.bgLight,
      appBar: AppBar(
        title: Text(
          'Code: ${widget.electionCode.toUpperCase()}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, fontFamily: 'monospace'),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy_rounded, size: 20),
            tooltip: 'Copy Election Code',
            onPressed: () => _copyCode(widget.electionCode.toUpperCase()),
          ),
        ],
      ),
      body: StreamBuilder<ElectionModel?>(
        stream: _electionStream,
        initialData: _cachedElection,
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            _cachedElection = snapshot.data;
          }

          final el = snapshot.data ?? _cachedElection;
          if (el == null && snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (el == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.search_off_rounded, size: 56, color: Colors.grey.shade400),
                    const SizedBox(height: 14),
                    const Text(
                      'Election Not Found',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Code "${widget.electionCode}" may have been deleted or entered incorrectly.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                    ),
                  ],
                ),
              ),
            );
          }

          // Re-compute live status cleanly against current local time
          final liveStatus = _computeLiveStatus(el);
          _lastComputedStatus = liveStatus;
          final isLive = liveStatus == 'ACTIVE';
          final isUpcoming = liveStatus == 'UPCOMING';
          final isCompleted = liveStatus == 'COMPLETED';

          final isHost = el.creatorUid == user.uid;
          final dateFmt = DateFormat('MMM dd, hh:mm a');

          // Keep ballot order fair while active; sort highest votes first when concluded
          final displayCandidates = List<CandidateModel>.from(el.candidates);
          if (isCompleted) {
            displayCandidates.sort((a, b) => b.voteCount.compareTo(a.voteCount));
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 44),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Status + Code Share Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              el.category.toUpperCase(),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.primary),
                            ),
                          ),
                          const Spacer(),
                          StatusBadge(status: liveStatus),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        el.title,
                        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: AppTheme.textMain),
                      ),
                      if (el.organizationName.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.apartment_rounded, size: 14, color: AppTheme.textMuted),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                el.organizationName,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textMuted),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (el.description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          el.description,
                          style: const TextStyle(fontSize: 13, color: AppTheme.textMuted, height: 1.4),
                        ),
                      ],
                      const Divider(height: 22),

                      // Shareable Code + Live Vote Count Row
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => _copyCode(el.electionCode),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: AppTheme.bgLight,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppTheme.border),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.qr_code_2_rounded, size: 18, color: AppTheme.primary),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        el.electionCode,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontFamily: 'monospace',
                                          fontSize: 14,
                                          color: AppTheme.primaryDark,
                                        ),
                                      ),
                                    ),
                                    const Icon(Icons.copy_rounded, size: 14, color: AppTheme.textMuted),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () => _shareElection(el),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            ),
                            icon: const Icon(Icons.share_rounded, size: 16),
                            label: const Text('Share', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),

                      // Live Timer & Turnout Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('LIVE VOTE COUNT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppTheme.textMuted)),
                              const SizedBox(height: 2),
                              Text(
                                '${el.totalVotes} / ${el.allowedVoterCount} Voted',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppTheme.primary),
                              ),
                            ],
                          ),
                          if (isLive)
                            CountdownTimerWidget(
                              targetTime: el.endTime,
                              label: 'Ends In',
                              onFinished: () {
                                if (mounted) setState(() {});
                              },
                            )
                          else if (isUpcoming)
                            CountdownTimerWidget(
                              targetTime: el.startTime,
                              label: 'Starts In',
                              onFinished: () {
                                if (mounted) setState(() {});
                              },
                            )
                          else
                            Text(
                              'Ended: ${dateFmt.format(el.endTime)}',
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.textMuted),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Winner Celebration Card (When Concluded!)
                if (isCompleted) ...[
                  _buildWinnerCard(el),
                  const SizedBox(height: 18),
                ],

                // Voter Eligibility Status Banner (Strict Allowed-ID Gate)
                if (!el.isUserAllowed)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.gpp_maybe_rounded, color: AppTheme.danger, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Access Restricted: Your ${user.idType} (${user.memberId}) is NOT on the host\'s allowed voter list. You can view live counts, but only allowed IDs can vote.',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF991B1B), height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (el.hasVoted)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFBBF7D0)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_rounded, color: AppTheme.success, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'You Have Voted ✓ (Secret Ballot Sealed)',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF166534)),
                              ),
                              if (el.voteReceipt != null && el.voteReceipt!.isNotEmpty)
                                InkWell(
                                  onTap: () {
                                    Clipboard.setData(ClipboardData(text: el.voteReceipt!));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Vote receipt copied!')),
                                    );
                                  },
                                  child: Text(
                                    'Receipt: ${el.voteReceipt} (Tap to copy)',
                                    style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace', color: Color(0xFF15803D)),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else if (isLive)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.verified_user_rounded, color: AppTheme.primary, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Verified Eligible (${user.memberId}): Tap a candidate below and cast your secret vote!',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.primary),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Candidates Header + Real-time Live Indicator
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isCompleted ? 'FINAL LIVE STANDINGS' : 'CANDIDATES & LIVE COUNTS',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: isLive ? AppTheme.success : AppTheme.textMuted,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isLive ? 'LIVE SYNC' : (isCompleted ? 'FINAL' : 'SCHEDULED'),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: isLive ? AppTheme.success : AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Candidate List (Interactive for Voting + Live Bars!)
                ...displayCandidates.map((cand) {
                  final canVote = isLive && el.isUserAllowed && !el.hasVoted;
                  final isWinner = isCompleted && !el.isTie && el.winner?.id == cand.id;
                  return CandidateTile(
                    candidate: cand,
                    isSelected: _selectedCandidateId == cand.id,
                    isWinner: isWinner,
                    showResults: true, // Always displays live vote counts cleanly!
                    onTap: canVote
                        ? () => setState(() => _selectedCandidateId = cand.id)
                        : null,
                  );
                }),

                // Sticky Cast Vote CTA when eligible and active
                if (isLive && el.isUserAllowed && !el.hasVoted) ...[
                  const SizedBox(height: 10),
                  CustomButton(
                    text: 'Cast My Secret Vote',
                    icon: Icons.how_to_vote_rounded,
                    isLoading: votingProvider.isCasting,
                    onPressed: () => _castVote(el),
                  ),
                ],

                // Audit Blockchain Explorer Shortcut
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => BlockchainExplorerScreen(electionCode: el.electionCode),
                      ),
                    );
                  },
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: const Text('Inspect Cryptographic Blockchain Ledger'),
                ),

                // Host Management Controls (Visible ONLY to the Election Creator!)
                if (isHost) ...[
                  const SizedBox(height: 24),
                  const Text(
                    'HOST CONTROLS (CREATOR ONLY)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.primary, letterSpacing: 0.5),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppTheme.primary.withValues(alpha: 0.25)),
                    ),
                    child: Column(
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.badge_outlined, color: AppTheme.primary),
                          ),
                          title: Text(
                            'Manage Allowed Voter IDs (${el.allowedVoterCount})',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          subtitle: const Text(
                            'Allow new Employee/Student IDs or track who voted',
                            style: TextStyle(fontSize: 12),
                          ),
                          trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => AllowedVotersScreen(
                                  electionCode: el.electionCode,
                                  electionTitle: el.title,
                                ),
                              ),
                            );
                          },
                        ),
                        if (!isCompleted) ...[
                          const Divider(),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _extendMinutes(el, 30),
                                  icon: const Icon(Icons.more_time_rounded, size: 16),
                                  label: const Text('+30 Min', style: TextStyle(fontSize: 12)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
                                  onPressed: () => _closeEarly(el),
                                  icon: const Icon(Icons.stop_circle_outlined, size: 16),
                                  label: const Text('End & Winner', style: TextStyle(fontSize: 12)),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const Divider(),
                        TextButton.icon(
                          onPressed: () => _deleteElection(el),
                          icon: const Icon(Icons.delete_outline, color: AppTheme.danger, size: 18),
                          label: const Text('Delete This Election', style: TextStyle(color: AppTheme.danger, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildWinnerCard(ElectionModel el) {
    final winner = el.winner;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F172A), Color(0xFF1E3A8A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.2),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.amber, width: 2),
            ),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: (winner != null && !el.isTie && winner.photoUrl.isNotEmpty)
                ? _buildWinnerPhoto(winner.photoUrl)
                : const Icon(Icons.emoji_events_rounded, color: Colors.amber, size: 36),
          ),
          const SizedBox(height: 12),
          const Text(
            'OFFICIAL WINNER ANNOUNCEMENT',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.amber, letterSpacing: 1),
          ),
          const SizedBox(height: 6),
          Text(
            el.totalVotes == 0
                ? 'No Ballots Recorded'
                : (el.isTie ? 'TIE BETWEEN TOP CANDIDATES!' : (winner?.name ?? 'Winner')),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
          ),
          if (winner != null && !el.isTie && el.totalVotes > 0) ...[
            const SizedBox(height: 6),
            Text(
              '${winner.symbolName.isNotEmpty ? "Symbol: ${winner.symbolName} • " : ""}${winner.voteCount} Votes (${winner.votePercentage.toStringAsFixed(1)}%)',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white70),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWinnerPhoto(String src) {
    try {
      if (src.startsWith('data:image') || src.contains(';base64,')) {
        final b64 = src.contains(';base64,') ? src.split(';base64,').last : src;
        return Image.memory(base64Decode(b64), width: 68, height: 68, fit: BoxFit.cover, gaplessPlayback: true);
      }
      if (src.startsWith('http')) {
        return Image.network(src, width: 68, height: 68, fit: BoxFit.cover, gaplessPlayback: true);
      }
      return Image.memory(base64Decode(src), width: 68, height: 68, fit: BoxFit.cover, gaplessPlayback: true);
    } catch (_) {
      return const Icon(Icons.emoji_events_rounded, color: Colors.amber, size: 36);
    }
  }
}
