import 'package:eventbookingapp/pages/bottomnav.dart';
import 'package:eventbookingapp/services/database.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/input_validation_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthMethods {
  final FirebaseAuth auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();
  final InputValidationService _validator = InputValidationService();

  Future<User?> getCurrentUser() async {
    return auth.currentUser;
  }

  Future<void> signInWithGoogle(BuildContext context) async {
    try {
      final GoogleSignInAccount? googleSignInAccount = await _googleSignIn.signIn();

      if (googleSignInAccount == null) {
        // User cancelled the sign-in
        return;
      }

      final GoogleSignInAuthentication googleSignInAuthentication =
          await googleSignInAccount.authentication;

      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleSignInAuthentication.accessToken,
        idToken: googleSignInAuthentication.idToken,
      );

      final UserCredential userCredential = await auth.signInWithCredential(credential);
      final User? userDetails = userCredential.user;

      if (userDetails != null) {
        String emailToSave = userDetails.email ?? "";
        String nameToSave = userDetails.displayName ?? "";
        String imageToSave = userDetails.photoURL ?? "";
        String uidToSave = userDetails.uid;

        await SharedpreferenceHelper().saveUserId(uidToSave);
        await SharedpreferenceHelper().saveUserEmail(emailToSave); // Will be encrypted in shared_pref
        await SharedpreferenceHelper().saveUserName(nameToSave);
        await SharedpreferenceHelper().saveUserImage(imageToSave);

        // Encrypt email before saving to Firestore
        String encryptedEmail = EncryptionService().encrypt(emailToSave);

        Map<String, dynamic> userInfoMap = {
          "Name": nameToSave,
          "Image": imageToSave,
          "Email": encryptedEmail,  // Store encrypted email in Firestore
          "Id": uidToSave,
        };

        await DatabaseMethods().addUserDetail(userInfoMap, uidToSave);

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              backgroundColor: Colors.green,
              content: Text("Registered Successfully",
                  style: TextStyle(fontSize: 20.0))));
          Navigator.pushReplacement(context,
              MaterialPageRoute(builder: (context) => const BottomNav()));
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("An error occurred during sign-in: $e")));
      }
    }
  }

  /// Register with Email and Password
  Future<void> registerWithEmail({
    required String email,
    required String password,
    required String name,
    required BuildContext context,
  }) async {
    try {
      // Validate and sanitize inputs before registration
      if (!_validator.isValidEmail(email)) {
        throw FirebaseAuthException(code: 'invalid-email', message: 'Invalid email format');
      }
      if (!_validator.isValidName(name)) {
        throw FirebaseAuthException(code: 'invalid-name', message: 'Invalid name format');
      }

      String sanitizedEmail = _validator.sanitizeText(email, maxLength: 255);
      String sanitizedName = _validator.sanitizeText(name, maxLength: 100);

      final UserCredential userCredential = await auth.createUserWithEmailAndPassword(
        email: sanitizedEmail,
        password: password,
      );

      final User? user = userCredential.user;

      if (user != null) {
        // Update display name
        await user.updateDisplayName(sanitizedName);

        String uidToSave = user.uid;
        String emailToSave = sanitizedEmail;
        String nameToSave = sanitizedName;
        String imageToSave = ""; // No image for email registration

        await SharedpreferenceHelper().saveUserId(uidToSave);
        await SharedpreferenceHelper().saveUserEmail(emailToSave);
        await SharedpreferenceHelper().saveUserName(nameToSave);
        await SharedpreferenceHelper().saveUserImage(imageToSave);

        // Encrypt email before saving to Firestore
        String encryptedEmail = EncryptionService().encrypt(emailToSave);

        Map<String, dynamic> userInfoMap = {
          "Name": nameToSave,
          "Image": imageToSave,
          "Email": encryptedEmail,
          "Id": uidToSave,
        };

        await DatabaseMethods().addUserDetail(userInfoMap, uidToSave);

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              backgroundColor: Colors.green,
              content: Text("Registration Successful!",
                  style: TextStyle(fontSize: 20.0))));
          Navigator.pushReplacement(context,
              MaterialPageRoute(builder: (context) => const BottomNav()));
        }
      }
    } on FirebaseAuthException catch (e) {
      String message = "Registration failed";
      if (e.code == 'weak-password') {
        message = 'The password provided is too weak.';
      } else if (e.code == 'email-already-in-use') {
        message = 'An account already exists for that email.';
      } else if (e.code == 'invalid-email') {
        message = 'The email address is invalid.';
      }
      
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(message), backgroundColor: Colors.red));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Error: $e")));
      }
    }
  }

  /// Sign in with Email and Password
  Future<void> signInWithEmail({
    required String email,
    required String password,
    required BuildContext context,
  }) async {
    try {
      final UserCredential userCredential = await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      final User? user = userCredential.user;

      if (user != null) {
        String uidToSave = user.uid;
        String emailToSave = email;
        String nameToSave = user.displayName ?? "User";
        String imageToSave = user.photoURL ?? "";

        await SharedpreferenceHelper().saveUserId(uidToSave);
        await SharedpreferenceHelper().saveUserEmail(emailToSave);
        await SharedpreferenceHelper().saveUserName(nameToSave);
        await SharedpreferenceHelper().saveUserImage(imageToSave);

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              backgroundColor: Colors.green,
              content: Text("Login Successful!",
                  style: TextStyle(fontSize: 20.0))));
          Navigator.pushReplacement(context,
              MaterialPageRoute(builder: (context) => const BottomNav()));
        }
      }
    } on FirebaseAuthException catch (e) {
      String message = "Login failed";
      if (e.code == 'user-not-found') {
        message = 'No user found for that email.';
      } else if (e.code == 'wrong-password') {
        message = 'Wrong password provided.';
      } else if (e.code == 'invalid-email') {
        message = 'The email address is invalid.';
      } else if (e.code == 'user-disabled') {
        message = 'This user has been disabled.';
      }
      
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(message), backgroundColor: Colors.red));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Error: $e")));
      }
    }
  }


  Future<void> signOut(BuildContext context) async {
    try {
      await _googleSignIn.signOut();
      await auth.signOut();
      await SharedpreferenceHelper().clearUserData();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Error signing out: $e")));
      }
    }
  }

  Future<void> deleteuser(BuildContext context) async {
    try {
      User? user = auth.currentUser;
      if (user != null) {
        // It's good practice to disconnect from Google services as well.
        await _googleSignIn.disconnect();
        await user.delete();
        await SharedpreferenceHelper().clearUserData();
      }
    } catch (e) {
       if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Error deleting user: $e")));
      }
    }
  }
}
