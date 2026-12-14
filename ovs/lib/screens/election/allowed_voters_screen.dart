import 'package:flutter/material.dart';
import '../../core/constants/app_theme.dart';
import '../../core/services/voting_firebase_service.dart';
import '../../models/allowed_voter_model.dart';
import '../../widgets/custom_text_field.dart';

class AllowedVotersScreen extends StatefulWidget {
  final String electionCode;
  final String electionTitle;

  const AllowedVotersScreen({
    super.key,
    required this.electionCode,
    required this.electionTitle,
  });

  @override
  State<AllowedVotersScreen> createState() => _AllowedVotersScreenState();
}

class _AllowedVotersScreenState extends State<AllowedVotersScreen> {
  String _filter = 'ALL'; // ALL, VOTED, PENDING
  String _search = '';
  final _searchCtrl = TextEditingController();
  late final Stream<List<AllowedVoterModel>> _allowedStream;
  List<AllowedVoterModel>? _cachedVoters;

  @override
  void initState() {
    super.initState();
    _allowedStream = VotingFirebaseService.streamAllowedVoters(widget.electionCode);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _showAddSingleDialog() {
    final idCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Allow New Voter ID', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomTextField(
              controller: idCtrl,
              label: 'Employee or Student ID *',
              hint: 'e.g. EMP-105 or 22235103340',
              isUppercase: true,
              prefixIcon: Icons.badge_outlined,
            ),
            const SizedBox(height: 12),
            CustomTextField(
              controller: noteCtrl,
              label: 'Name / Label (Optional)',
              hint: 'e.g. Student Name or Dept',
              prefixIcon: Icons.person_outline,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final cleanId = idCtrl.text.trim().toUpperCase();
              if (cleanId.isEmpty) return;
              Navigator.pop(ctx);
              final res = await VotingFirebaseService.addAllowedVoters(
                widget.electionCode,
                [{'memberId': cleanId, 'note': noteCtrl.text.trim()}],
              );
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      res['success'] == true
                          ? 'Allowed ID $cleanId added!'
                          : (res['message'] ?? 'Failed'),
                    ),
                    backgroundColor: res['success'] == true ? AppTheme.success : AppTheme.danger,
                  ),
                );
              }
            },
            child: const Text('Add ID'),
          ),
        ],
      ),
    );
  }

  void _showBulkAddDialog() {
    final bulkCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bulk Paste Allowed IDs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste Employee IDs or Student IDs separated by commas, spaces, or new lines:',
              style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: bulkCtrl,
              maxLines: 5,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                hintText: '22235103326\n22235103327\nEMP-101, EMP-102',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final raw = bulkCtrl.text.trim();
              if (raw.isEmpty) return;
              final tokens = raw
                  .split(RegExp(r'[\s,;]+'))
                  .map((e) => e.trim().toUpperCase())
                  .where((e) => e.isNotEmpty)
                  .toList();
              Navigator.pop(ctx);
              final res = await VotingFirebaseService.addAllowedVoters(
                widget.electionCode,
                tokens.map((id) => {'memberId': id, 'note': ''}).toList(),
              );
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      res['success'] == true
                          ? 'Updated! ${res['total']} total IDs allowed.'
                          : (res['message'] ?? 'Failed'),
                    ),
                    backgroundColor: res['success'] == true ? AppTheme.success : AppTheme.danger,
                  ),
                );
              }
            },
            child: const Text('Allow All'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgLight,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Allowed Voter IDs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(
              'Code: ${widget.electionCode} • ${widget.electionTitle}',
              style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.playlist_add_rounded, color: AppTheme.primary),
            tooltip: 'Bulk Paste IDs',
            onPressed: _showBulkAddDialog,
          ),
          IconButton(
            icon: const Icon(Icons.person_add_alt_1_rounded, color: AppTheme.primary),
            tooltip: 'Add Single ID',
            onPressed: _showAddSingleDialog,
          ),
        ],
      ),
      body: StreamBuilder<List<AllowedVoterModel>>(
        stream: _allowedStream,
        initialData: _cachedVoters,
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            _cachedVoters = snapshot.data;
          }
          final data = snapshot.data ?? _cachedVoters;
          if (data == null && snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final all = data ?? [];
          final votedCount = all.where((v) => v.hasVoted).length;
          final pendingCount = all.length - votedCount;

          final filtered = all.where((v) {
            if (_filter == 'VOTED' && !v.hasVoted) return false;
            if (_filter == 'PENDING' && v.hasVoted) return false;
            if (_search.isNotEmpty) {
              final q = _search.toLowerCase();
              return v.memberId.toLowerCase().contains(q) || v.note.toLowerCase().contains(q);
            }
            return true;
          }).toList();

          return Column(
            children: [
              // Summary + Filter Chips
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                color: Colors.white,
                child: Column(
                  children: [
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (val) => setState(() => _search = val.trim()),
                      decoration: InputDecoration(
                        hintText: 'Search by Employee/Student ID or name...',
                        prefixIcon: const Icon(Icons.search, size: 19),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        filled: true,
                        fillColor: AppTheme.bgLight,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _filterChip('All (${all.length})', 'ALL'),
                        const SizedBox(width: 8),
                        _filterChip('Voted ($votedCount)', 'VOTED'),
                        const SizedBox(width: 8),
                        _filterChip('Pending ($pendingCount)', 'PENDING'),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.badge_outlined, size: 48, color: Colors.grey.shade400),
                            const SizedBox(height: 12),
                            const Text(
                              'No voter IDs match this filter',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textMuted),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: filtered.length,
                        itemBuilder: (ctx, idx) {
                          final v = filtered[idx];
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: v.hasVoted
                                    ? AppTheme.success.withValues(alpha: 0.12)
                                    : AppTheme.primary.withValues(alpha: 0.08),
                                child: Icon(
                                  v.hasVoted ? Icons.check_circle_rounded : Icons.schedule_rounded,
                                  color: v.hasVoted ? AppTheme.success : AppTheme.primary,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                v.memberId,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontFamily: 'monospace',
                                  fontSize: 14,
                                ),
                              ),
                              subtitle: Text(
                                v.hasVoted
                                    ? '${v.note.isNotEmpty ? "${v.note} • " : ""}Ballot Cast ✓ (Choice Private)'
                                    : (v.note.isNotEmpty ? v.note : 'Eligible • Has not voted yet'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: v.hasVoted ? AppTheme.success : AppTheme.textMuted,
                                ),
                              ),
                              trailing: v.hasVoted
                                  ? Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFDCFCE7),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Text(
                                        'VOTED',
                                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF15803D)),
                                      ),
                                    )
                                  : IconButton(
                                      icon: const Icon(Icons.delete_outline, color: AppTheme.danger, size: 20),
                                      tooltip: 'Remove ID',
                                      onPressed: () async {
                                        final ok = await VotingFirebaseService.removeAllowedVoter(
                                          widget.electionCode,
                                          v.memberId,
                                        );
                                        if (!ok && mounted) {
                                          ScaffoldMessenger.of(this.context).showSnackBar(
                                            const SnackBar(
                                              content: Text('Cannot remove an ID that has already voted.'),
                                              backgroundColor: AppTheme.danger,
                                            ),
                                          );
                                        }
                                      },
                                    ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddSingleDialog,
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Allow Voter ID', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _filterChip(String label, String key) {
    final selected = _filter == key;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: selected ? Colors.white : AppTheme.textMain)),
      selected: selected,
      selectedColor: AppTheme.primary,
      onSelected: (_) => setState(() => _filter = key),
    );
  }
}
