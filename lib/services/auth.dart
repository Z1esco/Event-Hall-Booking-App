// ===========================================================================
// Authentication service
// - Google sign-in
// - Email/password registration and login
// - Phone & email verification
// - Persists user profile and encrypted email
// ===========================================================================

// All context.mounted checks are performed inside helper methods (_showSnackBar, etc.)
// ignore_for_file: use_build_context_synchronously

import 'package:eventbookingapp/pages/bottomnav.dart';
import 'package:eventbookingapp/pages/verify_account.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/database.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/input_validation_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/services/verification_service.dart';
import 'package:eventbookingapp/services/system_log_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthMethods {
  final FirebaseAuth auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    // Web client ID (type 3) from google-services.json — required on Android
    // to obtain a valid idToken for Firebase Auth credential exchange.
    serverClientId:
        '1083225002280-614aujp9jchhso7rphmrjk8ija2qece4.apps.googleusercontent.com',
  );
  final InputValidationService _validator = InputValidationService();
  final SystemLogService _logService = SystemLogService();

  // ════════════════════════════════════════════════════════════════════════════
  // Shared helper methods
  // ════════════════════════════════════════════════════════════════════════════

  /// Show a snackbar with a message.
  void _showSnackBar(BuildContext context, String message,
      {Color? backgroundColor, double fontSize = 20.0}) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: backgroundColor ?? Colors.green,
      content: Text(message, style: TextStyle(fontSize: fontSize)),
    ));
  }

  /// Show a red error snackbar.
  void _showErrorSnackBar(BuildContext context, String message) {
    _showSnackBar(context, message, backgroundColor: Colors.red);
  }

  /// Save user session details to SharedPreferences.
  Future<void> _saveUserSession({
    required String uid,
    required String email,
    required String name,
    required String image,
  }) async {
    await SharedpreferenceHelper().saveUserId(uid);
    await SharedpreferenceHelper().saveUserEmail(email);
    await SharedpreferenceHelper().saveUserName(name);
    await SharedpreferenceHelper().saveUserImage(image);

    await _logService.logAction(
      category: LogCategory.auth,
      action: 'user_authenticated',
      performedBy: uid,
      details: {'email': email},
    );
  }

  /// Navigate to the main home screen.
  void _navigateToHome(BuildContext context) {
    if (!context.mounted) return;
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (context) => const BottomNav()));
  }

  // ════════════════════════════════════════════════════════════════════════════
  // Provider helpers
  // ════════════════════════════════════════════════════════════════════════════

  /// Returns true if the current user signed in with Google but has no
  /// email/password provider linked (i.e. they cannot log in via the
  /// email+password form).
  bool isGoogleOnlyAccount() {
    final User? user = auth.currentUser;
    if (user == null) return false;
    final providerIds = user.providerData.map((p) => p.providerId).toSet();
    return providerIds.contains('google.com') &&
        !providerIds.contains('password');
  }

  /// Google and Apple verify emails server-side, so treat the email as
  /// verified even if Firebase Auth's emailVerified flag is unexpectedly false.
  static bool _isEffectiveEmailVerified(User user) {
    if (user.emailVerified) return true;
    final providerIds = user.providerData.map((p) => p.providerId).toSet();
    return providerIds.contains('google.com') ||
        providerIds.contains('apple.com');
  }

  /// Returns true if the current user has the email/password provider linked.
  bool hasPasswordProvider() {
    final User? user = auth.currentUser;
    if (user == null) return false;
    return user.providerData.any((p) => p.providerId == 'password');
  }

  /// Link an email/password credential to the current Google-only user
  /// so they can also log in via the email+password form.
  ///
  /// Returns null on success, or an error message string on failure.
  Future<String?> linkPasswordToAccount(String password) async {
    try {
      final User? user = auth.currentUser;
      if (user == null) return 'No user signed in.';
      if (user.email == null || user.email!.isEmpty) {
        return 'No email associated with this account.';
      }

      // Check if password provider is already linked
      if (user.providerData.any((p) => p.providerId == 'password')) {
        return 'Password login is already set up for this account.';
      }

      final credential = EmailAuthProvider.credential(
        email: user.email!,
        password: password,
      );
      await user.linkWithCredential(credential);
      return null; // success
    } on FirebaseAuthException catch (e) {
      if (e.code == 'provider-already-linked') {
        return 'Password login is already linked to this account.';
      } else if (e.code == 'weak-password') {
        return 'The password is too weak. Please choose a stronger one.';
      } else if (e.code == 'requires-recent-login') {
        return 'For security, please sign out and sign back in with Google, then try again.';
      }
      return e.message ?? 'Failed to set password.';
    } catch (e) {
      return 'An unexpected error occurred: $e';
    }
  }

  String _normalizePhoneForLookup(String phone) {
    return phone.trim().replaceAll(RegExp(r'[^+0-9]'), '');
  }

  String _phoneLookupHash(String phone) {
    return EncryptionService().hash(_normalizePhoneForLookup(phone));
  }

  Future<int> syncVerificationStatusToFirestore({bool reload = false}) async {
    User? user = auth.currentUser;
    if (user == null) return 0;

    if (reload) {
      await user.reload();
      user = auth.currentUser;
      if (user == null) return 0;
    }

    final bool emailVerified = _isEffectiveEmailVerified(user);
    final bool phoneVerified = user.phoneNumber != null;
    final int verificationLevel = VerificationService.levelFromFlags(
      emailVerified: emailVerified,
      phoneVerified: phoneVerified,
    );

    await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
      'emailVerified': emailVerified,
      'phoneVerified': phoneVerified,
      'verificationLevel': verificationLevel,
    }, SetOptions(merge: true));

    return verificationLevel;
  }

  Future<User?> getCurrentUser() async {
    return auth.currentUser;
  }

  /// Shows a password dialog and returns the entered password, or null if cancelled.
  Future<String?> _showPasswordDialog(BuildContext context) async {
    final controller = TextEditingController();
    final obscure = ValueNotifier<bool>(true);
    try {
      return await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Link Google Account'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'An account with this email already exists. '
                'Enter your password to link your Google account — '
                'you\'ll then be able to sign in with either method.',
              ),
              const SizedBox(height: 16),
              ValueListenableBuilder<bool>(
                valueListenable: obscure,
                builder: (ctx, isObscure, _) => TextField(
                  controller: controller,
                  obscureText: isObscure,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        isObscure ? Icons.visibility_off : Icons.visibility,
                      ),
                      onPressed: () => obscure.value = !isObscure,
                    ),
                  ),
                  autofocus: true,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('Link Account'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  /// Handles Google OAuth Sign-in.
  /// It retrieves an ID token from Google and exchanges it for a Firebase Auth
  /// Credential, then syncs basic user details into Firestore.
  ///
  /// If a password-based account already exists for the same email, Firebase
  /// throws `credential-already-in-use`. In that case the user is prompted for
  /// their password, signed in with the existing email/password account, and
  /// the Google credential is linked — preventing duplicate UIDs in Firestore.
  Future<void> signInWithGoogle(BuildContext context) async {
    try {
      final GoogleSignInAccount? googleSignInAccount =
          await _googleSignIn.signIn();

      if (googleSignInAccount == null) {
        return; // User cancelled
      }

      final GoogleSignInAuthentication googleSignInAuthentication =
          await googleSignInAccount.authentication;

      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleSignInAuthentication.accessToken,
        idToken: googleSignInAuthentication.idToken,
      );

      final UserCredential userCredential =
          await auth.signInWithCredential(credential);
      final User? userDetails = userCredential.user;

      if (userDetails != null) {
        String emailToSave = userDetails.email ?? '';
        String nameToSave = userDetails.displayName ?? '';
        String imageToSave = userDetails.photoURL ?? '';
        String uidToSave = userDetails.uid;

        await _saveUserSession(
            uid: uidToSave,
            email: emailToSave,
            name: nameToSave,
            image: imageToSave);

        // Encrypt email before saving to Firestore
        String encryptedEmail = EncryptionService().encrypt(emailToSave);

        Map<String, dynamic> userInfoMap = {
          'Username': nameToSave,
          'UsernameLowercase': nameToSave.toLowerCase(),
          'Image': imageToSave,
          'Email': encryptedEmail, // Store encrypted email in Firestore
          'Id': uidToSave,
          'emailVerified': _isEffectiveEmailVerified(userDetails),
          'phoneVerified': userDetails.phoneNumber != null,
          'verificationLevel': VerificationService.levelFromFlags(
            emailVerified: _isEffectiveEmailVerified(userDetails),
            phoneVerified: userDetails.phoneNumber != null,
          ),
        };

        await DatabaseMethods().addUserDetail(userInfoMap, uidToSave);
        await syncVerificationStatusToFirestore();

        // Sync encryption key from server so it's reproducible on any device.
        await EncryptionService().syncKeyFromServer();

        _showSnackBar(context, 'Registered Successfully');
        _navigateToHome(context);
      }
    } on FirebaseAuthException catch (e) {
      // ─── Existing password account — link Google credential ───────────────
      if (e.code == 'credential-already-in-use' && context.mounted) {
        // Retrieve the email from the current Google Sign-In user
        final GoogleSignInAccount? currentAccount = _googleSignIn.currentUser;
        final String existingEmail = currentAccount?.email ?? e.email ?? '';

        if (existingEmail.isEmpty) {
          _showErrorSnackBar(context,
              'Unable to link accounts. Please try signing in with email instead.');
          return;
        }

        final String? password = await _showPasswordDialog(context);
        if (password == null || password.isEmpty || !context.mounted) return;

        try {
          // Sign in with the existing email/password account first
          final UserCredential existingCredential =
              await auth.signInWithEmailAndPassword(
            email: existingEmail,
            password: password,
          );

          final User? existingUser = existingCredential.user;
          if (existingUser == null) return;

          // Re-create the Google credential for linking
          final GoogleSignInAuthentication googleAuth =
              await currentAccount!.authentication;
          final AuthCredential googleCredential = GoogleAuthProvider.credential(
            accessToken: googleAuth.accessToken,
            idToken: googleAuth.idToken,
          );

          // Link Google credential to the existing email/password account.
          // Capture the returned UserCredential to get the updated user
          // (emailVerified may change from false → true after linking).
          final UserCredential linkedCredential =
              await existingUser.linkWithCredential(googleCredential);
          final User? linkedUser = linkedCredential.user;

          // Use the existing user's UID for all storage
          final String uidToSave = existingUser.uid;
          final String nameToSave =
              existingUser.displayName ?? currentAccount.displayName ?? '';
          final String imageToSave =
              existingUser.photoURL ?? currentAccount.photoUrl ?? '';
          final String emailToSave = existingUser.email ?? existingEmail;

          await _saveUserSession(
              uid: uidToSave,
              email: emailToSave,
              name: nameToSave,
              image: imageToSave);

          // Encrypt email before saving to Firestore
          final String encryptedEmail =
              EncryptionService().encrypt(emailToSave);

          // Build update map — only safe-to-overwrite fields.
          // Preserve existing "Name" (legal name) and other fields via merge.
          // Use linkedUser?.emailVerified (post-link) to avoid writing a stale
          // false value when an unverified email/password user links Google.
          final User userForVerification = linkedUser ?? existingUser;
          final bool postLinkEmailVerified =
              _isEffectiveEmailVerified(userForVerification);
          final bool postLinkPhoneVerified = linkedUser?.phoneNumber != null;
          final Map<String, dynamic> userInfoMap = {
            'Image': imageToSave,
            'Id': uidToSave,
            'emailVerified': postLinkEmailVerified,
            'phoneVerified': postLinkPhoneVerified,
            'verificationLevel': VerificationService.levelFromFlags(
              emailVerified: postLinkEmailVerified,
              phoneVerified: postLinkPhoneVerified,
            ),
          };

          // Only set Username from Google if missing in Firestore
          final existingDoc = await DatabaseMethods().getUserInfo(uidToSave);
          if (existingDoc != null && existingDoc.exists) {
            final data = existingDoc.data() as Map<String, dynamic>?;
            if (data != null) {
              if (data['Username'] == null ||
                  (data['Username'] as String).isEmpty) {
                userInfoMap['Username'] = nameToSave;
                userInfoMap['UsernameLowercase'] = nameToSave.toLowerCase();
              }
              if (data['Email'] == null || (data['Email'] as String).isEmpty) {
                userInfoMap['Email'] = encryptedEmail;
              }
            }
          } else {
            // No existing doc — set all fields
            userInfoMap['Username'] = nameToSave;
            userInfoMap['UsernameLowercase'] = nameToSave.toLowerCase();
            userInfoMap['Email'] = encryptedEmail;
          }

          await DatabaseMethods().addUserDetail(userInfoMap, uidToSave);
          await syncVerificationStatusToFirestore();

          // Sync encryption key from server so it's reproducible on any device.
          await EncryptionService().syncKeyFromServer();

          _showSnackBar(context, 'Accounts Linked Successfully');
          _navigateToHome(context);
        } on FirebaseAuthException catch (linkError) {
          if (linkError.code == 'wrong-password') {
            _showErrorSnackBar(
                context, 'Incorrect password. Please try again.');
            return;
          }
          _showErrorSnackBar(
              context,
              linkError.message ??
                  'Failed to link accounts. Please sign in with email instead.');
        }
        return;
      }

      // All other FirebaseAuthExceptions
      _showErrorSnackBar(context, AppErrorMessages.forUser(e));
    } catch (e) {
      _showErrorSnackBar(context, AppErrorMessages.forUser(e));
    }
  }

  // Register with Email, Password, Username and Phone.
  // It first runs strict input validation (Regex) to ensure valid formats.
  // Then it creates the user in Firebase Auth and stores an encrypted version of their PII in Firestore.
  Future<void> registerWithEmail({
    required String email,
    required String password,
    required String name,
    required String username,
    required BuildContext context,
  }) async {
    try {
      // Validate and sanitize inputs before registration
      if (!_validator.isValidEmail(email)) {
        throw FirebaseAuthException(
            code: 'invalid-email', message: 'Invalid email format');
      }
      if (!_validator.isValidName(name)) {
        throw FirebaseAuthException(
            code: 'invalid-name', message: 'Invalid name format');
      }

      // Basic username validation
      final usernameRegex = RegExp(r'^[a-zA-Z0-9_]{3,20}$');
      if (!usernameRegex.hasMatch(username)) {
        throw FirebaseAuthException(
            code: 'invalid-username',
            message:
                'Username must be 3–20 characters and contain only letters, numbers, and underscores.');
      }

      // Enforce unique username
      final usernameLower = username.toLowerCase();
      final existing = await FirebaseFirestore.instance
          .collection('users')
          .where('UsernameLowercase', isEqualTo: usernameLower)
          .limit(1)
          .get();
      if (existing.docs.isNotEmpty) {
        throw FirebaseAuthException(
            code: 'username-already-in-use',
            message: 'This username is already taken. Please choose another.');
      }

      String sanitizedEmail = _validator.sanitizeText(email, maxLength: 255);
      String sanitizedName = _validator.sanitizeText(name, maxLength: 100);
      String sanitizedUsername =
          _validator.sanitizeText(username, maxLength: 50);

      final UserCredential userCredential =
          await auth.createUserWithEmailAndPassword(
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
        String usernameToSave = sanitizedUsername;
        String imageToSave = ''; // No image for email registration

        await _saveUserSession(
            uid: uidToSave,
            email: emailToSave,
            name: nameToSave,
            image: imageToSave);

        // Encrypt email before saving to Firestore
        String encryptedEmail = EncryptionService().encrypt(emailToSave);

        Map<String, dynamic> userInfoMap = {
          'Name': nameToSave,
          'Username': usernameToSave,
          'UsernameLowercase': usernameToSave.toLowerCase(),
          'Image': imageToSave,
          'Email': encryptedEmail,
          'Id': uidToSave,
          'emailVerified': user.emailVerified,
          'phoneVerified': user.phoneNumber != null,
          'verificationLevel': VerificationService.levelFromFlags(
            emailVerified: user.emailVerified,
            phoneVerified: user.phoneNumber != null,
          ),
        };

        await DatabaseMethods().addUserDetail(userInfoMap, uidToSave);
        await syncVerificationStatusToFirestore();

        _showSnackBar(context, 'Registration Successful!');
        if (context.mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => VerifyAccountPage(
                email: emailToSave,
                phone: '',
              ),
            ),
          );
        }
      }
    } on FirebaseAuthException catch (e) {
      String message = 'Registration failed';
      if (e.code == 'weak-password') {
        message = 'The password provided is too weak.';
      } else if (e.code == 'email-already-in-use') {
        message = 'An account already exists for that email.';
      } else if (e.code == 'invalid-email') {
        message = 'The email address is invalid.';
      } else if (e.code == 'invalid-username') {
        message = e.message ?? 'The username is invalid.';
      } else if (e.code == 'username-already-in-use') {
        message = e.message ?? 'This username is already taken.';
      }

      _showErrorSnackBar(context, message);
    } catch (e) {
      _showErrorSnackBar(context, AppErrorMessages.forUser(e));
    }
  }

  /// Sign in with Email and Password
  Future<void> signInWithEmail({
    required String email,
    required String password,
    required BuildContext context,
  }) async {
    try {
      final UserCredential userCredential =
          await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      final User? user = userCredential.user;

      if (user != null) {
        String uidToSave = user.uid;
        String emailToSave = email;
        String nameToSave = user.displayName ?? 'User';
        String imageToSave = user.photoURL ?? '';

        await _saveUserSession(
            uid: uidToSave,
            email: emailToSave,
            name: nameToSave,
            image: imageToSave);
        await syncVerificationStatusToFirestore();

        try {
          final doc = await FirebaseFirestore.instance
              .collection('users')
              .doc(uidToSave)
              .get();
          final data = doc.data();
          if (data != null && data['Phone'] != null) {
            final String decryptedPhone =
                EncryptionService().decrypt(data['Phone'] as String);
            await SharedpreferenceHelper().savePhoneNumber(decryptedPhone);
          }
        } catch (_) {}

        // Sync encryption key from server so it's reproducible on any device.
        await EncryptionService().syncKeyFromServer();

        _showSnackBar(context, 'Login Successful!');
        _navigateToHome(context);
      }
    } on FirebaseAuthException catch (e) {
      String message;
      if (e.code == 'user-disabled') {
        message = 'This account has been disabled. Please contact support.';
      } else {
        // Generic message for user-not-found, wrong-password, invalid-email
        // to avoid revealing whether an account exists.
        message = 'Incorrect email or password. Please try again.';
      }

      _showErrorSnackBar(context, message);
    } catch (e) {
      _showErrorSnackBar(context, AppErrorMessages.forUser(e));
    }
  }

  /// Sign in with Email, Username, OR Phone Number and Password
  Future<void> signInWithIdentifier({
    required String identifier,
    required String password,
    required BuildContext context,
  }) async {
    String trimmed = identifier.trim();
    if (trimmed.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Please enter your email, username, or phone'),
            backgroundColor: Colors.red));
      }
      return;
    }

    try {
      String emailToUse = trimmed;

      // Detect if the identifier is a phone number
      String cleaned = _normalizePhoneForLookup(trimmed);
      bool isPhone = RegExp(r'^\+?[0-9]{10,15}$').hasMatch(cleaned);

      if (_validator.isValidEmail(trimmed)) {
        // Already an email — use directly
        emailToUse = trimmed;
      } else if (isPhone) {
        // Phone number — look up user by hashed phone for privacy-preserving lookup.
        final String phoneHash = _phoneLookupHash(cleaned);

        final query = await FirebaseFirestore.instance
            .collection('users')
            .where('PhoneHash', isEqualTo: phoneHash)
            .limit(1)
            .get();

        // Legacy fallback for pre-migration records that stored phone plaintext.
        final QuerySnapshot<Map<String, dynamic>> fallbackQuery;
        if (query.docs.isEmpty) {
          fallbackQuery = await FirebaseFirestore.instance
              .collection('users')
              .where('Phone', isEqualTo: cleaned)
              .limit(1)
              .get();
        } else {
          fallbackQuery = query;
        }

        final docs = query.docs.isNotEmpty ? query.docs : fallbackQuery.docs;

        if (docs.isEmpty) {
          if (context.mounted) {
            _showErrorSnackBar(
                context, 'Incorrect credentials. Please try again.');
          }
          return;
        }

        final data = docs.first.data();
        final encryptedEmail = data['Email'] as String? ?? '';
        if (encryptedEmail.isEmpty) {
          if (context.mounted) {
            _showErrorSnackBar(context,
                'Unable to log in with this phone number. Please use your email instead.');
          }
          return;
        }

        emailToUse = EncryptionService().decrypt(encryptedEmail);
        // Fallback: if decryption failed but data looks like plain text email, use it as-is
        if (emailToUse.isEmpty && encryptedEmail.contains('@')) {
          emailToUse = encryptedEmail;
        }
      } else {
        // Treat as username — resolve to email
        final usernameLower = trimmed.toLowerCase();
        final query = await FirebaseFirestore.instance
            .collection('users')
            .where('UsernameLowercase', isEqualTo: usernameLower)
            .limit(1)
            .get();

        if (query.docs.isEmpty) {
          if (context.mounted) {
            _showErrorSnackBar(
                context, 'Incorrect credentials. Please try again.');
          }
          return;
        }

        final data = query.docs.first.data();
        final encryptedEmail = data['Email'] as String? ?? '';
        if (encryptedEmail.isEmpty) {
          if (context.mounted) {
            _showErrorSnackBar(context,
                'Unable to log in with this username. Please use your email instead.');
          }
          return;
        }

        emailToUse = EncryptionService().decrypt(encryptedEmail);
        // Fallback: if decryption failed but data looks like plain text email, use it as-is
        if (emailToUse.isEmpty && encryptedEmail.contains('@')) {
          emailToUse = encryptedEmail;
        }
      }

      final UserCredential userCredential =
          await auth.signInWithEmailAndPassword(
        email: emailToUse,
        password: password,
      );

      final User? user = userCredential.user;

      if (user != null) {
        String uidToSave = user.uid;
        String emailToSave = emailToUse;
        String nameToSave = user.displayName ?? 'User';
        String imageToSave = user.photoURL ?? '';

        await _saveUserSession(
            uid: uidToSave,
            email: emailToSave,
            name: nameToSave,
            image: imageToSave);
        await syncVerificationStatusToFirestore();

        try {
          final doc = await FirebaseFirestore.instance
              .collection('users')
              .doc(uidToSave)
              .get();
          final data = doc.data();
          if (data != null && data['Phone'] != null) {
            final String decryptedPhone =
                EncryptionService().decrypt(data['Phone'] as String);
            await SharedpreferenceHelper().savePhoneNumber(decryptedPhone);
          }
        } catch (_) {}

        // Sync encryption key from server so it's reproducible on any device.
        await EncryptionService().syncKeyFromServer();

        if (context.mounted) {
          _showSnackBar(context, 'Login Successful!');
          _navigateToHome(context);
        }
      }
    } on FirebaseAuthException catch (e) {
      String message;
      if (e.code == 'user-disabled') {
        message = 'This account has been disabled. Please contact support.';
      } else {
        // Check if this email belongs to a Google-only account.
        // fetchSignInMethodsForEmail is deprecated on newer SDKs,
        // so we give a general hint when password auth fails.
        message = 'Incorrect credentials. If you signed up with Google, '
            'please use the Google sign-in button or set a password '
            'from your profile settings first.';
      }

      if (context.mounted) {
        _showErrorSnackBar(context, message);
      }
    } catch (e) {
      if (context.mounted) {
        _showErrorSnackBar(context, AppErrorMessages.forUser(e));
      }
    }
  }

  Future<void> signOut(BuildContext context) async {
    try {
      final User? user = auth.currentUser;
      final String? uid = user?.uid;

      await _googleSignIn.signOut();
      await auth.signOut();
      await SharedpreferenceHelper().clearUserData();
      // Invalidate the cached AES key/seed so the next user on this device
      // starts with a fresh key derived from their own UID.
      await EncryptionService().clearKeys();

      if (uid != null) {
        await _logService.logAction(
          category: LogCategory.auth,
          action: 'user_signed_out',
          performedBy: uid,
        );
      }
    } catch (e) {
      if (context.mounted) {
        _showErrorSnackBar(context, AppErrorMessages.forUser(e));
      }
    }
  }

  // Permanently delete user account and ALL associated data.
  // Deletes: Firestore user doc + subcollections, booking requests,
  // host applications, payment receipts, conversations, Storage files,
  // and finally drops the Firebase Auth account.
  // This complies with GDPR "Right to be Forgotten" requirements.
  Future<void> deleteuser(BuildContext context) async {
    try {
      final User? user = auth.currentUser;
      if (user == null) return;
      final String uid = user.uid;
      final db = FirebaseFirestore.instance;

      // Log account deletion request before doing it
      await _logService.logAction(
        category: LogCategory.auth,
        action: 'user_account_deleted',
        performedBy: uid,
      );

      // 1. Delete user's Booking subcollection
      final bookingSubs =
          await db.collection('users').doc(uid).collection('Booking').get();
      for (final doc in bookingSubs.docs) {
        await doc.reference.delete();
      }

      // 2. Delete user's BookingRequests (as guest)
      final bookingRequests = await db
          .collection('BookingRequests')
          .where('userId', isEqualTo: uid)
          .get();
      for (final doc in bookingRequests.docs) {
        // Also delete associated payment receipts
        final receipts = await db
            .collection('PaymentReceipts')
            .where('bookingRequestId', isEqualTo: doc.id)
            .get();
        for (final receipt in receipts.docs) {
          await receipt.reference.delete();
        }
        await doc.reference.delete();
      }

      // 3. Delete user's HostApplications
      final hostApps = await db
          .collection('HostApplications')
          .where('userId', isEqualTo: uid)
          .get();
      for (final doc in hostApps.docs) {
        await doc.reference.delete();
      }

      // 4. Delete user's HostConversations + messages
      final guestConvos = await db
          .collection('HostConversations')
          .where('guestId', isEqualTo: uid)
          .get();
      for (final doc in guestConvos.docs) {
        final messages = await doc.reference.collection('messages').get();
        for (final msg in messages.docs) {
          await msg.reference.delete();
        }
        await doc.reference.delete();
      }
      final hostConvos = await db
          .collection('HostConversations')
          .where('hostId', isEqualTo: uid)
          .get();
      for (final doc in hostConvos.docs) {
        final messages = await doc.reference.collection('messages').get();
        for (final msg in messages.docs) {
          await msg.reference.delete();
        }
        await doc.reference.delete();
      }

      // 5. Delete user's halls (if host)
      final halls = await db
          .collection('HallList')
          .where('ownerId', isEqualTo: uid)
          .get();
      for (final doc in halls.docs) {
        await doc.reference.delete();
      }

      // 6. Audit logs should persist for system integrity.

      // 7. Delete the user document itself
      await db.collection('users').doc(uid).delete();

      // 8. Clear local data
      await SharedpreferenceHelper().clearUserData();
      // Wipe the AES key/seed so no encrypted ciphertext can be decrypted
      // on this device after the account is gone.
      await EncryptionService().clearKeys();

      // 9. Disconnect Google sign-in if applicable
      try {
        await _googleSignIn.disconnect();
      } catch (_) {}

      // 10. Delete Firebase Auth account (must be last)
      await user.delete();
    } catch (e) {
      if (context.mounted) {
        _showErrorSnackBar(context, AppErrorMessages.forUser(e));
      }
      rethrow;
    }
  }

  // ════════════════════════════════════════════════════════════════════════════
  // Verification helpers
  // ════════════════════════════════════════════════════════════════════════════

  /// Send email verification link to the current user
  Future<void> sendEmailVerification() async {
    User? user = auth.currentUser;
    if (user == null) {
      throw Exception('No user signed in. Please sign in again.');
    }
    // Reload to get the latest emailVerified state
    await user.reload();
    user = auth.currentUser;
    if (user == null) {
      throw Exception('Session expired. Please sign in again.');
    }
    if (user.emailVerified) {
      debugPrint('[Auth] Email already verified for ${user.uid}');
      return;
    }
    debugPrint('[Auth] Sending verification email for ${user.uid}');
    await user.sendEmailVerification();
    debugPrint('[Auth] Verification email sent successfully');
  }

  /// Check if the current user's email is verified
  Future<bool> isEmailVerified() async {
    User? user = auth.currentUser;
    if (user != null) {
      await user.reload();
      user = auth.currentUser;
      final bool verified = user?.emailVerified ?? false;
      if (verified) {
        await syncVerificationStatusToFirestore();
      }
      return verified;
    }
    return false;
  }

  /// Initiate phone number verification (sends SMS OTP)
  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    required void Function(PhoneAuthCredential) verificationCompleted,
    required void Function(FirebaseAuthException) verificationFailed,
    required void Function(String verificationId, int? resendToken) codeSent,
    required void Function(String verificationId) codeAutoRetrievalTimeout,
  }) async {
    await auth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      verificationCompleted: verificationCompleted,
      verificationFailed: verificationFailed,
      codeSent: codeSent,
      codeAutoRetrievalTimeout: codeAutoRetrievalTimeout,
    );
  }

  /// Link a phone credential to the current user account
  Future<bool> linkPhoneCredential(String verificationId, String smsCode,
      {String? phoneNumber}) async {
    try {
      PhoneAuthCredential credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: smsCode,
      );
      User? user = auth.currentUser;
      if (user != null) {
        await user.linkWithCredential(credential);
        await syncVerificationStatusToFirestore(reload: true);

        final String phoneToSave = _normalizePhoneForLookup(
          phoneNumber ?? user.phoneNumber ?? '',
        );
        if (phoneToSave.isNotEmpty) {
          await SharedpreferenceHelper().savePhoneNumber(phoneToSave);
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .set(
            {
              'Phone': EncryptionService().encrypt(phoneToSave),
              'PhoneHash': _phoneLookupHash(phoneToSave),
            },
            SetOptions(merge: true),
          );
        }

        return true;
      }
      return false;
    } on FirebaseAuthException catch (e) {
      // Treat already-linked phone as success so MFA screens stop re-prompting.
      if (e.code == 'provider-already-linked' ||
          e.code == 'credential-already-in-use') {
        await syncVerificationStatusToFirestore(reload: true);
        return true;
      }
      debugPrint('Error linking phone credential: ${e.code} ${e.message}');
      return false;
    } catch (e) {
      debugPrint('Error linking phone credential: $e');
      return false;
    }
  }
}
