import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';

class AppErrorMessages {
  static const String bookingApproved = 'Booking approved successfully.';
  static const String bookingRejected = 'Booking rejected.';

  static String forUser(
    Object error, {
    String defaultMessage = 'Something went wrong. Please try again.',
  }) {
    if (error is FirebaseAuthException) {
      return _authMessage(error) ?? defaultMessage;
    }

    if (error is FirebaseException) {
      return _firestoreMessage(error) ?? defaultMessage;
    }

    if (error is FirebaseFunctionsException) {
      return _functionsMessage(error) ?? defaultMessage;
    }

    if (error is Exception) {
      return defaultMessage;
    }

    return defaultMessage;
  }

  static String? _authMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'weak-password':
        return 'Please choose a stronger password.';
      case 'email-already-in-use':
        return 'An account already exists for that email.';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password. Please try again.';
      case 'user-disabled':
        return 'This account has been disabled. Please contact support.';
      case 'network-request-failed':
        return 'Network error. Please check your internet connection and try again.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'requires-recent-login':
        return 'For security, please sign in again and try once more.';
      case 'account-exists-with-different-credential':
        return 'An account already exists with a different sign-in method.';
      case 'provider-already-linked':
        return 'This sign-in method is already linked to your account.';
      case 'operation-not-allowed':
        return 'This sign-in method is not enabled.';
      case 'quota-exceeded':
        return 'You have reached the usage limit. Please try later.';
      default:
        return e.message?.trim().isNotEmpty == true ? null : null;
    }
  }

  static String? _firestoreMessage(FirebaseException e) {
    switch (e.code) {
      case 'permission-denied':
        return 'You do not have permission to do that right now.';
      case 'unavailable':
        return 'The service is temporarily unavailable. Please try again.';
      case 'aborted':
        return 'That action was interrupted. Please try again.';
      case 'deadline-exceeded':
        return 'The request took too long. Please try again.';
      case 'not-found':
        return 'The requested item could not be found.';
      case 'already-exists':
        return 'That item already exists.';
      case 'resource-exhausted':
        return 'Too many requests right now. Please try again later.';
      case 'unauthenticated':
        return 'Please sign in again and try once more.';
      default:
        return null;
    }
  }

  static String? _functionsMessage(FirebaseFunctionsException e) {
    switch (e.code) {
      case 'permission-denied':
        return 'You do not have permission to do that right now.';
      case 'invalid-argument':
        return 'Some information is invalid. Please check and try again.';
      case 'unauthenticated':
        // Cloud Functions return this for both missing Firebase Auth tokens
        // and missing/invalid App Check tokens, so we keep the message broad.
        return 'We could not verify your session or this app installation. '
            'Please sign in again, then restart the app and try once more.';
      case 'not-found':
        return 'The requested item could not be found.';
      case 'unavailable':
        return 'The service is temporarily unavailable. Please try again.';
      case 'deadline-exceeded':
        return 'The request took too long. Please try again.';
      default:
        return null;
    }
  }
}
