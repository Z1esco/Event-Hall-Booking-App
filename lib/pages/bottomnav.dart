import 'package:curved_navigation_bar/curved_navigation_bar.dart';
import 'package:eventbookingapp/pages/booking.dart';
import 'package:eventbookingapp/pages/home.dart';
import 'package:eventbookingapp/pages/messages_inbox_page.dart';
import 'package:eventbookingapp/pages/profile.dart';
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
    profile = Profile(key: UniqueKey());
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
      profile = Profile(key: UniqueKey());
      pages = [home, booking, messages, profile];
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: CurvedNavigationBar(
          height: 65,
          backgroundColor: Colors.white,
          color: Colors.black,
          animationDuration: const Duration(milliseconds: 500),
          onTap: (int index) {
            setState(() {
              currentTabIndex = index;
              if (index == 3) {
                profile = Profile(key: UniqueKey());
                pages = [home, booking, messages, profile];
              }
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
    );
  }
}
