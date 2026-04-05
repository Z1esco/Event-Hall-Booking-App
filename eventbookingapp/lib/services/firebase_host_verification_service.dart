import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Thrown when Firebase recorded verification as failed — do not grant host.
class HostVerificationNotPassedException implements Exception {
  HostVerificationNotPassedException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Persists aggregated ML + policy outcome via Cloud Function.
/// No client fallback — verification must go through the trusted callable.
class FirebaseHostVerificationService {
  Future<void> finalizeVerification({
    required int selfieFaceCount,
    required int idFaceCount,
    required bool ocrBusinessNameMatched,
    required bool ocrRegistrationMatched,
    required bool requireRegistrationMatch,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw Exception('Not signed in');
    }

    final payload = <String, dynamic>{
      'selfieFaceCount': selfieFaceCount,
      'idFaceCount': idFaceCount,
      'ocrBusinessNameMatched': ocrBusinessNameMatched,
      'ocrRegistrationMatched': ocrRegistrationMatched,
      'requireRegistrationMatch': requireRegistrationMatch,
    };

    try {
      final callable = FirebaseFunctions.instance
          .httpsCallable('finalizeHostVerification');
      final result = await callable.call(payload);
      _ensurePassedFromCallableData(result.data);
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'unauthenticated' || e.code == 'failed-precondition') {
        rethrow;
      }
      // No fallback — callable is the only trusted path.
      throw HostVerificationNotPassedException(
        'Verification service unavailable (${e.code}). Please try again later.',
      );
    } catch (e) {
      if (e is HostVerificationNotPassedException) rethrow;
      throw HostVerificationNotPassedException(
        'Verification failed. Please check your connection and try again.',
      );
    }
  }

  /// Cloud Function returns `{ ok: true, passed: true|false }`.
  void _ensurePassedFromCallableData(dynamic data) {
    if (data is! Map) {
      throw HostVerificationNotPassedException(
        'Invalid verification response. Try again or update the app.',
      );
    }
    final map = Map<Object?, Object?>.from(data);
    if (map['passed'] != true) {
      throw HostVerificationNotPassedException(
        'Server did not confirm verification. Check your ID photo and business details match.',
      );
    }
  }
}

