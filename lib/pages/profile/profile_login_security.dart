import 'package:eventbookingapp/services/auth.dart';
import 'package:eventbookingapp/services/input_validation_service.dart';
import 'package:eventbookingapp/pages/signup.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'profile_common.dart';

class ProfileLoginSecurityPage extends StatefulWidget {
  const ProfileLoginSecurityPage({super.key});

  @override
  State<ProfileLoginSecurityPage> createState() =>
      _ProfileLoginSecurityPageState();
}

class _ProfileLoginSecurityPageState extends State<ProfileLoginSecurityPage> {
  static const Color _bgColor = AppColors.surfaceMuted;
  static const Color _destructiveRed = Color(0xFFDE350B);

  bool _busy = false;

  Widget _buildPasswordField(TextEditingController c, String label) {
    return TextField(
      controller: c,
      obscureText: true,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
      ),
    );
  }

  void _showChangePasswordDialog() {
    final currentPwController = TextEditingController();
    final newPwController = TextEditingController();
    final confirmPwController = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Change Password'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildPasswordField(currentPwController, 'Current Password'),
              const SizedBox(height: 12),
              _buildPasswordField(newPwController, 'New Password'),
              const SizedBox(height: 12),
              _buildPasswordField(confirmPwController, 'Confirm New Password'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: Colors.grey.shade600)),
          ),
          FilledButton(
            onPressed: () async {
              if (newPwController.text != confirmPwController.text) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('New passwords do not match'),
                  backgroundColor: Colors.red,
                ));
                return;
              }
              final err = InputValidationService()
                  .validateStrongPassword(newPwController.text);
              if (err != null) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(err),
                  backgroundColor: Colors.red,
                ));
                return;
              }
              try {
                final user = FirebaseAuth.instance.currentUser;
                if (user != null && user.email != null) {
                  final credential = EmailAuthProvider.credential(
                    email: user.email!,
                    password: currentPwController.text,
                  );
                  await user.reauthenticateWithCredential(credential);
                  await user.updatePassword(newPwController.text);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Password changed successfully!'),
                      backgroundColor: Colors.green,
                    ));
                  }
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('Failed to change password: $e'),
                    backgroundColor: Colors.red,
                  ));
                }
              }
            },
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleDeleteAccount() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Deactivate Account'),
        content: const Text(
          'Are you sure you want to deactivate your account? This action cannot be undone and all your data will be permanently deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: TextStyle(color: Colors.grey.shade600)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _destructiveRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Deactivate'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await AuthMethods().deleteuser(context);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Account deactivated successfully.')),
        );
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const SignUp()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to deactivate account: $e. Please re-authenticate if prompted.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Scaffold(
          backgroundColor: _bgColor,
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            foregroundColor: AppColors.primary,
            title: const Text(
              'Login & security',
              style: TextStyle(
                color: Colors.black87,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
          ),
          body: SingleChildScrollView(
            child: ProfileSectionCard(
              title: 'Login & security',
              icon: Icons.shield_outlined,
              showTitle: false,
              children: [
                ProfileSettingRow(
                  label: 'Password',
                  value: 'Change password',
                  onTap: _showChangePasswordDialog,
                ),
                const ProfileListDivider(),
                ProfileSettingRow(
                  label: 'Multi-factor authentication',
                  value: 'Not enabled',
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Multi-factor authentication coming soon.',
                        ),
                      ),
                    );
                  },
                ),
                const ProfileListDivider(),
                ProfileDestructiveRow(
                  label: 'Deactivate account',
                  onTap: _handleDeleteAccount,
                ),
              ],
            ),
          ),
        ),
        if (_busy)
          Container(
            color: Colors.black.withValues(alpha: 0.4),
            child: const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
          ),
      ],
    );
  }
}
