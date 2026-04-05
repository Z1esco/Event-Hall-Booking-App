// ===========================================================================
// Sign-up / entry screen
// - Onboarding for new users
// - Provides Google sign-in and email/password entry points
// ===========================================================================

import 'package:eventbookingapp/pages/bottomnav.dart';
import 'package:eventbookingapp/pages/email_login.dart';
import 'package:eventbookingapp/services/auth.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:flutter/material.dart';

class SignUp extends StatefulWidget {
  const SignUp({super.key});

  @override
  State<SignUp> createState() => _SignUpState();
}

class _SignUpState extends State<SignUp> {
  bool _isSigningIn = false;

  Future<void> _handleGoogleSignIn() async {
    if (mounted) {
      setState(() {
        _isSigningIn = true;
      });
    }

    try {
      await AuthMethods().signInWithGoogle(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('An error occurred: ${e.toString()}')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSigningIn = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black),
          onPressed: () {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (context) => const BottomNav()),
              (Route<dynamic> route) => false,
            );
          },
        ),
      ),
      body: SingleChildScrollView(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(height: MediaQuery.of(context).size.height * 0.02),

              // OnBoarding Image
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.asset(
                  'images/onboarding.png',
                  height: MediaQuery.of(context).size.height * 0.25,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      height: MediaQuery.of(context).size.height * 0.25,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.celebration_rounded,
                          size: 80,
                          color: AppColors.primary,
                        ),
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 20.0),
              const Text(
                "Unlock the Future of",
                style: TextStyle(
                    color: Colors.black,
                    fontSize: 28.0,
                    fontWeight: FontWeight.bold),
              ),
              const Text(
                "Halla",
                style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 28.0,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 25.0),
              const Text(
                "Discover, book, and experience unforgettable moments effortlessly!",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.black54, fontSize: 18.0),
              ),
              const SizedBox(height: 40.0),
              _isSigningIn
                  ? const CircularProgressIndicator()
                  : GestureDetector(
                      onTap: _handleGoogleSignIn,
                      child: Container(
                        height: 60,
                        decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(30)),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // Google Logo
                            Image.asset(
                              'images/google.png',
                              height: 24,
                              width: 24,
                              errorBuilder: (context, error, stackTrace) {
                                return const Icon(Icons.login,
                                    color: Colors.white, size: 24);
                              },
                            ),

                            const SizedBox(width: 15.0),
                            const Text(
                              "Sign in with Google",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 20.0),
                            ),
                          ],
                        ),
                      ),
                    ),
              const SizedBox(height: 20.0),

              // Email/Password Login Button
              GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => const EmailLoginPage()),
                  );
                },
                child: Container(
                  height: 60,
                  decoration: BoxDecoration(
                      color: Colors.white,
                      border:
                          Border.all(color: AppColors.primary, width: 2),
                      borderRadius: BorderRadius.circular(30)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.email_outlined,
                          color: AppColors.primary, size: 24),
                      const SizedBox(width: 15.0),
                      const Text(
                        "Sign in",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold,
                            fontSize: 20.0),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: MediaQuery.of(context).size.height * 0.05),
            ],
          ),
        ),
      ),
    );
  }
}
