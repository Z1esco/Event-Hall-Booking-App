import 'package:eventbookingapp/services/database.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/masking_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:eventbookingapp/pages/verify_account.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'profile_common.dart';

/// Legal name, email, phone, ID — opened from Profile menu (Airbnb-style).
class ProfilePersonalInfoPage extends StatefulWidget {
  const ProfilePersonalInfoPage({super.key});

  @override
  State<ProfilePersonalInfoPage> createState() =>
      _ProfilePersonalInfoPageState();
}

class _ProfilePersonalInfoPageState extends State<ProfilePersonalInfoPage> {
  String? _profileName;
  String? _profileEmail;
  String? _username;
  String? _userId;
  String? _phoneNumber;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    _userId = user.uid;
    _profileEmail = await SharedpreferenceHelper().getUserEmail();
    _profileName = await SharedpreferenceHelper().getUserName();
    _phoneNumber = await SharedpreferenceHelper().getPhoneNumber();

    try {
      final userDoc = await DatabaseMethods().getUserInfo(_userId!);
      if (userDoc != null && userDoc.exists) {
        final data = userDoc.data() as Map<String, dynamic>?;
        if (data != null) {
          final usernameRaw = data['Username']?.toString().trim();
          if (usernameRaw != null && usernameRaw.isNotEmpty) {
            _username = usernameRaw;
          }

          if ((_profileEmail == null || _profileEmail!.isEmpty) &&
              data['Email'] != null) {
            _profileEmail =
                EncryptionService().decrypt(data['Email'] as String);
          }

          if ((_phoneNumber == null || _phoneNumber!.isEmpty) &&
              data['Phone'] != null) {
            _phoneNumber = EncryptionService().decrypt(data['Phone'] as String);
            await SharedpreferenceHelper().savePhoneNumber(_phoneNumber!);
          }
        }
      }
    } catch (_) {}

    if (_profileEmail == null || _profileEmail!.isEmpty) {
      try {
        final userDoc = await DatabaseMethods().getUserInfo(_userId!);
        if (userDoc != null && userDoc.exists) {
          final data = userDoc.data() as Map<String, dynamic>?;
          if (data != null && data['Email'] != null) {
            _profileEmail =
                EncryptionService().decrypt(data['Email'] as String);
          }
        }
      } catch (_) {}
    }
    if (_profileEmail == null || _profileEmail!.isEmpty) {
      _profileEmail = user.email;
    }
    if ((_profileName == null || _profileName!.isEmpty) &&
        user.displayName != null) {
      _profileName = user.displayName;
    }
    if (mounted) setState(() => _loading = false);
  }

  void _showEditUsernameDialog() {
    final controller = TextEditingController(text: _username ?? '');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Edit Username'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'Enter username (3-20, letters/numbers/_)',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.primary, width: 2),
            ),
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
              final String newUsername = controller.text.trim();
              final usernameRegex = RegExp(r'^[a-zA-Z0-9_]{3,20}$');

              if (!usernameRegex.hasMatch(newUsername)) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                          'Username must be 3-20 chars and only letters, numbers, underscores.'),
                    ),
                  );
                }
                return;
              }

              if (_userId == null) return;

              final String lowered = newUsername.toLowerCase();

              try {
                final query = await FirebaseFirestore.instance
                    .collection('users')
                    .where('UsernameLowercase', isEqualTo: lowered)
                    .limit(1)
                    .get();

                if (query.docs.isNotEmpty && query.docs.first.id != _userId) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('This username is already taken.'),
                      ),
                    );
                  }
                  return;
                }

                await DatabaseMethods().updateUserProfile(_userId!, {
                  'Username': newUsername,
                  'UsernameLowercase': lowered,
                });

                if (mounted) {
                  setState(() => _username = newUsername);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Username updated successfully!')),
                  );
                }

                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(AppErrorMessages.forUser(e))),
                  );
                }
              }
            },
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showEditPhoneDialog() {
    final controller = TextEditingController(text: _phoneNumber ?? '');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Phone Number'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            hintText: '+60 123 456 789',
            prefixIcon: const Icon(Icons.phone),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.primary, width: 2),
            ),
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
              final phone = controller.text.trim();
              final normalizedPhone = phone.replaceAll(RegExp(r'[^+0-9]'), '');
              await SharedpreferenceHelper().savePhoneNumber(phone);
              if (_userId != null) {
                final String encryptedPhone =
                    EncryptionService().encrypt(normalizedPhone);
                final String phoneHash =
                    EncryptionService().hash(normalizedPhone);
                await DatabaseMethods().updateUserProfile(_userId!, {
                  'Phone': encryptedPhone,
                  'PhoneHash': phoneHash,
                });
              }
              if (mounted) {
                setState(() => _phoneNumber = phone);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Phone number updated!')),
                );
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _verifyPhoneNumber() async {
    final bool? updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => VerifyAccountPage(
          email: _profileEmail ?? '',
          phone: '',
          allowEmailMethod: false,
          allowPhoneMethod: true,
          initialMethod: 'phone',
          returnAfterSuccess: true,
          showSkip: false,
        ),
      ),
    );

    if (updated == true) {
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Phone number verified and updated.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    if (_loading) {
      return Scaffold(
        backgroundColor: colorScheme.surface,
        body: Center(
          child: CircularProgressIndicator(color: colorScheme.primary),
        ),
      );
    }

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        foregroundColor: colorScheme.onSurface,
        title: Text(
          'Personal information',
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: SingleChildScrollView(
        child: ProfileSectionCard(
          title: 'Personal information',
          icon: Icons.person_outline_rounded,
          showTitle: false,
          children: [
            ProfileSettingRow(
              label: 'Legal name',
              value: _profileName ?? 'Not provided',
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Legal name cannot be changed.'),
                  ),
                );
              },
            ),
            const ProfileListDivider(),
            ProfileSettingRow(
              label: 'Username',
              value: (_username != null && _username!.isNotEmpty)
                  ? _username!
                  : 'Not provided',
              onTap: _showEditUsernameDialog,
            ),
            const ProfileListDivider(),
            ProfileSettingRow(
              label: 'Email address',
              value: _profileEmail?.isNotEmpty == true
                  ? MaskingService.maskEmail(_profileEmail!)
                  : 'Not provided',
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Email cannot be changed. Contact support for assistance.',
                    ),
                  ),
                );
              },
            ),
            const ProfileListDivider(),
            ProfileSettingRow(
              label: 'Phone number',
              value: _phoneNumber?.isNotEmpty == true
                  ? MaskingService.maskPhone(_phoneNumber!)
                  : 'Verify phone number',
              onTap: _phoneNumber?.isNotEmpty == true
                  ? _showEditPhoneDialog
                  : _verifyPhoneNumber,
            ),
          ],
        ),
      ),
    );
  }
}
