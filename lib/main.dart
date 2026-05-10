// ===========================================================================
// Application entry point
// - Initializes Firebase, encryption, and security checks
// - Routes into the role-based entry widget
// ===========================================================================

import 'package:eventbookingapp/pages/role_based_entry.dart';
import 'package:eventbookingapp/pages/security_violation_page.dart';
import 'package:eventbookingapp/theme/app_theme.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/root_detection_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Core Security Initialization
  // Initializes AES-256 encryption before any secure storage operations can occur.
  await EncryptionService().initialize();

  // Root Detection Mechanism
  // Actively scans for rooted (Android) or jailbroken (iOS) environments
  // to prevent dynamic analysis or unauthorized hooks.
  final bool isRootedOrJailbroken =
      await RootDetectionService().checkAndWarnIfRooted();

  // Launch Flutter app
  // API Abuse Prevention
  // Firebase App Check ensures requests are originating from an authentic version
  // of the app, defending against botnets and custom API clients.
  await FirebaseAppCheck.instance.activate(
    // Use strong attestation in release and debug provider only for local dev.
    providerAndroid: kReleaseMode
        ? const AndroidPlayIntegrityProvider()
        : const AndroidDebugProvider(),
    providerApple: const AppleAppAttestWithDeviceCheckFallbackProvider(),
  );

  if (!kReleaseMode) {
    // Force-fetch a token in debug builds for quick local verification.
    try {
      await FirebaseAppCheck.instance.getToken();
      debugPrint('[AppCheck] Token fetched successfully');
    } catch (e) {
      debugPrint('[AppCheck] Token fetch failed: $e');
    }
  }

  runApp(MyApp(isRooted: isRootedOrJailbroken));
}

class MyApp extends StatelessWidget {
  final bool isRooted;
  const MyApp({super.key, this.isRooted = false});

  // Set to false for instant rollback to previous visual system.
  static const bool _useMaterial3Refresh = true;

  // Root widget for the application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Halla',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(useMaterial3Refresh: _useMaterial3Refresh),
      // Hardened Entry Route
      // If a root violation was detected, the user is locked out entirely.
      home:
          isRooted ? const SecurityViolationPage() : const WelcomeSplashGate(),
    );
  }
}

class WelcomeSplashGate extends StatefulWidget {
  const WelcomeSplashGate({super.key});

  @override
  State<WelcomeSplashGate> createState() => _WelcomeSplashGateState();
}

class _WelcomeSplashGateState extends State<WelcomeSplashGate> {
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() {
        _showSplash = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_showSplash) {
      final double screenWidth = MediaQuery.of(context).size.width;
      final double logoWidth = screenWidth < 600 ? screenWidth * 0.64 : 360;
      final colorScheme = Theme.of(context).colorScheme;

      return Scaffold(
        backgroundColor: colorScheme.surfaceContainerLow,
        body: Center(
          child: Image.asset(
            'images/halla_logo_transparent.png',
            width: logoWidth,
            fit: BoxFit.contain,
          ),
        ),
      );
    }

    return const RoleBasedEntry();
  }
}
