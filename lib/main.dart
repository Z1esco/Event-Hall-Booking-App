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
