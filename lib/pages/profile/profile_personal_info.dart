import 'package:eventbookingapp/services/database.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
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
  static const Color _bgColor = AppColors.surfaceMuted;

  String? _profileName;
  String? _profileEmail;
  String? _userId;
  String? _phoneNumber;
  bool _loading = true;

  late TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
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
    if (_profileName != null) {
      _nameController.text = _profileName!;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _updateProfileName() async {
    if (_userId == null || _nameController.text.trim().isEmpty) return;
    if (_nameController.text.trim() == _profileName) return;

    final newName = _nameController.text.trim();
    try {
      await DatabaseMethods().updateUserProfile(_userId!, {'Name': newName});
      await SharedpreferenceHelper().saveUserName(newName);
      await FirebaseAuth.instance.currentUser?.updateDisplayName(newName);
      if (mounted) {
        setState(() => _profileName = newName);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Name updated successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update name: $e')),
        );
      }
    }
  }

  void _showEditNameDialog() {
    final controller = TextEditingController(text: _profileName ?? '');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Edit Legal Name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'Enter your full name',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
                  const BorderSide(color: AppColors.primary, width: 2),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: Colors.grey.shade600)),
          ),
          FilledButton(
            onPressed: () {
              _nameController.text = controller.text;
              _updateProfileName();
              Navigator.pop(ctx);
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
              borderSide:
                  const BorderSide(color: AppColors.primary, width: 2),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: Colors.grey.shade600)),
          ),
          FilledButton(
            onPressed: () async {
              final phone = controller.text.trim();
              await SharedpreferenceHelper().savePhoneNumber(phone);
              if (_userId != null) {
                await DatabaseMethods()
                    .updateUserProfile(_userId!, {'Phone': phone});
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

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: _bgColor,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: AppColors.primary,
        title: const Text(
          'Personal information',
          style: TextStyle(
            color: Colors.black87,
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
              onTap: _showEditNameDialog,
            ),
            const ProfileListDivider(),
            ProfileSettingRow(
              label: 'Email address',
              value: _profileEmail ?? 'Not provided',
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
                  ? _phoneNumber!
                  : 'Add phone number',
              onTap: _showEditPhoneDialog,
            ),
            const ProfileListDivider(),
            ProfileSettingRow(
              label: 'Government ID',
              value: 'Not provided',
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Government ID verification coming soon.'),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
