import 'package:curved_navigation_bar/curved_navigation_bar.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/host/host_bottomnav.dart';
import 'package:eventbookingapp/models/user_role.dart';
import 'package:eventbookingapp/pages/booking.dart';
import 'package:eventbookingapp/pages/home.dart';
import 'package:eventbookingapp/pages/messages_inbox_page.dart';
import 'package:eventbookingapp/pages/profile.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class BottomNav extends StatefulWidget {
  const BottomNav({super.key});

  @override
  State<BottomNav> createState() => _BottomNavState();
}

class _BottomNavState extends State<BottomNav> {
  late List<Widget> pages;
  late Home home;
  late Booking booking;
  late MessagesInboxPage messages;
  late Profile profile;
  int currentTabIndex = 0;

  @override
  void initState() {
    home = const Home();
    booking = const Booking();
    messages = const MessagesInboxPage();
    profile = const Profile();
    pages = [home, booking, messages, profile];
    super.initState();
  }

  Future<void> _refreshCurrentTab() async {
    // Recreate tab widgets so each page can re-run its init/load logic.
    if (!mounted) return;
    setState(() {
      home = const Home();
      booking = const Booking();
      messages = const MessagesInboxPage();
      profile = const Profile();
      pages = [home, booking, messages, profile];
    });
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return Scaffold(
      bottomNavigationBar: CurvedNavigationBar(
          height: 65,
          backgroundColor: Colors.white,
          color: Colors.black,
          animationDuration: const Duration(milliseconds: 500),
          onTap: (int index) {
            setState(() {
              currentTabIndex = index;
            });
          },
          items: const [
            Icon(
              Icons.home_outlined,
              color: Colors.white,
              size: 30.0,
            ),
            Icon(Icons.book_outlined, color: Colors.white, size: 30.0),
            Icon(Icons.chat_bubble_outline_rounded,
                color: Colors.white, size: 28.0),
            Icon(Icons.person_outline, color: Colors.white, size: 30.0),
          ]),
      body: RefreshIndicator(
        onRefresh: _refreshCurrentTab,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height,
              child: pages[currentTabIndex],
            ),
          ],
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: uid == null
          ? null
          : StreamBuilder<DocumentSnapshot>(
              stream: FirebaseFirestore.instance.collection('users').doc(uid).snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const SizedBox.shrink();
                final raw = snapshot.data?.data();
                if (raw is! Map<String, dynamic>) return const SizedBox.shrink();
                final roleData = UserRoleData.fromMap(raw, uid);

                final showFab = roleData.role == UserRole.host &&
                    roleData.isHost == true &&
                    roleData.hostStatus == 'approved';

                if (!showFab) return const SizedBox.shrink();

                return Padding(
                  padding: const EdgeInsets.only(bottom: 90, right: 16),
                  child: FloatingActionButton.small(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    onPressed: () {
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const HostBottomNav(),
                        ),
                      );
                    },
                    child: const Icon(Icons.storefront_outlined),
                  ),
                );
              },
            ),
    );
  }
}
