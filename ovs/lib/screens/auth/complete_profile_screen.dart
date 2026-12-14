import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/custom_text_field.dart';
import '../home/main_home_screen.dart';
import 'auth_screen.dart';

class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _memberIdCtrl = TextEditingController();
  final _orgCtrl = TextEditingController();
  String _selectedIdType = 'Employee ID';

  @override
  void initState() {
    super.initState();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    _nameCtrl.text = auth.pendingName ?? auth.currentUser?.name ?? '';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _memberIdCtrl.dispose();
    _orgCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final ok = await auth.saveProfile(
      fullName: _nameCtrl.text,
      memberId: _memberIdCtrl.text,
      idType: _selectedIdType,
      organization: _orgCtrl.text,
    );

    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const MainHomeScreen()),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.errorMessage ?? 'Could not save profile.'),
          backgroundColor: AppTheme.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final email = auth.pendingEmail ?? auth.currentUser?.email ?? '';

    return Scaffold(
      backgroundColor: AppTheme.bgLight,
      appBar: AppBar(
        title: const Text('Complete Your ID Setup'),
        actions: [
          TextButton(
            onPressed: () async {
              await auth.logout();
              if (mounted) {
                Navigator.of(this.context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const AuthScreen()),
                );
              }
            },
            child: const Text('Switch Gmail', style: TextStyle(color: AppTheme.danger, fontSize: 12)),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF1E3A8A), Color(0xFF2563EB)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.verified_user_rounded, color: Colors.white, size: 26),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Gmail Connected!',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              email.isNotEmpty ? email : 'Authenticated via Google',
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Container(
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
                        'Add Your Employee / Student ID',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.textMain),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'When someone hosts a Company or Class (CR) election, they allow voters using this exact ID. You can also host your own elections!',
                        style: TextStyle(fontSize: 12, color: AppTheme.textMuted, height: 1.4),
                      ),
                      const SizedBox(height: 18),
                      CustomTextField(
                        controller: _nameCtrl,
                        label: 'Full Name',
                        hint: 'Enter your display name',
                        prefixIcon: Icons.person_outline_rounded,
                        validator: (v) =>
                            v == null || v.trim().length < 2 ? 'Enter your full name' : null,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Select ID Type',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textMain),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _buildTypeOption('Employee ID', Icons.work_outline_rounded),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildTypeOption('Student ID', Icons.school_outlined),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      CustomTextField(
                        controller: _memberIdCtrl,
                        label: _selectedIdType,
                        hint: _selectedIdType == 'Employee ID'
                            ? 'e.g. EMP-101'
                            : 'e.g. 22235103326',
                        prefixIcon: Icons.badge_outlined,
                        isUppercase: true,
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Please enter your $_selectedIdType' : null,
                      ),
                      const SizedBox(height: 14),
                      CustomTextField(
                        controller: _orgCtrl,
                        label: 'Company / University / Batch (Optional)',
                        hint: 'e.g. CSE Batch 26 or Apex Tech',
                        prefixIcon: Icons.apartment_rounded,
                      ),
                      const SizedBox(height: 22),
                      CustomButton(
                        text: 'Save ID & Enter SmartVote',
                        icon: Icons.check_circle_outline_rounded,
                        isLoading: auth.isLoading,
                        onPressed: _submit,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTypeOption(String title, IconData icon) {
    final isSelected = _selectedIdType == title;
    return InkWell(
      onTap: () => setState(() => _selectedIdType = title),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primary : AppTheme.bgLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isSelected ? AppTheme.primary : AppTheme.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: isSelected ? Colors.white : AppTheme.textMuted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : AppTheme.textMain,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
