import 'package:eventbookingapp/services/auth.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/input_validation_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/services/verification_service.dart';
import 'package:eventbookingapp/pages/verify_account.dart';
import 'package:eventbookingapp/pages/signup.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'profile_common.dart';

/// The [ProfileLoginSecurityPage] handles user authentication settings.
/// This includes:
/// - Changing the user's password (or setting one if they signed in with Google)
/// - Managing multi-factor authentication (MFA)
/// - Permanently deleting the user account
class ProfileLoginSecurityPage extends StatefulWidget {
  const ProfileLoginSecurityPage({super.key});

  @override
  State<ProfileLoginSecurityPage> createState() =>
      _ProfileLoginSecurityPageState();
}

class _ProfileLoginSecurityPageState extends State<ProfileLoginSecurityPage> {
  static const Color _destructiveRed = Color(0xFFDE350B);

  bool _busy = false;
  bool _emailVerified = false;
  bool _phoneVerified = false;
  String _email = '';
  String _phone = '';
  bool _isGoogleOnly = false;

  @override
  void initState() {
    super.initState();
    _loadMfaState();
  }

  int get _verifiedMethodCount =>
      (_emailVerified ? 1 : 0) + (_phoneVerified ? 1 : 0);

  String get _mfaStatusLabel {
    if (_verifiedMethodCount >= 2) return 'Enabled';
    if (_verifiedMethodCount == 1) return 'Partially enabled';
    return 'Not enabled';
  }

  Future<void> _loadMfaState() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await AuthMethods().syncVerificationStatusToFirestore(reload: true);
    await user.reload();
    final refreshed = FirebaseAuth.instance.currentUser;

    bool firestoreEmailVerified = false;
    bool firestorePhoneVerified = false;
    int firestoreLevel = 0;
    String? firestorePhone;

    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final data = userDoc.data();
      firestoreLevel = VerificationService.levelFromMap(data);
      firestoreEmailVerified = data?['emailVerified'] == true;
      firestorePhoneVerified = data?['phoneVerified'] == true;

