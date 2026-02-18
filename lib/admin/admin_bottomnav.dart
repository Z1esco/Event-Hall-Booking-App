import 'package:curved_navigation_bar/curved_navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:eventbookingapp/admin/admin_dashboard.dart';
import 'package:eventbookingapp/admin/review_applications.dart';
import 'package:eventbookingapp/admin/manage_users.dart';
import 'package:eventbookingapp/admin/system_logs.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

class AdminBottomNav extends StatefulWidget {
  const AdminBottomNav({Key? key}) : super(key: key);

  @override
  State<AdminBottomNav> createState() => _AdminBottomNavState();
}

class _AdminBottomNavState extends State<AdminBottomNav> {
  int currentTabIndex = 0;
  late Widget currentPage;
  late AdminDashboard dashboard;
  late ReviewApplications applications;
  late ManageUsers users;
  late SystemLogs logs;

  @override
  void initState() {
    super.initState();
    dashboard = const AdminDashboard();
    applications = const ReviewApplications();
    users = const ManageUsers();
    logs = const SystemLogs();
    currentPage = dashboard;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: CurvedNavigationBar(
        height: 65,
        backgroundColor: Colors.white,
        color: AppColors.primary,
        animationDuration: const Duration(milliseconds: 500),
        onTap: (int index) {
          setState(() {
            currentTabIndex = index;
          });
        },
        items: const [
          Icon(Icons.dashboard_outlined, color: Colors.white),
          Icon(Icons.assignment_outlined, color: Colors.white),
          Icon(Icons.people_outline, color: Colors.white),
          Icon(Icons.list_alt_outlined, color: Colors.white),
        ],
      ),
      body: IndexedStack(
        index: currentTabIndex,
        children: [
          dashboard,
          applications,
          users,
          logs,
        ],
      ),
    );
  }
}
