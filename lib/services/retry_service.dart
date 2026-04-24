// ===========================================================================
// Retry service — Exponential Backoff
// - Wraps async operations with automatic retry on transient failures
// - Delays: 500ms → 1s → 2s → 4s …
// - Designed for Firestore transaction contention (ABORTED / UNAVAILABLE)
// ===========================================================================

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Retries [fn] up to [maxAttempts] times with exponential backoff.
///
/// Only retries on Firestore contention errors (ABORTED, UNAVAILABLE).
/// All other errors are rethrown immediately.
///
/// Example:
/// ```dart
/// await withExponentialBackoff(() => _firestore.runTransaction(...));
/// ```
Future<T> withExponentialBackoff<T>(
  Future<T> Function() fn, {
  int maxAttempts = 3,
  Duration initialDelay = const Duration(milliseconds: 500),
}) async {
  int attempt = 0;
  Duration delay = initialDelay;

  while (true) {
    try {
      return await fn();
    } on FirebaseException catch (e) {
      attempt++;

      // Only retry on transient contention/availability errors
      final bool isRetryable = e.code == 'aborted' ||
          e.code == 'unavailable' ||
          e.code == 'deadline-exceeded';

      if (!isRetryable || attempt >= maxAttempts) {
        debugPrint(
            '[RetryService] Non-retryable error or max attempts reached '
            '(attempt $attempt/$maxAttempts): ${e.code} — ${e.message}');
        rethrow;
      }

      debugPrint(
          '[RetryService] Transient error "${e.code}" on attempt $attempt/$maxAttempts. '
          'Retrying in ${delay.inMilliseconds}ms…');

      await Future<void>.delayed(delay);
      // Double the delay for next attempt (exponential backoff)
      delay = delay * 2;
    } catch (e) {
      // Non-Firebase errors are never retried
      rethrow;
    }
  }
}
