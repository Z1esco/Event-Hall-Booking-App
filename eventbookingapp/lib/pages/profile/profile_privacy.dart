import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:flutter/material.dart';

import 'profile_common.dart';

class ProfilePrivacyPage extends StatefulWidget {
  const ProfilePrivacyPage({super.key});

  @override
  State<ProfilePrivacyPage> createState() => _ProfilePrivacyPageState();
}

class _ProfilePrivacyPageState extends State<ProfilePrivacyPage> {
  static const Color _bgColor = AppColors.surfaceMuted;

  bool _dataSharing = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = SharedpreferenceHelper();
    _dataSharing =
        await prefs.getNotificationPref('DATA_SHARING', defaultValue: false);
    if (mounted) setState(() => _loading = false);
  }

  void _onToggle(bool v) {
    setState(() => _dataSharing = v);
    SharedpreferenceHelper().saveNotificationPref('DATA_SHARING', v);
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
          'Privacy & sharing',
          style: TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: SingleChildScrollView(
        child: ProfileSectionCard(
          title: 'Privacy & sharing',
          icon: Icons.lock_outline_rounded,
          showTitle: false,
          children: [
            ProfileToggleRow(
              label: 'Data sharing',
              subtitle:
                  'Allow us to share usage data for improving services',
              value: _dataSharing,
              onChanged: _onToggle,
            ),
          ],
        ),
      ),
    );
  }
}
