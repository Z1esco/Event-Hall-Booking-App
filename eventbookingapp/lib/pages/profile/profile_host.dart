import 'package:eventbookingapp/pages/apply_host.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'profile_common.dart';

class ProfileHostPage extends StatefulWidget {
  const ProfileHostPage({super.key});

  @override
  State<ProfileHostPage> createState() => _ProfileHostPageState();
}

class _ProfileHostPageState extends State<ProfileHostPage> {
  Future<Map<String, dynamic>?>? _hostStatusFuture;

  @override
  void initState() {
    super.initState();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      _hostStatusFuture = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get()
          .then((doc) => doc.data());
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        foregroundColor: colorScheme.onSurface,
        title: Text(
          'Become a host',
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: SingleChildScrollView(
        child: ProfileSectionCard(
          title: 'Become a host',
          icon: Icons.storefront_outlined,
          showTitle: false,
          children: [
            FutureBuilder<Map<String, dynamic>?>(
              future: _hostStatusFuture,
              builder: (context, snapshot) {
                String value = 'Apply now';
                VoidCallback onTap = () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ApplyHostScreen(),
                    ),
                  );
                };

                if (snapshot.hasData && snapshot.data != null) {
                  final userData = snapshot.data!;
                  final isHost = userData['isHost'] ?? false;
                  final hostStatus = userData['hostStatus'];

                  if (isHost && hostStatus == 'approved') {
                    value = 'Active host';
                    onTap = () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('You are already an approved host.'),
                        ),
                      );
                    };
                  } else if (hostStatus == 'pending') {
                    value = 'Application pending';
                    onTap = () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Your host application is still under review.',
                          ),
                        ),
                      );
                    };
                  } else {
                    value = 'Apply to list your venue';
                  }
                }

                return ProfileSettingRow(
                  label: 'Host program',
                  value: value,
                  onTap: onTap,
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
