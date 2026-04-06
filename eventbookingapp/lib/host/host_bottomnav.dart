import 'package:curved_navigation_bar/curved_navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:eventbookingapp/host/host_dashboard.dart';
import 'package:eventbookingapp/host/my_halls.dart';
import 'package:eventbookingapp/host/booking_requests.dart';
import 'package:eventbookingapp/host/host_inbox_page.dart';
import 'package:eventbookingapp/host/host_availability_calendar.dart';
import 'package:eventbookingapp/pages/profile.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

class HostBottomNav extends StatefulWidget {
  const HostBottomNav({Key? key}) : super(key: key);

  @override
  State<HostBottomNav> createState() => _HostBottomNavState();
}

class _HostBottomNavState extends State<HostBottomNav> {
  int currentTabIndex = 0;
  late HostDashboard dashboard;
  late MyHalls myHalls;
  late HostBookingRequests bookingRequests;
  late HostInboxPage hostInbox;
  late HostAvailabilityCalendar calendar;
  late Profile profile;

  @override
  void initState() {
    super.initState();
    dashboard = const HostDashboard();
    myHalls = const MyHalls();
    bookingRequests = const HostBookingRequests();
    hostInbox = const HostInboxPage();
    calendar = const HostAvailabilityCalendar();
    profile = Profile(key: UniqueKey());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: CurvedNavigationBar(
        height: 74,
        backgroundColor: Colors.white,
        color: AppColors.primary,
        animationDuration: const Duration(milliseconds: 500),
        onTap: (int index) {
          setState(() {
            currentTabIndex = index;
            if (index == 5) {
              profile = Profile(key: UniqueKey());
            }
          });
        },
        items: const [
          Icon(Icons.trending_up_rounded, color: Colors.white, size: 30),
          Icon(Icons.home_work_outlined, color: Colors.white, size: 30),
          Icon(Icons.request_page_outlined, color: Colors.white, size: 30),
          Icon(Icons.chat_bubble_outline_rounded, color: Colors.white, size: 30),
          Icon(Icons.calendar_today_rounded, color: Colors.white, size: 30),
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
          profile,
        ],
      ),
    );
  }
}
