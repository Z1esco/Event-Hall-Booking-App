import 'package:curved_navigation_bar/curved_navigation_bar.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/pages/my_requests.dart';
import 'package:eventbookingapp/pages/home.dart';
import 'package:eventbookingapp/pages/messages_inbox_page.dart';
import 'package:eventbookingapp/pages/notifications_page.dart';
import 'package:eventbookingapp/pages/profile.dart';
import 'package:eventbookingapp/pages/role_switch_transition.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/role_service.dart';
import 'package:eventbookingapp/services/user_notifications_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class BottomNav extends StatefulWidget {
  const BottomNav({super.key});

  @override
  State<BottomNav> createState() => _BottomNavState();
}

class _BottomNavState extends State<BottomNav> {
  final RoleService _roleService = RoleService();
  final UserNotificationsService _notificationsService =
      UserNotificationsService();
  late List<Widget> pages;
  late Home home;
  late MyRequests booking;
  late MessagesInboxPage messages;
  late NotificationsPage notifications;
  late Profile profile;
  int currentTabIndex = 0;
  bool _isSwitchingRole = false;

  @override
  void initState() {
    home = const Home();
    booking = const MyRequests();
    messages = const MessagesInboxPage();
    notifications = const NotificationsPage();
    profile = Profile(key: UniqueKey(), isHostMode: false);
    pages = [home, booking, messages, notifications, profile];
    super.initState();
  }

  Future<void> _refreshCurrentTab() async {
    // Recreate tab widgets so each page can re-run its init/load logic.
    if (!mounted) return;
    setState(() {
      home = const Home();
      booking = const MyRequests();
      messages = const MessagesInboxPage();
      notifications = const NotificationsPage();
      profile = Profile(key: UniqueKey(), isHostMode: false);
      pages = [home, booking, messages, notifications, profile];
    });
  }

  Widget _buildNotificationNavIcon() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      return const Icon(
        Icons.notifications_none_rounded,
        color: Colors.white,
        size: 30.0,
      );
    }

    return StreamBuilder<int>(
      stream: _notificationsService.unreadCountStream(uid),
      builder: (context, snapshot) {
        final unread = snapshot.data ?? 0;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            const Icon(
              Icons.notifications_none_rounded,
              color: Colors.white,
              size: 30.0,
            ),
            if (unread > 0)
              Positioned(
                right: -6,
                top: -4,
                child: Container(
                  constraints:
                      const BoxConstraints(minWidth: 16, minHeight: 16),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.red.shade600,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white, width: 1),
                  ),
                  child: Text(
                    unread > 99 ? '99+' : unread.toString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  // Switches the current user's active UI from 'User' to 'Host'.
  // It updates their role claim in Firestore, forces a token refresh,
  // and redirects them to the Host Dashboard via a transition screen.
  Future<void> _switchToHost(String uid) async {
    if (_isSwitchingRole) return;
    final resolvedUid = FirebaseAuth.instance.currentUser?.uid ?? uid;
    if (resolvedUid.isEmpty) return;
    setState(() => _isSwitchingRole = true);
    try {
      await _roleService.switchToHostRole(resolvedUid);
      await FirebaseAuth.instance.currentUser?.getIdToken(true);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const RoleSwitchTransitionPage(
            target: RoleSwitchTarget.host,
            message: 'Switching to host',
          ),
        ),
        (route) => false,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppErrorMessages.forUser(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSwitchingRole = false);
    }
  }

  // Builds the floating "Switch to Host" button.
  // It listens to the user's Firestore document in real-time. The button only
  // appears if `isHost` == true and `hostStatus` == 'approved'.
  Widget _buildRoleSwitchButton() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      return const SizedBox.shrink();
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream:
          FirebaseFirestore.instance.collection('users').doc(uid).snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() ?? const <String, dynamic>{};
        final isHost = data['isHost'] == true;
        final hostStatus = (data['hostStatus'] ?? '').toString();
        final role = (data['role'] ?? 'user').toString();
        final canSwitchToHost =
            isHost && hostStatus == 'approved' && role != 'host';

        if (!canSwitchToHost) {
          return const SizedBox.shrink();
        }

        return SafeArea(
          minimum: const EdgeInsets.only(bottom: 10),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: const LinearGradient(
                colors: [Color(0xFF0E0E10), Color(0xFF1F1F24)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _isSwitchingRole ? null : () => _switchToHost(uid),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isSwitchingRole)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      else
                        const Icon(Icons.swap_horiz_rounded,
                            color: Colors.white, size: 18),
                      const SizedBox(width: 8),
                      const Text(
                        'Switch to Host',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton:
          currentTabIndex == 4 ? _buildRoleSwitchButton() : null,
      bottomNavigationBar: CurvedNavigationBar(
          height: 65,
          backgroundColor: Colors.white,
          color: Colors.black,
          animationDuration: const Duration(milliseconds: 500),
          onTap: (index) {
            setState(() {
              currentTabIndex = index;
              if (index == 4) {
                notifications = const NotificationsPage();
                profile = Profile(key: UniqueKey(), isHostMode: false);
                pages = [home, booking, messages, notifications, profile];
              }
            });
          },
          items: [
            const Icon(
              Icons.home_outlined,
              color: Colors.white,
              size: 30.0,
            ),
            const Icon(Icons.book_outlined, color: Colors.white, size: 30.0),
            const Icon(Icons.chat_bubble_outline_rounded,
                color: Colors.white, size: 28.0),
            _buildNotificationNavIcon(),
            const Icon(Icons.person_outline, color: Colors.white, size: 30.0),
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
    );
  }
}
