import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/election_provider.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/custom_text_field.dart';
import 'election_detail_screen.dart';

class CreateElectionScreen extends StatefulWidget {
  const CreateElectionScreen({super.key});

  @override
  State<CreateElectionScreen> createState() => _CreateElectionScreenState();
}

class _CreateElectionScreenState extends State<CreateElectionScreen> {
  final _formKey = GlobalKey<FormState>();

  final _titleCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController();
  final _orgCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  String _selectedType = AppConstants.electionTypes.first;
  String _selectedPresetCategory = AppConstants.popularCategories.first;
  DateTime _startTime = DateTime.now();
  DateTime _endTime = DateTime.now().add(const Duration(hours: 4));
  int _selectedDurationPresetHours = 4; // 0 = custom

  final List<Map<String, dynamic>> _candidates = [];
  final List<Map<String, String>> _allowedVoters = [];

  @override
  void initState() {
    super.initState();
    _categoryCtrl.text = _selectedPresetCategory;
    _candidates.addAll([
      {'name': '', 'companyId': '', 'symbolName': 'Star', 'photoUrl': '', 'logoUrl': '', 'bio': ''},
      {'name': '', 'companyId': '', 'symbolName': 'Shield', 'photoUrl': '', 'logoUrl': '', 'bio': ''},
    ]);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _categoryCtrl.dispose();
    _orgCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _applyDurationPreset(int minutes, int tag) {
    final now = DateTime.now();
    setState(() {
      _selectedDurationPresetHours = tag;
      _startTime = now;
      _endTime = now.add(Duration(minutes: minutes));
    });
  }

  Future<void> _pickDateTime({required bool isStart}) async {
    final initial = isStart ? _startTime : _endTime;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;

    final combined = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      _selectedDurationPresetHours = 0;
      if (isStart) {
        _startTime = combined;
        if (!_endTime.isAfter(_startTime)) {
          _endTime = _startTime.add(const Duration(hours: 2));
        }
      } else {
        _endTime = combined;
      }
    });
  }

  Future<String?> _pickImageAsBase64(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 320,
        maxHeight: 320,
        imageQuality: 65,
      );
      if (picked == null) return null;
      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > 95000) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Photo is slightly large; compressed for cloud sync.'),
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
      return 'data:image/jpeg;base64,${base64Encode(bytes)}';
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick image: $e'), backgroundColor: AppTheme.danger),
        );
      }
      return null;
    }
  }

  Widget _buildImageThumb(String src, double size, {bool isCircle = false}) {
    if (src.isEmpty) {
      return Icon(isCircle ? Icons.person : Icons.stars, size: size * 0.55, color: AppTheme.primary);
    }
    try {
      Widget img;
      if (src.startsWith('data:image') || src.contains(';base64,')) {
        final b64 = src.contains(';base64,') ? src.split(';base64,').last : src;
        img = Image.memory(base64Decode(b64), width: size, height: size, fit: BoxFit.cover);
      } else if (src.startsWith('http')) {
        img = Image.network(
          src,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Icon(Icons.broken_image, size: size * 0.5),
        );
      } else {
        img = Image.memory(base64Decode(src), width: size, height: size, fit: BoxFit.cover);
      }
      return isCircle ? ClipOval(child: img) : ClipRRect(borderRadius: BorderRadius.circular(8), child: img);
    } catch (_) {
      return Icon(isCircle ? Icons.person : Icons.stars, size: size * 0.55, color: AppTheme.primary);
    }
  }

  void _showCandidateEditor([int? editIndex]) {
    final isEditing = editIndex != null;
    final existing = isEditing ? _candidates[editIndex] : null;

    final nameCtrl = TextEditingController(text: existing?['name'] ?? '');
    final idCtrl = TextEditingController(text: existing?['companyId'] ?? '');
    final symbolCtrl = TextEditingController(text: existing?['symbolName'] ?? '');
    final bioCtrl = TextEditingController(text: existing?['bio'] ?? '');
    String photoUrl = existing?['photoUrl'] ?? '';
    String logoUrl = existing?['logoUrl'] ?? '';
    final cFormKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> chooseImage({required bool isPhoto}) async {
            final choice = await showModalBottomSheet<String>(
              context: context,
              builder: (bCtx) => SafeArea(
                child: Wrap(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.camera_alt_outlined, color: AppTheme.primary),
                      title: Text(isPhoto ? 'Take Photo (Camera)' : 'Capture Symbol (Camera)'),
                      onTap: () => Navigator.pop(bCtx, 'camera'),
                    ),
                    ListTile(
                      leading: const Icon(Icons.photo_library_outlined, color: AppTheme.primary),
                      title: Text(isPhoto ? 'Choose Photo from Gallery' : 'Choose Logo from Gallery'),
                      onTap: () => Navigator.pop(bCtx, 'gallery'),
                    ),
                    ListTile(
                      leading: const Icon(Icons.link, color: AppTheme.primary),
                      title: const Text('Paste Web Image URL'),
                      onTap: () => Navigator.pop(bCtx, 'url'),
                    ),
                    if ((isPhoto && photoUrl.isNotEmpty) || (!isPhoto && logoUrl.isNotEmpty))
                      ListTile(
                        leading: const Icon(Icons.delete_outline, color: AppTheme.danger),
                        title: const Text('Remove Image', style: TextStyle(color: AppTheme.danger)),
                        onTap: () => Navigator.pop(bCtx, 'remove'),
                      ),
                  ],
                ),
              ),
            );

            if (choice == 'camera' || choice == 'gallery') {
              final img = await _pickImageAsBase64(
                choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
              );
              if (img != null) {
                setDialogState(() {
                  if (isPhoto) {
                    photoUrl = img;
                  } else {
                    logoUrl = img;
                  }
                });
              }
            } else if (choice == 'url' && context.mounted) {
              final urlCtrl = TextEditingController(text: isPhoto ? photoUrl : logoUrl);
              final pasted = await showDialog<String>(
                context: context,
                builder: (uCtx) => AlertDialog(
                  title: const Text('Enter Image URL'),
                  content: TextField(
                    controller: urlCtrl,
                    decoration: const InputDecoration(hintText: 'https://example.com/photo.jpg'),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(uCtx), child: const Text('Cancel')),
                    ElevatedButton(onPressed: () => Navigator.pop(uCtx, urlCtrl.text.trim()), child: const Text('Apply')),
                  ],
                ),
              );
              if (pasted != null && pasted.isNotEmpty) {
                setDialogState(() {
                  if (isPhoto) {
                    photoUrl = pasted;
                  } else {
                    logoUrl = pasted;
                  }
                });
              }
            } else if (choice == 'remove') {
              setDialogState(() {
                if (isPhoto) {
                  photoUrl = '';
                } else {
                  logoUrl = '';
                }
              });
            }
          }

          return AlertDialog(
            title: Text(isEditing ? 'Edit Candidate' : 'Add Candidate', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            content: SingleChildScrollView(
              child: Form(
                key: cFormKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: InkWell(
                        onTap: () => chooseImage(isPhoto: true),
                        borderRadius: BorderRadius.circular(50),
                        child: Column(
                          children: [
                            Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                color: AppTheme.primary.withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                                border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
                              ),
                              clipBehavior: Clip.antiAlias,
                              alignment: Alignment.center,
                              child: _buildImageThumb(photoUrl, 72, isCircle: true),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              photoUrl.isEmpty ? '+ Tap to add photo' : 'Change photo',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.primary),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    CustomTextField(
                      controller: nameCtrl,
                      label: 'Candidate Full Name *',
                      hint: 'e.g. Ayesha Rahman',
                      validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 10),
                    CustomTextField(
                      controller: idCtrl,
                      label: 'Employee / Student ID (Optional)',
                      hint: 'e.g. 22235103320',
                      isUppercase: true,
                    ),
                    const SizedBox(height: 10),
                    CustomTextField(
                      controller: symbolCtrl,
                      label: 'Symbol / Badge Name',
                      hint: 'e.g. Star, Eagle, Book',
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: AppConstants.presetSymbols.take(6).map((s) {
                        return ChoiceChip(
                          label: Text(s, style: const TextStyle(fontSize: 11)),
                          selected: symbolCtrl.text == s,
                          onSelected: (_) => setDialogState(() => symbolCtrl.text = s),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => chooseImage(isPhoto: false),
                      icon: const Icon(Icons.upload_file_rounded, size: 16),
                      label: Text(logoUrl.isEmpty ? 'Optional: Upload Symbol Logo' : 'Symbol Logo Added ✓', style: const TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(height: 10),
                    CustomTextField(
                      controller: bioCtrl,
                      label: 'Manifesto / Slogan (Optional)',
                      hint: 'Short pledge or role goal...',
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () {
                  if (!cFormKey.currentState!.validate()) return;
                  final data = {
                    'name': nameCtrl.text.trim(),
                    'companyId': idCtrl.text.trim().isEmpty ? 'CAND' : idCtrl.text.trim().toUpperCase(),
                    'symbolName': symbolCtrl.text.trim(),
                    'photoUrl': photoUrl,
                    'logoUrl': logoUrl,
                    'bio': bioCtrl.text.trim(),
                  };
                  setState(() {
                    if (isEditing) {
                      _candidates[editIndex] = data;
                    } else {
                      _candidates.add(data);
                    }
                  });
                  Navigator.pop(ctx);
                },
                child: Text(isEditing ? 'Update' : 'Add'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showAddSingleVoterDialog() {
    final idCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Allow Employee / Student ID', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomTextField(
              controller: idCtrl,
              label: 'Employee or Student ID *',
              hint: 'e.g. EMP-101 or 22235103326',
              isUppercase: true,
              prefixIcon: Icons.badge_outlined,
            ),
            const SizedBox(height: 12),
            CustomTextField(
              controller: noteCtrl,
              label: 'Name / Label (Optional)',
              hint: 'e.g. Takbir (CSE Batch 26)',
              prefixIcon: Icons.person_outline,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final cleanId = idCtrl.text.trim().toUpperCase();
              if (cleanId.isEmpty) return;
              _addVoterIdsToList([{'memberId': cleanId, 'note': noteCtrl.text.trim()}]);
              Navigator.pop(ctx);
            },
            child: const Text('Allow ID'),
          ),
        ],
      ),
    );
  }

  void _showBulkPasteVotersDialog() {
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
            onPressed: () {
              final raw = bulkCtrl.text.trim();
              if (raw.isEmpty) return;
              final tokens = raw
                  .split(RegExp(r'[\s,;]+'))
                  .map((e) => e.trim().toUpperCase())
                  .where((e) => e.isNotEmpty)
                  .toList();
              _addVoterIdsToList(tokens.map((id) => {'memberId': id, 'note': ''}).toList());
              Navigator.pop(ctx);
            },
            child: const Text('Add All IDs'),
          ),
        ],
      ),
    );
  }

  void _addVoterIdsToList(List<Map<String, String>> entries) {
    setState(() {
      final existingIds = _allowedVoters.map((v) => v['memberId']).toSet();
      for (final e in entries) {
        final id = (e['memberId'] ?? '').trim().toUpperCase();
        if (id.isNotEmpty && !existingIds.contains(id)) {
          _allowedVoters.add({'memberId': id, 'note': e['note'] ?? ''});
          existingIds.add(id);
        }
      }
    });
  }

  Future<void> _submitElection() async {
    if (!_formKey.currentState!.validate()) return;

    final validCandidates = _candidates.where((c) => (c['name'] ?? '').toString().trim().isNotEmpty).toList();
    if (validCandidates.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill in at least 2 candidates.'),
          backgroundColor: AppTheme.danger,
        ),
      );
      return;
    }

    if (!_endTime.isAfter(_startTime)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('End time must be after start time.'),
          backgroundColor: AppTheme.danger,
        ),
      );
      return;
    }

    if (_allowedVoters.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add at least 1 allowed Employee or Student ID so eligible voters can vote.'),
          backgroundColor: AppTheme.danger,
        ),
      );
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final electionProvider = Provider.of<ElectionProvider>(context, listen: false);
    final creator = auth.currentUser;
    if (creator == null) return;

    final res = await electionProvider.createElection(
      creator: creator,
      title: _titleCtrl.text.trim(),
      electionType: _selectedType,
      category: _categoryCtrl.text.trim().isEmpty ? _selectedPresetCategory : _categoryCtrl.text.trim(),
      organizationName: _orgCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      startTime: _startTime,
      endTime: _endTime,
      candidates: validCandidates,
      allowedVoters: _allowedVoters,
    );

    if (!mounted) return;
    if (res['success'] == true) {
      final code = res['electionCode'].toString();
      await _showCreatedSuccessModal(code, _titleCtrl.text.trim());
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Failed to create election'),
          backgroundColor: AppTheme.danger,
        ),
      );
    }
  }

  Future<void> _showCreatedSuccessModal(String code, String title) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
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
              child: const Icon(Icons.celebration_rounded, color: AppTheme.success, size: 36),
            ),
            const SizedBox(height: 16),
            const Text(
              'Election Created & Live!',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppTheme.textMain),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'Share this code with your allowed voters so they can search "$code" and vote live:',
              style: const TextStyle(fontSize: 12, color: AppTheme.textMuted, height: 1.4),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.primary.withValues(alpha: 0.4), width: 1.5),
              ),
              child: Column(
                children: [
                  const Text(
                    'ELECTION CODE',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppTheme.primary, letterSpacing: 1),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    code,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.primaryDark,
                      fontFamily: 'monospace',
                      letterSpacing: 3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: code));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Election Code copied!'), duration: Duration(seconds: 2)),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copy Code', style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Share.share(
                        'Vote now in "$title"!\nOpen SmartVote app and search Election Code: $code',
                      );
                    },
                    icon: const Icon(Icons.share_rounded, size: 16),
                    label: const Text('Share', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => ElectionDetailScreen(electionCode: code),
                    ),
                  );
                },
                child: const Text('Open Live Election'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final electionProvider = Provider.of<ElectionProvider>(context);
    final currentUser = auth.currentUser;
    final dateFmt = DateFormat('MMM dd, yyyy • hh:mm a');

    return Scaffold(
      backgroundColor: AppTheme.bgLight,
      appBar: AppBar(title: const Text('Create Live Election')),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 48),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Election Type & Info
              _buildSectionTitle('1. Election Type & Details'),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: _cardDecor(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Election Format', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: AppConstants.electionTypes.map((type) {
                        final selected = _selectedType == type;
                        return ChoiceChip(
                          label: Text(type, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: selected ? Colors.white : AppTheme.textMain)),
                          selected: selected,
                          selectedColor: AppTheme.primary,
                          onSelected: (_) {
                            setState(() {
                              _selectedType = type;
                              if (type.contains('CR') && _categoryCtrl.text == AppConstants.popularCategories.first) {
                                _selectedPresetCategory = 'Class Representative (CR)';
                                _categoryCtrl.text = 'Class Representative (CR)';
                              } else if (type.contains('Company')) {
                                _selectedPresetCategory = 'HR Representative';
                                _categoryCtrl.text = 'HR Representative';
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    CustomTextField(
                      controller: _titleCtrl,
                      label: 'Election Title *',
                      hint: _selectedType.contains('CR')
                          ? 'e.g. CSE Batch 26 CR Election'
                          : 'e.g. HR Representative Poll 2026',
                      validator: (v) => v == null || v.trim().isEmpty ? 'Title is required' : null,
                    ),
                    const SizedBox(height: 12),
                    CustomTextField(
                      controller: _categoryCtrl,
                      label: 'Position / Category *',
                      hint: 'e.g. Class Representative (CR)',
                      validator: (v) => v == null || v.trim().isEmpty ? 'Position is required' : null,
                    ),
                    const SizedBox(height: 12),
                    CustomTextField(
                      controller: _orgCtrl,
                      label: 'Company / University / Group Name',
                      hint: 'e.g. Dhaka Tech Ltd or Green University CSE',
                    ),
                    const SizedBox(height: 12),
                    CustomTextField(
                      controller: _descCtrl,
                      label: 'Rules / Instructions (Optional)',
                      hint: 'Add voting notes for your participants...',
                      maxLines: 2,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              // 2. Live Voting Timer
              _buildSectionTitle('2. Voting Timer & Schedule'),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: _cardDecor(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Quick Start Duration', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textMuted)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _durationChip('30 Min', 30, 30),
                        _durationChip('1 Hour', 60, 1),
                        _durationChip('4 Hours', 240, 4),
                        _durationChip('24 Hours', 1440, 24),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _timeTile(
                      label: 'Starts At',
                      value: dateFmt.format(_startTime),
                      icon: Icons.play_circle_outline_rounded,
                      onTap: () => _pickDateTime(isStart: true),
                    ),
                    const SizedBox(height: 10),
                    _timeTile(
                      label: 'Ends & Winner Announced',
                      value: dateFmt.format(_endTime),
                      icon: Icons.emoji_events_outlined,
                      onTap: () => _pickDateTime(isStart: false),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              // 3. Candidates
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildSectionTitle('3. Candidates (${_candidates.length})'),
                  TextButton.icon(
                    onPressed: () => _showCandidateEditor(),
                    icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                    label: const Text('Add Candidate', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ..._candidates.asMap().entries.map((entry) {
                final idx = entry.key;
                final cand = entry.value;
                final hasName = (cand['name'] ?? '').toString().trim().isNotEmpty;
                return Card(
                  child: ListTile(
                    onTap: () => _showCandidateEditor(idx),
                    leading: CircleAvatar(
                      backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
                      child: (cand['photoUrl'] ?? '').toString().isNotEmpty
                          ? _buildImageThumb(cand['photoUrl'].toString(), 40, isCircle: true)
                          : Text('${idx + 1}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppTheme.primary)),
                    ),
                    title: Text(
                      hasName ? cand['name'].toString() : 'Tap to set Candidate #${idx + 1}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: hasName ? AppTheme.textMain : AppTheme.textMuted,
                      ),
                    ),
                    subtitle: Text(
                      'Symbol: ${cand['symbolName'] ?? 'None'} ${(cand['companyId'] ?? '').toString().isNotEmpty ? "• ID: ${cand['companyId']}" : ""}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 18, color: AppTheme.primary),
                          onPressed: () => _showCandidateEditor(idx),
                        ),
                        if (_candidates.length > 2)
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 18, color: AppTheme.danger),
                            onPressed: () => setState(() => _candidates.removeAt(idx)),
                          ),
                      ],
                    ),
                  ),
                );
              }),

              const SizedBox(height: 22),

              // 4. Allowed Voter IDs (Whitelist)
              _buildSectionTitle('4. Allowed Voter IDs (${_allowedVoters.length})'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: _cardDecor(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.verified_user_outlined, size: 18, color: AppTheme.success),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Only users logged in with an allowed Employee/Student ID below can cast a vote. Outsiders are blocked automatically.',
                              style: TextStyle(fontSize: 11.5, color: Color(0xFF166534), height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _showAddSingleVoterDialog,
                            icon: const Icon(Icons.person_add_alt_1_outlined, size: 17),
                            label: const Text('Add ID', style: TextStyle(fontSize: 13)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _showBulkPasteVotersDialog,
                            icon: const Icon(Icons.playlist_add_rounded, size: 18),
                            label: const Text('Bulk Paste IDs', style: TextStyle(fontSize: 13)),
                          ),
                        ),
                      ],
                    ),
                    if (currentUser != null && currentUser.memberId.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton.icon(
                          onPressed: () {
                            _addVoterIdsToList([
                              {'memberId': currentUser.memberId, 'note': '${currentUser.name} (Host)'},
                            ]);
                          },
                          icon: const Icon(Icons.add_task_rounded, size: 17),
                          label: Text(
                            'Include My Own ID (${currentUser.memberId})',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                    if (_allowedVoters.isNotEmpty) ...[
                      const Divider(height: 18),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _allowedVoters.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final v = entry.value;
                          final note = v['note'] ?? '';
                          return InputChip(
                            label: Text(
                              note.isNotEmpty ? '${v['memberId']} ($note)' : v['memberId']!,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                            backgroundColor: AppTheme.bgLight,
                            deleteIconColor: AppTheme.danger,
                            onDeleted: () => setState(() => _allowedVoters.removeAt(idx)),
                          );
                        }).toList(),
                      ),
                    ] else ...[
                      const SizedBox(height: 10),
                      const Center(
                        child: Text(
                          'No IDs added yet. Add at least 1 Employee or Student ID.',
                          style: TextStyle(fontSize: 12, color: AppTheme.danger, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 28),

              CustomButton(
                text: 'Publish Election & Generate Code',
                icon: Icons.rocket_launch_rounded,
                isLoading: electionProvider.isLoading,
                onPressed: _submitElection,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.textMain),
    );
  }

  BoxDecoration _cardDecor() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppTheme.border),
    );
  }

  Widget _durationChip(String label, int minutes, int tag) {
    final selected = _selectedDurationPresetHours == tag;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: selected ? Colors.white : AppTheme.primary)),
      selected: selected,
      selectedColor: AppTheme.primary,
      onSelected: (_) => _applyDurationPreset(minutes, tag),
    );
  }

  Widget _timeTile({
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppTheme.bgLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.border),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppTheme.primary, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                  Text(value, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppTheme.textMain)),
                ],
              ),
            ),
            const Icon(Icons.edit_calendar_outlined, size: 18, color: AppTheme.primary),
          ],
        ),
      ),
    );
  }
}
