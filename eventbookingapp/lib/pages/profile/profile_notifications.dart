import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:flutter/material.dart';

import 'profile_common.dart';

class ProfileNotificationsPage extends StatefulWidget {
  const ProfileNotificationsPage({super.key});

  @override
  State<ProfileNotificationsPage> createState() =>
      _ProfileNotificationsPageState();
}

class _ProfileNotificationsPageState extends State<ProfileNotificationsPage> {
  bool _push = true;
  bool _email = true;
  bool _sms = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = SharedpreferenceHelper();
    _push = await prefs.getNotificationPref(
      'PUSH_NOTIFICATIONS',
      defaultValue: true,
    );
    _email = await prefs.getNotificationPref(
      'EMAIL_NOTIFICATIONS',
      defaultValue: true,
    );
    _sms = await prefs.getNotificationPref(
      'SMS_NOTIFICATIONS',
      defaultValue: false,
    );
    if (mounted) setState(() => _loading = false);
  }

  void _save(String key, bool v, void Function(bool) set) {
    set(v);
    setState(() {});
    SharedpreferenceHelper().saveNotificationPref(key, v);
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
          'Notifications',
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: SingleChildScrollView(
        child: ProfileSectionCard(
          title: 'Notifications',
          icon: Icons.notifications_none_rounded,
          showTitle: false,
          children: [
            ProfileToggleRow(
              label: 'Push notifications',
              subtitle: 'Receive alerts on your device',
              value: _push,
              onChanged: (v) =>
                  _save('PUSH_NOTIFICATIONS', v, (val) => _push = val),
            ),
            const ProfileListDivider(),
            ProfileToggleRow(
              label: 'Email notifications',
              subtitle: 'Receive booking updates via email',
              value: _email,
              onChanged: (v) =>
                  _save('EMAIL_NOTIFICATIONS', v, (val) => _email = val),
            ),
            const ProfileListDivider(),
            ProfileToggleRow(
              label: 'SMS notifications',
              subtitle: 'Receive text message alerts',
              value: _sms,
              onChanged: (v) =>
                  _save('SMS_NOTIFICATIONS', v, (val) => _sms = val),
            ),
          ],
        ),
      ),
    );
  }
}
