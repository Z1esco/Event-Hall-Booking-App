import 'package:curved_navigation_bar/curved_navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:eventbookingapp/host/host_dashboard.dart';
import 'package:eventbookingapp/host/my_halls.dart';
import 'package:eventbookingapp/host/booking_requests.dart';
import 'package:eventbookingapp/host/host_inbox_page.dart';
import 'package:eventbookingapp/host/host_availability_calendar.dart';
import 'package:eventbookingapp/host/receipt_verification.dart';
import 'package:eventbookingapp/pages/profile.dart';
import 'package:eventbookingapp/pages/role_switch_transition.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/role_service.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';

class HostBottomNav extends StatefulWidget {
  const HostBottomNav({super.key});

  @override
  State<HostBottomNav> createState() => _HostBottomNavState();
}

class _HostBottomNavState extends State<HostBottomNav> {
  final RoleService _roleService = RoleService();
  int currentTabIndex = 0;
  late HostDashboard dashboard;
  late MyHalls myHalls;
  late HostBookingRequests bookingRequests;
  late void Function() _onViewReceiptTap;
  late HostInboxPage hostInbox;
  late HostAvailabilityCalendar calendar;
  late HostReceiptVerification receiptVerification;
  late Profile profile;
  bool _isSwitchingRole = false;

  @override
  void initState() {
    super.initState();
    _onViewReceiptTap = () {
      setState(() {
        currentTabIndex = 5;
      });
    };
    dashboard = const HostDashboard();
    myHalls = const MyHalls();
    bookingRequests = HostBookingRequests(
      onViewReceiptTap: _onViewReceiptTap,
    );
    hostInbox = const HostInboxPage();
    calendar = const HostAvailabilityCalendar();
    receiptVerification = const HostReceiptVerification();
    profile = Profile(key: UniqueKey(), isHostMode: true);
  }

  Future<void> _switchToUser() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty || _isSwitchingRole) return;

    setState(() => _isSwitchingRole = true);
    try {
      await _roleService.switchToUserRole(uid);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const RoleSwitchTransitionPage(
            target: RoleSwitchTarget.user,
            message: 'Switching to user',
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

  Widget _buildRoleSwitchButton() {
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
            onTap: _isSwitchingRole ? null : _switchToUser,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isSwitchingRole)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  else
                    const Icon(Icons.swap_horiz_rounded,
                        color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  const Text(
                    'Switch to User',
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
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton:
          currentTabIndex == 6 ? _buildRoleSwitchButton() : null,
      bottomNavigationBar: CurvedNavigationBar(
        height: 74,
        backgroundColor: Colors.white,
        color: AppColors.primary,
        animationDuration: const Duration(milliseconds: 500),
        onTap: (index) {
          setState(() {
            currentTabIndex = index;
            if (index == 6) {
              profile = Profile(key: UniqueKey(), isHostMode: true);
            }
          });
        },
        items: const [
          Icon(Icons.trending_up_rounded, color: Colors.white, size: 30),
          Icon(Icons.home_work_outlined, color: Colors.white, size: 30),
          Icon(Icons.request_page_outlined, color: Colors.white, size: 30),
          Icon(Icons.chat_bubble_outline_rounded,
              color: Colors.white, size: 30),
          Icon(Icons.calendar_today_rounded, color: Colors.white, size: 30),
          Icon(Icons.verified_user_outlined, color: Colors.white, size: 30),
          Icon(Icons.person_outline, color: Colors.white, size: 30),
        ],
      ),
      body: IndexedStack(
        index: currentTabIndex,
        children: [
          dashboard,
          myHalls,
          bookingRequests,
          hostInbox,
          calendar,
          receiptVerification,
          profile,
        ],
      ),
    );
  }
}
