// ===========================================================================
// Application entry point
// - Initializes Stripe, Firebase, encryption, and security checks
// - Routes into the role-based entry widget
// ===========================================================================

import 'package:eventbookingapp/pages/role_based_entry.dart';
import 'package:eventbookingapp/theme/app_theme.dart';
import 'package:eventbookingapp/services/data.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/root_detection_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/material.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Stripe.publishableKey = stripePublishableKey;
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Initialize encryption service for AES-256 encryption
  await EncryptionService().initialize();

  // Check for root/jailbreak (security check)
  await RootDetectionService().checkAndWarnIfRooted();

  // Launch Flutter app
  // Firebase App Check is required if Storage enforcement is enabled.
  await FirebaseAppCheck.instance.activate(
    // For development: force debug provider so App Check token is provided
    // and Storage uploads aren't blocked.
    // ignore: deprecated_member_use
    androidProvider: AndroidProvider.debug,
  );

  // Force-fetch a token once so we can see in logcat if App Check is working.
  // (Hot reload won't re-run main(), so do a full restart to validate.)
  try {
    await FirebaseAppCheck.instance.getToken();
    // ignore: avoid_print
    print('[AppCheck] Token fetched successfully');
  } catch (e) {
    // ignore: avoid_print
    print('[AppCheck] Token fetch failed: $e');
  }

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // Root widget for the application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Halla',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const RoleBasedEntry(),
    );
  }
}