      if (data != null && data['Phone'] != null) {
        final phoneData = data['Phone'] as String;
        firestorePhone = EncryptionService().decrypt(phoneData);

        // If decryption failed (empty string) but data looks like a phone number, use it as-is
        // IMPORTANT: Encrypted strings contain "iv:ciphertext" format (colon separator).
        // Skip the fallback if the string contains ":" to avoid treating encrypted data as a phone.
        if (firestorePhone.isEmpty &&
            phoneData.length >= 7 &&
            !phoneData.contains(':')) {
          if (phoneData.replaceAll(RegExp(r'[^0-9]'), '').length >= 7) {
            debugPrint(
                '[ProfileLoginSecurity] Decryption failed; using plaintext phone fallback');
            firestorePhone = phoneData;
          }
        }
      }
    } catch (e) {
      debugPrint('[ProfileLoginSecurity] Error loading Firestore data: $e');
    }

    final bool authEmailVerified = refreshed?.emailVerified ?? false;
    final bool authPhoneVerified = refreshed?.phoneNumber != null;

    final bool effectiveEmailVerified =
        authEmailVerified || firestoreEmailVerified || firestoreLevel >= 1;
    final bool effectivePhoneVerified =
        authPhoneVerified || firestorePhoneVerified || firestoreLevel >= 2;

    if (!mounted) return;
    setState(() {
      _emailVerified = effectiveEmailVerified;
      _phoneVerified = effectivePhoneVerified;
      _email = refreshed?.email ?? '';
    });

    String storedPhone = await SharedpreferenceHelper().getPhoneNumber() ?? '';

    // Clear corrupted encrypted-string value if it somehow got saved to secure storage
    if (storedPhone.isNotEmpty && storedPhone.contains(':')) {
      debugPrint(
          '[ProfileLoginSecurity] Clearing corrupted encrypted phone from SharedPreferences');
      await SharedpreferenceHelper().savePhoneNumber('');
      storedPhone = '';
    }

    if (storedPhone.isEmpty &&
        firestorePhone != null &&
        firestorePhone.isNotEmpty) {
      storedPhone = firestorePhone;
      await SharedpreferenceHelper().savePhoneNumber(storedPhone);
    }

    if (mounted) {
      setState(() {
        _phone = storedPhone;
        // Check if the user signed in with Google and doesn't have a password set yet.
        // This will be used to show "Set Password" instead of "Change Password" in the UI.
        _isGoogleOnly = AuthMethods().isGoogleOnlyAccount();
      });
    }
  }

  Future<void> _openVerificationFlow({
    required bool allowEmail,
    required bool allowPhone,
    String? initialMethod,
  }) async {
    final bool? updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => VerifyAccountPage(
          email: _email,
          phone: _phone,
          allowEmailMethod: allowEmail,
          allowPhoneMethod: allowPhone,
          initialMethod: initialMethod,
          returnAfterSuccess: true,
          showSkip: false,
        ),
      ),
    );

    if (updated == true && mounted) {
      await _loadMfaState();
    }
  }

  Future<void> _handleMfaTap() async {
    if (_verifiedMethodCount >= 2) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Multi-factor authentication is enabled.')),
      );
      return;
    }

    if (_verifiedMethodCount == 0) {
      await _openVerificationFlow(
        allowEmail: true,
        allowPhone: true,
      );
      return;
    }

    if (!_emailVerified) {
      await _openVerificationFlow(
        allowEmail: true,
        allowPhone: false,
        initialMethod: 'email',
      );
      return;
    }

    if (!_phoneVerified) {
      await _openVerificationFlow(
        allowEmail: false,
        allowPhone: true,
        initialMethod: 'phone',
      );
    }
  }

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
            child:
                Text('Cancel', style: TextStyle(color: Colors.grey.shade600)),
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
                    content: Text(AppErrorMessages.forUser(e)),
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

  /// Shows a dialog allowing users who signed in via Google (and thus have no
  /// password provider linked) to set a password. This links the email/password
  /// provider to their account, enabling login via the standard email form.
  void _showSetPasswordDialog() {
    final newPwController = TextEditingController();
    final confirmPwController = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Set Password'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You signed in with Google. Set a password so you can '
                'also log in with your email and password.',
                style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 16),
              _buildPasswordField(newPwController, 'New Password'),
              const SizedBox(height: 8),
              Text(
                'Use 8+ characters with upper & lower case, a number, and a symbol.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
              ),
              const SizedBox(height: 12),
              _buildPasswordField(confirmPwController, 'Confirm Password'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                Text('Cancel', style: TextStyle(color: Colors.grey.shade600)),
          ),
          FilledButton(
            onPressed: () async {
              if (newPwController.text != confirmPwController.text) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Passwords do not match'),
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

              final result = await AuthMethods()
                  .linkPasswordToAccount(newPwController.text);

              if (ctx.mounted) Navigator.pop(ctx);

              if (mounted) {
                if (result == null) {
                  // Success — refresh state
                  setState(() => _isGoogleOnly = false);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text(
                      'Password set! You can now log in with your email and password.',
                    ),
                    backgroundColor: Colors.green,
                  ));
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(result),
                    backgroundColor: Colors.red,
                  ));
                }
              }
            },
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Set Password'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleDeleteAccount() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        String inputText = '';
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final isConfirmed = inputText.trim() == 'CONFIRM';
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: const Text('Delete Account'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Are you sure you want to delete your account? '
                    'This action cannot be undone and all your data '
                    'will be permanently deleted.',
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Type CONFIRM to proceed',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    autofocus: true,
                    textCapitalization: TextCapitalization.characters,
                    onChanged: (value) =>
                        setDialogState(() => inputText = value),
                    decoration: InputDecoration(
                      hintText: 'CONFIRM',
                      hintStyle: TextStyle(color: Colors.grey.shade400),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: isConfirmed
                              ? _destructiveRed
                              : Colors.grey.shade400,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: Text(
                    'Cancel',
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        isConfirmed ? _destructiveRed : Colors.grey.shade300,
                  ),
                  onPressed:
                      isConfirmed ? () => Navigator.of(ctx).pop(true) : null,
                  child: const Text('Delete'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirm != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await AuthMethods().deleteuser(context);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Account deleted successfully.')),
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
          const SnackBar(
            content: Text(
              'Unable to delete your account right now. Please sign in again and try once more.',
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
    final colorScheme = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Scaffold(
          backgroundColor: colorScheme.surface,
          appBar: AppBar(
            backgroundColor: colorScheme.surface,
            elevation: 0,
            surfaceTintColor: Colors.transparent,
            foregroundColor: colorScheme.onSurface,
            title: Text(
              'Login & security',
              style: TextStyle(
                color: colorScheme.onSurface,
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
                  value: _isGoogleOnly
                      ? 'Set a password for email login'
                      : 'Change password',
                  onTap: _isGoogleOnly
                      ? _showSetPasswordDialog
                      : _showChangePasswordDialog,
                ),
                const ProfileListDivider(),
                ProfileSettingRow(
                  label: 'Multi-factor authentication',
                  value: _mfaStatusLabel,
                  onTap: _handleMfaTap,
                ),
                const ProfileListDivider(),
                ProfileDestructiveRow(
                  label: 'Delete account',
                  onTap: _handleDeleteAccount,
                ),
              ],
            ),
          ),
        ),
        if (_busy)
          Container(
            color: Colors.black.withValues(alpha: 0.35),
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
