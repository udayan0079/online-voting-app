import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/app_theme.dart';
import '../../models/election_model.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/election_provider.dart';
import '../../providers/voting_provider.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/status_badge.dart';
import '../admin/admin_ai_chatbot_screen.dart';
import '../auth/auth_screen.dart';
import '../election/allowed_voters_screen.dart';
import '../election/create_election_screen.dart';
import '../election/election_detail_screen.dart';
import '../help/how_to_use_screen.dart';

class MainHomeScreen extends StatefulWidget {
  const MainHomeScreen({super.key});

  @override
  State<MainHomeScreen> createState() => _MainHomeScreenState();
}

class _MainHomeScreenState extends State<MainHomeScreen> {
  int _tabIndex = 0;
  final _searchCodeCtrl = TextEditingController();

  Stream<List<ElectionModel>>? _joinedStream;
  Stream<List<ElectionModel>>? _hostedStream;
  String? _cachedUserKey;
  List<ElectionModel>? _cachedJoined;
  List<ElectionModel>? _cachedHosted;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final user = Provider.of<AuthProvider>(context).currentUser;
    if (user != null) {
      final key = '${user.uid}_${user.memberId}';
      if (_cachedUserKey != key) {
        _cachedUserKey = key;
        final electionProvider = Provider.of<ElectionProvider>(context, listen: false);
        _joinedStream = electionProvider.streamJoinedElections(user);
        _hostedStream = electionProvider.streamHostedElections(user);
      }
    }
  }

  void _refreshStreamsSilently() {
    final user = Provider.of<AuthProvider>(context, listen: false).currentUser;
    if (user == null) return;
    final electionProvider = Provider.of<ElectionProvider>(context, listen: false);
    setState(() {
      _joinedStream = electionProvider.streamJoinedElections(user);
      _hostedStream = electionProvider.streamHostedElections(user);
    });
  }

  @override
  void dispose() {
    _searchCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchAndOpenElection() async {
    final code = _searchCodeCtrl.text.trim().toUpperCase();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter an Election Code (e.g. V8K2P9).'),
          backgroundColor: AppTheme.danger,
        ),
      );
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final electionProvider = Provider.of<ElectionProvider>(context, listen: false);
    final res = await electionProvider.searchElectionByCode(code, uid: auth.currentUser?.uid);

    if (!mounted) return;
    if (res['success'] == true) {
      FocusScope.of(context).unfocus();
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ElectionDetailScreen(electionCode: res['electionCode'].toString()),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Election code not found.'),
          backgroundColor: AppTheme.danger,
        ),
      );
    }
  }

  void _showEditProfileDialog(UserModel user) {
    final nameCtrl = TextEditingController(text: user.name);
    final idCtrl = TextEditingController(text: user.memberId);
    final orgCtrl = TextEditingController(text: user.organization);
    String idType = user.idType;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: const Text('Update Your Profile & ID', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CustomTextField(
                  controller: nameCtrl,
                  label: 'Full Name',
                  prefixIcon: Icons.person_outline,
                ),
                const SizedBox(height: 12),
                const Text('ID Type', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Employee ID', style: TextStyle(fontSize: 12)),
                        selected: idType == 'Employee ID',
                        onSelected: (_) => setModalState(() => idType = 'Employee ID'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Student ID', style: TextStyle(fontSize: 12)),
                        selected: idType == 'Student ID',
                        onSelected: (_) => setModalState(() => idType = 'Student ID'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                CustomTextField(
                  controller: idCtrl,
                  label: idType,
                  isUppercase: true,
                  prefixIcon: Icons.badge_outlined,
                ),
                const SizedBox(height: 10),
                CustomTextField(
                  controller: orgCtrl,
                  label: 'Company / University / Batch',
                  prefixIcon: Icons.apartment_rounded,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty || idCtrl.text.trim().isEmpty) return;
                final auth = Provider.of<AuthProvider>(context, listen: false);
                Navigator.pop(ctx);
                final ok = await auth.saveProfile(
                  fullName: nameCtrl.text,
                  memberId: idCtrl.text,
                  idType: idType,
                  organization: orgCtrl.text,
                );
                if (mounted) {
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    SnackBar(
                      content: Text(ok ? 'Profile updated!' : (auth.errorMessage ?? 'Update failed')),
                      backgroundColor: ok ? AppTheme.success : AppTheme.danger,
                    ),
                  );
                }
              },
              child: const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  void _showVerifyReceiptDialog() {
    final receiptCtrl = TextEditingController();
    final electionCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Verify Vote Receipt', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomTextField(
              controller: receiptCtrl,
              label: 'Receipt Code *',
              hint: 'VOTE-XXXXXXXX',
              isUppercase: true,
              prefixIcon: Icons.receipt_long_outlined,
            ),
            const SizedBox(height: 12),
            CustomTextField(
              controller: electionCtrl,
              label: 'Election Code (Optional)',
              hint: 'e.g. V8K2P9',
              isUppercase: true,
              prefixIcon: Icons.qr_code_2_rounded,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (receiptCtrl.text.trim().isEmpty) return;
              final votingProvider = Provider.of<VotingProvider>(context, listen: false);
              final res = await votingProvider.verifyReceipt(
                receiptCode: receiptCtrl.text,
                electionCode: electionCtrl.text,
              );
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              if (!mounted) return;
              showDialog(
                context: context,
                builder: (rCtx) => AlertDialog(
                  title: Row(
                    children: [
                      Icon(
                        res['success'] == true ? Icons.verified_rounded : Icons.error_outline_rounded,
                        color: res['success'] == true ? AppTheme.success : AppTheme.danger,
                      ),
                      const SizedBox(width: 8),
                      Text(res['success'] == true ? 'Receipt Verified' : 'Not Found'),
                    ],
                  ),
                  content: Text(res['message'] ?? ''),
                  actions: [
                    ElevatedButton(onPressed: () => Navigator.pop(rCtx), child: const Text('OK')),
                  ],
                ),
              );
            },
            child: const Text('Verify'),
          ),
        ],
      ),
    );
  }

  void _showPrivacyPolicySheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => const Padding(
        padding: EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Privacy & Election Security Policy', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            SizedBox(height: 10),
            Text(
              '• Gmail & ID Verification: Your Gmail and Employee/Student ID are used strictly to verify eligibility for elections you join or host.\n'
              '• Secret Ballot Protection: Votes are tallied anonymously on Cloud Firestore. Election creators only see whether an ID voted, never which candidate was selected.\n'
              '• One Person, One Vote: Dual anti-double-vote locks enforce strictly one vote per Gmail account and per Employee/Student ID.\n'
              '• Tamper-Evident Ledger: Every ballot is sealed with a SHA-256 cryptographic receipt and block hash.',
              style: TextStyle(fontSize: 13, color: AppTheme.textMuted, height: 1.5),
            ),
            SizedBox(height: 18),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmSignOut() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    await auth.logout();
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AuthScreen()),
        (_) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final user = auth.currentUser;

    if (user == null) {
      return const AuthScreen();
    }

    return Scaffold(
      backgroundColor: AppTheme.bgLight,
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppTheme.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.how_to_vote_rounded, color: Colors.white, size: 19),
            ),
            const SizedBox(width: 10),
            const Text(AppConstants.appName),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.smart_toy_outlined, color: AppTheme.accentIndigo),
            tooltip: 'AI Support Assistant',
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminAiChatbotScreen()));
            },
          ),
          IconButton(
            icon: const Icon(Icons.menu_book_rounded, color: AppTheme.primary),
            tooltip: 'How to Use',
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const HowToUseScreen()));
            },
          ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          _buildVoteTab(user),
          _buildHostTab(user),
          _buildProfileTab(user),
        ],
      ),
      floatingActionButton: _tabIndex == 1
          ? FloatingActionButton.extended(
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateElectionScreen()));
              },
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('New Election', style: TextStyle(fontWeight: FontWeight.w700)),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        backgroundColor: Colors.white,
        indicatorColor: AppTheme.primary.withValues(alpha: 0.12),
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.search_rounded),
            selectedIcon: Icon(Icons.search_rounded, color: AppTheme.primary),
            label: 'Vote & Join',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_box_outlined),
            selectedIcon: Icon(Icons.add_box_rounded, color: AppTheme.primary),
            label: 'Host Election',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded, color: AppTheme.primary),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TAB 1: SEARCH ELECTION BY CODE & LIVE PARTICIPATED POLLS
  // ---------------------------------------------------------------------------
  Widget _buildVoteTab(UserModel user) {
    return RefreshIndicator(
      onRefresh: () async {
        _refreshStreamsSilently();
        await Future.delayed(const Duration(milliseconds: 300));
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 36),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // User Verified ID Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: AppTheme.primary.withValues(alpha: 0.12),
                  child: Text(
                    user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U',
                    style: const TextStyle(fontWeight: FontWeight.w800, color: AppTheme.primary),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.name,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${user.idType}: ${user.memberId}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.success),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.receipt_long_outlined, size: 20, color: AppTheme.primary),
                  tooltip: 'Verify Receipt',
                  onPressed: _showVerifyReceiptDialog,
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Hero Search Election by Code Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F172A), Color(0xFF1E3A8A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primary.withValues(alpha: 0.22),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Join Election by Code',
                  style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Enter the 6-character code shared by your company or CR host to vote & watch live results.',
                  style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.35),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _searchCodeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
                    UpperCaseTextFormatter(),
                  ],
                  onSubmitted: (_) => _searchAndOpenElection(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    fontFamily: 'monospace',
                    letterSpacing: 2,
                  ),
                  decoration: InputDecoration(
                    hintText: 'ENTER CODE (E.G. V8K2P9)',
                    hintStyle: const TextStyle(fontSize: 13, letterSpacing: 0.5, fontFamily: null),
                    prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.primary),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 12),
                Selector<ElectionProvider, bool>(
                  selector: (_, provider) => provider.isLoading,
                  builder: (context, isSearching, _) {
                    return SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.success,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: isSearching ? null : _searchAndOpenElection,
                        icon: isSearching
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.arrow_forward_rounded, size: 19),
                        label: Text(
                          isSearching ? 'Searching...' : 'Find & Open Live Election',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          const Text(
            'RECENT & JOINED ELECTIONS',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6),
          ),
          const SizedBox(height: 10),

          StreamBuilder<List<ElectionModel>>(
            stream: _joinedStream,
            initialData: _cachedJoined,
            builder: (context, snapshot) {
              if (snapshot.hasData) {
                _cachedJoined = snapshot.data;
              }
              final list = snapshot.data ?? _cachedJoined;
              if (list == null && snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final items = list ?? [];
              if (items.isEmpty) {
                return EmptyStateWidget(
                  icon: Icons.how_to_vote_outlined,
                  title: 'No Joined Elections Yet',
                  subtitle: 'Search any Election Code above or create your own Company / CR election in the Host tab!',
                  buttonText: 'Create My First Election',
                  onButtonPressed: () => setState(() => _tabIndex = 1),
                );
              }
              return Column(
                children: items.map((el) => _buildElectionCard(el, isHostView: false)).toList(),
              );
            },
          ),
        ],
      ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TAB 2: HOST / CREATE ELECTIONS
  // ---------------------------------------------------------------------------
  Widget _buildHostTab(UserModel user) {
    return RefreshIndicator(
      onRefresh: () async {
        _refreshStreamsSilently();
        await Future.delayed(const Duration(milliseconds: 300));
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 86),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Host Any Election',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppTheme.textMain),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Set up Company HR polls, University CR elections, or Club votes in minutes. You control exactly which Employee/Student IDs can vote.',
                    style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  CustomButton(
                    text: 'Create New Election & Code',
                    icon: Icons.add_circle_outline_rounded,
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const CreateElectionScreen()),
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),
            const Text(
              'ELECTIONS CREATED BY YOU',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.6),
            ),
            const SizedBox(height: 10),

            StreamBuilder<List<ElectionModel>>(
              stream: _hostedStream,
              initialData: _cachedHosted,
              builder: (context, snapshot) {
                if (snapshot.hasData) {
                  _cachedHosted = snapshot.data;
                }
                final list = snapshot.data ?? _cachedHosted;
                if (list == null && snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final items = list ?? [];
                if (items.isEmpty) {
                  return EmptyStateWidget(
                    icon: Icons.campaign_outlined,
                    title: 'No Hosted Elections Yet',
                    subtitle: 'Tap "Create New Election & Code" above to generate a live voting code.',
                  );
                }
                return Column(
                  children: items.map((el) => _buildElectionCard(el, isHostView: true)).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildElectionCard(ElectionModel el, {required bool isHostView}) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ElectionDetailScreen(electionCode: el.electionCode)),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      el.category,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.primary),
                    ),
                  ),
                  const Spacer(),
                  StatusBadge(status: el.status),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                el.title,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.textMain),
              ),
              if (el.organizationName.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(el.organizationName, style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: el.electionCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Code ${el.electionCode} copied!')),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.bgLight,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.border),
                      ),
                      child: Text(
                        'Code: ${el.electionCode}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'monospace',
                          color: AppTheme.primaryDark,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${el.totalVotes}/${el.allowedVoterCount} Votes',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.primary),
                  ),
                  const Spacer(),
                  if (el.hasVoted && !isHostView)
                    const Text('Voted ✓', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.success))
                  else if (isHostView)
                    Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.badge_outlined, size: 18, color: AppTheme.primary),
                          tooltip: 'Allowed Voters',
                          onPressed: () {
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
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.share_rounded, size: 18, color: AppTheme.primary),
                          tooltip: 'Share Code',
                          onPressed: () {
                            Share.share(
                              'Vote in "${el.title}"! Search code ${el.electionCode} in SmartVote app.',
                            );
                          },
                        ),
                      ],
                    )
                  else
                    const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppTheme.textMuted),
                ],
              ),
              if (el.isCompleted && el.totalVotes > 0) ...[
                const Divider(height: 16),
                Row(
                  children: [
                    const Icon(Icons.emoji_events_rounded, size: 16, color: Colors.amber),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        el.isTie
                            ? 'Result: TIE'
                            : 'Winner: ${el.winner?.name ?? "Declared"} (${el.winner?.voteCount ?? 0} votes)',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.success),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TAB 3: PROFILE, RECEIPTS & HELP
  // ---------------------------------------------------------------------------
  Widget _buildProfileTab(UserModel user) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 36),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F172A), Color(0xFF1E3A8A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  backgroundImage: user.photoUrl.isNotEmpty ? NetworkImage(user.photoUrl) : null,
                  child: user.photoUrl.isEmpty
                      ? Text(
                          user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U',
                          style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900),
                        )
                      : null,
                ),
                const SizedBox(height: 12),
                Text(
                  user.name,
                  style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(user.email, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${user.idType}: ${user.memberId}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                if (user.organization.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(user.organization, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ],
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => _showEditProfileDialog(user),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white54),
                    minimumSize: const Size(0, 38),
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit Name or Employee/Student ID', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined, color: AppTheme.primary),
                  title: const Text('Verify Vote Receipt', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  subtitle: const Text('Check any VOTE-XXXXXXXX code on the ledger', style: TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                  onTap: _showVerifyReceiptDialog,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.menu_book_rounded, color: AppTheme.primary),
                  title: const Text('How to Use App (50 Languages)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  subtitle: const Text('Step-by-step guide in your language', style: TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                  onTap: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const HowToUseScreen()));
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.smart_toy_outlined, color: AppTheme.accentIndigo),
                  title: const Text('Live AI Support Assistant', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  subtitle: const Text('Get real-time help hosting or voting', style: TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                  onTap: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminAiChatbotScreen()));
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined, color: AppTheme.success),
                  title: const Text('Privacy & Security Policy', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  subtitle: const Text('Secret ballot & data safety guarantee', style: TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                  onTap: _showPrivacyPolicySheet,
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _confirmSignOut,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.danger,
                side: const BorderSide(color: AppTheme.danger),
              ),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Sign Out of SmartVote'),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'SmartVote v2.0.2 • com.udayan.smartvote',
            style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
          ),
        ],
      ),
    );
  }
}
