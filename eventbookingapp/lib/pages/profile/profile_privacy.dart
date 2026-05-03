import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:flutter/material.dart';

import 'profile_common.dart';

class ProfilePrivacyPage extends StatefulWidget {
  const ProfilePrivacyPage({super.key});

  @override
  State<ProfilePrivacyPage> createState() => _ProfilePrivacyPageState();
}

class _ProfilePrivacyPageState extends State<ProfilePrivacyPage> {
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
          'Privacy & sharing',
          style: TextStyle(
            color: colorScheme.onSurface,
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
