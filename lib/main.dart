import 'package:eventbookingapp/admin/admin_login.dart';
import 'package:eventbookingapp/admin/home_admin.dart';
import 'package:eventbookingapp/admin/hall_manage.dart';
import 'package:eventbookingapp/admin/upload_hall.dart';
import 'package:eventbookingapp/pages/booking.dart';
import 'package:eventbookingapp/pages/bottomnav.dart';
import 'package:eventbookingapp/pages/categories_event.dart';
import 'package:eventbookingapp/pages/detail_page.dart';
import 'package:eventbookingapp/pages/home.dart';
import 'package:eventbookingapp/pages/profile.dart';
import 'package:eventbookingapp/pages/signup.dart';
import 'package:eventbookingapp/pages/role_based_entry.dart';
import 'package:eventbookingapp/services/data.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'firebase_options.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/root_detection_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Stripe.publishableKey = publishedkey;
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  
  // Initialize encryption service for AES-256 encryption
  await EncryptionService().initialize();
  
  // Check for root/jailbreak (security check)
  await RootDetectionService().checkAndWarnIfRooted();
  
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
        title: 'Event Booking App',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff6351ec)),
          useMaterial3: true,
        ),
        home: const RoleBasedEntry());
  }
}


