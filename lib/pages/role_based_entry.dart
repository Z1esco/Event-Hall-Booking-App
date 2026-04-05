// ===========================================================================
// Role-based app entry
// - Decides which home screen to show based on user role
// - Falls back to sign-up when no user is found
// ===========================================================================

import 'package:eventbookingapp/host/host_bottomnav.dart';
import 'package:eventbookingapp/models/user_role.dart';
import 'package:eventbookingapp/pages/bottomnav.dart';
import 'package:eventbookingapp/pages/signup.dart';
import 'package:eventbookingapp/pages/verify_account.dart';
import 'package:eventbookingapp/services/role_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class RoleBasedEntry extends StatefulWidget {
  const RoleBasedEntry({Key? key}) : super(key: key);

  @override
  State<RoleBasedEntry> createState() => _RoleBasedEntryState();
}

class _RoleBasedEntryState extends State<RoleBasedEntry> {
  final RoleService _roleService = RoleService();
  bool _isLoading = true;
  Widget? _homeWidget;

  @override
  void initState() {
    super.initState();
    _determineRole();
  }

  Future<void> _determineRole() async {
    try {
      String? userId = await SharedpreferenceHelper().getUserId();

      if (userId == null || userId.isEmpty) {
        // User not logged in
        setState(() {
          _homeWidget = SignUp();
          _isLoading = false;
        });
        return;
      }

      // Check Firebase Auth state — user might have been deleted or signed out
      final firebaseUser = FirebaseAuth.instance.currentUser;
      if (firebaseUser == null) {
        // Auth session expired — go to sign up
        await SharedpreferenceHelper().clearUserData();
        setState(() {
          _homeWidget = SignUp();
          _isLoading = false;
        });
        return;
      }

      // Reload to get latest email verification status
      await firebaseUser.reload();
      final refreshedUser = FirebaseAuth.instance.currentUser;

      // If email not verified, redirect to verification page
      if (refreshedUser != null && !refreshedUser.emailVerified) {
        final email = await SharedpreferenceHelper().getUserEmail() ?? '';
        final phone = await SharedpreferenceHelper().getPhoneNumber() ?? '';
        setState(() {
          _homeWidget = VerifyAccountPage(email: email, phone: phone);
          _isLoading = false;
        });
        return;
      }

      // Get user role
      UserRoleData? roleData = await _roleService.getUserRole(userId);

      if (roleData == null) {
        // User doesn't have role data, default to user
        setState(() {
          _homeWidget = BottomNav();
          _isLoading = false;
        });
        return;
      }

      // Update last login
      await _roleService.updateLastLogin(userId);

      // Route based on role
      Widget home;
      switch (roleData.role) {
        case UserRole.admin:
          // Admins use web dashboard - show user panel with notification
          home = BottomNav();
          Future.delayed(const Duration(milliseconds: 500), () {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Admin access available on web dashboard'),
                  backgroundColor: Colors.blue,
                  duration: Duration(seconds: 3),
                ),
              );
            }
          });
          break;
        case UserRole.host:
          home = const HostBottomNav();
          break;
        case UserRole.user:
          home = BottomNav();
          break;
      }

      setState(() {
        _homeWidget = home;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('[RoleBasedEntry] Error determining role: $e');
      // Default to sign up on error
      setState(() {
        _homeWidget = SignUp();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 20),
              Text('Loading...', style: TextStyle(fontSize: 16)),
            ],
          ),
        ),
      );
    }

    return _homeWidget ?? SignUp();
  }
}
