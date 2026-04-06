// ===========================================================================
// Application entry point
// - Initializes Firebase, encryption, and security checks
// - Routes into the role-based entry widget
// ===========================================================================

import 'package:eventbookingapp/pages/role_based_entry.dart';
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

  // Initialize encryption service for AES-256 encryption
  await EncryptionService().initialize();

  // Check for root/jailbreak (security check)
  final bool isRootedOrJailbroken =
      await RootDetectionService().checkAndWarnIfRooted();

  if (isRootedOrJailbroken) {
    await RootDetectionService().blockAccessAndCloseApp();
    return;
  }

  // Launch Flutter app
  // Firebase App Check is required if Storage enforcement is enabled.
  await FirebaseAppCheck.instance.activate(
    // Use strong attestation in release and debug provider only for local dev.
    providerAndroid:
      kReleaseMode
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
