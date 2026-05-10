import 'dart:async';

import 'package:eventbookingapp/host/host_bottomnav.dart';
import 'package:eventbookingapp/pages/bottomnav.dart';
import 'package:eventbookingapp/pages/role_based_entry.dart';
import 'package:flutter/material.dart';

enum RoleSwitchTarget { host, user, auto }

class RoleSwitchTransitionPage extends StatefulWidget {
  const RoleSwitchTransitionPage({
    super.key,
    this.target = RoleSwitchTarget.auto,
    this.message,
  });

  final RoleSwitchTarget target;
  final String? message;

  @override
  State<RoleSwitchTransitionPage> createState() =>
      _RoleSwitchTransitionPageState();
}

class _RoleSwitchTransitionPageState extends State<RoleSwitchTransitionPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _scaleAnimation;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    );
    _scaleAnimation = Tween<double>(begin: 0.94, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOut,
      ),
    );

    _timer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      final Widget destination;
      switch (widget.target) {
        case RoleSwitchTarget.host:
          destination = const HostBottomNav();
          break;
        case RoleSwitchTarget.user:
          destination = const BottomNav();
          break;
        case RoleSwitchTarget.auto:
          destination = const RoleBasedEntry();
          break;
      }
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => destination),
        (Route<dynamic> route) => false,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final screenWidth = MediaQuery.of(context).size.width;
    final logoWidth = screenWidth < 600 ? screenWidth * 0.52 : 280.0;

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLow,
      body: Center(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  'images/halla_logo_transparent.png',
                  width: logoWidth,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 18),
                Text(
                  widget.message ?? 'Switching...',
                  style: TextStyle(
                    color: colorScheme.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: 180,
                  child: LinearProgressIndicator(
                    minHeight: 4,
                    backgroundColor:
                        colorScheme.primary.withValues(alpha: 0.14),
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
