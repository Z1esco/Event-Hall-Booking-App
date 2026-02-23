import 'package:curved_navigation_bar/curved_navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:eventbookingapp/host/host_dashboard.dart';
import 'package:eventbookingapp/host/my_halls.dart';
import 'package:eventbookingapp/host/booking_requests.dart';
import 'package:eventbookingapp/pages/profile.dart';

class HostBottomNav extends StatefulWidget {
  const HostBottomNav({Key? key}) : super(key: key);

  @override
  State<HostBottomNav> createState() => _HostBottomNavState();
}

class _HostBottomNavState extends State<HostBottomNav> {
  int currentTabIndex = 0;
  late Widget currentPage;
  late HostDashboard dashboard;
  late MyHalls myHalls;
  late HostBookingRequests bookingRequests;
  late Profile profile;

  @override
  void initState() {
    super.initState();
    dashboard = const HostDashboard();
    myHalls = const MyHalls();
    bookingRequests = const HostBookingRequests();
    profile = const Profile();
    currentPage = dashboard;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: CurvedNavigationBar(
        height: 65,
        backgroundColor: Colors.white,
        color: const Color(0xff6351ec),
        animationDuration: const Duration(milliseconds: 500),
        onTap: (int index) {
          setState(() {
            currentTabIndex = index;
          });
        },
        items: const [
          Icon(Icons.dashboard_outlined, color: Colors.white),
          Icon(Icons.home_work_outlined, color: Colors.white),
          Icon(Icons.request_page_outlined, color: Colors.white),
          Icon(Icons.person_outline, color: Colors.white),
        ],
      ),
      body: IndexedStack(
        index: currentTabIndex,
        children: [
          dashboard,
          myHalls,
          bookingRequests,
          profile,
        ],
      ),
    );
  }
}
