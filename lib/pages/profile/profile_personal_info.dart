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
  String? _legalName;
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

    // Clear corrupted encrypted-string value if it somehow got saved to secure storage
    if (_phoneNumber != null &&
        _phoneNumber!.isNotEmpty &&
        _phoneNumber!.contains(':')) {
      debugPrint(
          '[ProfilePersonalInfo] Clearing corrupted encrypted phone from SharedPreferences');
      await SharedpreferenceHelper().savePhoneNumber('');
      _phoneNumber = null;
    }

    try {
      final userDoc = await DatabaseMethods().getUserInfo(_userId!);
      if (userDoc != null && userDoc.exists) {
        final data = userDoc.data() as Map<String, dynamic>?;
        if (data != null) {
          // Legal name comes from Firestore – set during ID verification
          final legalNameRaw = data['Name']?.toString().trim();
          if (legalNameRaw != null && legalNameRaw.isNotEmpty) {
            _legalName = legalNameRaw;
          }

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

            // If decryption failed but data looks like a phone number, use it as-is.
            // IMPORTANT: Encrypted strings contain "iv:ciphertext" format (colon separator).
            // Skip the fallback if the string contains ":" to avoid treating encrypted data as a phone.
            if ((_phoneNumber == null || _phoneNumber!.isEmpty) &&
                data['Phone'] is String &&
                (data['Phone'] as String).length >= 7 &&
                !(data['Phone'] as String).contains(':')) {
              final phoneStr = data['Phone'] as String;
              if (phoneStr.replaceAll(RegExp(r'[^0-9]'), '').length >= 7) {
                debugPrint(
                    '[ProfilePersonalInfo] Decryption failed; using plaintext phone fallback');
                _phoneNumber = phoneStr;
              }
            }

            if (_phoneNumber != null && _phoneNumber!.isNotEmpty) {
              await SharedpreferenceHelper().savePhoneNumber(_phoneNumber!);
            }
          }

          // Fallback: use Firebase Auth phoneNumber as authoritative source
          if ((_phoneNumber == null || _phoneNumber!.isEmpty) &&
              user.phoneNumber != null &&
              user.phoneNumber!.isNotEmpty) {
            _phoneNumber = user.phoneNumber;
            await SharedpreferenceHelper().savePhoneNumber(_phoneNumber!);
            debugPrint(
                '[ProfilePersonalInfo] Using Firebase Auth phoneNumber as authoritative source');
          }
        }
      }
    } catch (e) {
      debugPrint('[ProfilePersonalInfo] Error loading initial user data: $e');
    }

    if (_profileEmail == null || _profileEmail!.isEmpty) {
      try {
        final userDoc = await DatabaseMethods().getUserInfo(_userId!);
        if (userDoc != null && userDoc.exists) {
          final data = userDoc.data() as Map<String, dynamic>?;
          if (data != null && data['Email'] != null) {
            _profileEmail =
                EncryptionService().decrypt(data['Email'] as String);
            // If decryption failed but looks like email, use as-is
            if ((_profileEmail == null || _profileEmail!.isEmpty) &&
                (data['Email'] as String).contains('@')) {
              _profileEmail = data['Email'] as String;
            }
          }
        }
      } catch (e) {
        debugPrint('[ProfilePersonalInfo] Error loading fallback email: $e');
      }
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

  void _showEditLegalNameDialog() {
    final controller = TextEditingController(text: _legalName ?? '');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Edit Legal Name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'Enter your full legal name',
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
              final newName = controller.text.trim();
              if (newName.isEmpty) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Name cannot be empty.')),
                  );
                }
                return;
              }

              if (_userId == null) return;

              try {
                await DatabaseMethods().updateUserProfile(_userId!, {
                  'Name': newName,
                });

                // Also update Firebase Auth displayName for consistency
                final user = FirebaseAuth.instance.currentUser;
                if (user != null) {
                  await user.updateDisplayName(newName);
                }

                if (mounted) {
                  setState(() => _legalName = newName);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Legal name updated successfully!')),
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
              value: (_legalName != null && _legalName!.isNotEmpty)
                  ? _legalName!
                  : 'Not set',
              onTap: _showEditLegalNameDialog,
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
