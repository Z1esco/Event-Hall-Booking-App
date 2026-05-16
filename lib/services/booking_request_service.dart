import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:eventbookingapp/models/booking_request.dart';
import 'package:eventbookingapp/services/input_validation_service.dart';
import 'package:eventbookingapp/services/retry_service.dart';
import 'package:eventbookingapp/services/system_log_service.dart';

/// Service for managing booking requests
/// - Creates, reads, and updates BookingRequest documents
class BookingRequestService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final InputValidationService _validator = InputValidationService();
  final SystemLogService _logService = SystemLogService();
  static const String _hostConversationCollection = 'HostConversations';

  Future<int> _getUserVerificationLevel(String userId) async {
    try {
      final userDoc = await _firestore.collection('users').doc(userId).get();
      final raw = userDoc.data()?['verificationLevel'];
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      return 0;
    } catch (_) {
      return 0;
    }
  }

  /// yyyy-MM-dd strings from [start] through [end] inclusive (same day if [end] is null).
  /// Uses DateFormat for lenient parsing — handles both "2026-7-15" and "2026-07-15".
  static List<String> inclusiveDateStrings(String start, String? end) {
    final DateFormat parser = DateFormat('yyyy-M-d');
    final DateTime s = parser.parse(start);
    final String endStr = (end == null || end.isEmpty) ? start : end;
    final DateTime e = parser.parse(endStr);
    final out = <String>[];
    for (var d = DateTime(s.year, s.month, s.day);
        !d.isAfter(DateTime(e.year, e.month, e.day));
        d = d.add(const Duration(days: 1))) {
      out.add(DateFormat('yyyy-MM-dd').format(d));
    }
    return out;
  }

  /// Expands a list of normalized date strings to include non-padded variants
  /// for backward compatibility with records stored before date normalization
  /// was enforced (e.g., "2026-07-15" also yields "2026-7-15").
  /// Firestore FieldValue.arrayRemove silently ignores non-matching values,
  /// so sending both formats is safe and will clean up any format.
  static List<String> _withLegacyFormats(List<String> dates) {
    final result = <String>[...dates];
    for (final d in dates) {
      final parts = d.split('-');
      if (parts.length == 3) {
        final m = int.tryParse(parts[1]);
        final day = int.tryParse(parts[2]);
        if (m != null && day != null) {
          final alt = '${parts[0]}-$m-$day';
          if (alt != d) result.add(alt);
        }
      }
    }
    return result;
  }

  /// Create a new booking request
  Future<String> createRequest(BookingRequest request) async {
    try {
      // Validate and sanitize inputs
      if (!_validator.isValidEmail(request.userEmail)) {
        throw Exception('Invalid email format');
      }
      if (!_validator.isValidPhone(request.userPhone)) {
        throw Exception('Invalid phone number format');
      }

      // Sanitize text fields
      String sanitizedHallName =
          _validator.sanitizeText(request.hallName, maxLength: 200);
      String sanitizedUserName =
          _validator.sanitizeText(request.userName, maxLength: 100);
      String sanitizedHostName =
          _validator.sanitizeText(request.hostName, maxLength: 100);
      String sanitizedEmail =
          _validator.sanitizeText(request.userEmail, maxLength: 255);
      String sanitizedPhone =
          _validator.sanitizeText(request.userPhone, maxLength: 20);
      String sanitizedEventType =
          _validator.sanitizeText(request.eventType, maxLength: 100);
      String sanitizedSpecialRequests = _validator
          .sanitizeText(request.specialRequests ?? '', maxLength: 1000);

      final levels = await Future.wait<int>([
        _getUserVerificationLevel(request.userId),
        _getUserVerificationLevel(request.hostId),
      ]);

      // Note: this builder produces a *sanitized* request (HTML/NoSQL operators
      // stripped, lengths capped). userEmail/userPhone are stored in plaintext
      // in BookingRequests; confidentiality is enforced by Firestore rules.
      BookingRequest sanitizedRequest = BookingRequest(
        hallId: request.hallId,
        hallName: sanitizedHallName,
        hallImage: request.hallImage,
        hostId: request.hostId,
        hostName: sanitizedHostName,
        hostVerificationLevel: levels[1],
        userId: request.userId,
        userName: sanitizedUserName,
        userVerificationLevel: levels[0],
        userEmail: sanitizedEmail,
        userPhone: sanitizedPhone,
        requestedDate: request.requestedDate,
        requestedEndDate: request.requestedEndDate,
        numberOfGuests: request.numberOfGuests,
        eventType: sanitizedEventType,
        specialRequests: sanitizedSpecialRequests,
        totalAmount: request.totalAmount,
        requestedAt: request.requestedAt,
      );

      final List<String> datesToBlock =
          inclusiveDateStrings(request.requestedDate, request.requestedEndDate);

      final bookingData = sanitizedRequest.toMap()
        ..remove('requestedAt')
        ..remove('hostRespondedAt')
        ..remove('completedAt')
        ..remove('createdAt');

      final callable =
          FirebaseFunctions.instance.httpsCallable('claimBookingSlot');
      final result = await callable.call(<String, dynamic>{
        'hallId': request.hallId,
        'requestedDates': datesToBlock,
        'bookingData': bookingData,
      });
      final data = result.data as Map<Object?, Object?>;
      final requestId = data['bookingId']?.toString();
      if (requestId == null || requestId.isEmpty) {
        throw Exception('Booking request was not created.');
      }

      debugPrint('[BookingRequestService] Created request $requestId');

      //Log action
      await _logService.logAction(
        category: LogCategory.booking,
        action: 'booking_requested',
        performedBy: request.userId,
        details: {
          'requestId': requestId,
          'hallId': request.hallId,
          'date': request.requestedDate,
        },
      );

      return requestId;
    } catch (e) {
      debugPrint('[BookingRequestService] Error creating request: $e');
      rethrow;
    }
  }

  /// Get user's booking requests
  Stream<List<BookingRequest>> getUserRequests(String userId) {
    return _firestore
        .collection('BookingRequests')
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map((snapshot) {
      final requests = snapshot.docs.map((doc) {
        BookingRequest request = BookingRequest.fromMap(doc.data(), doc.id);

        // Decrypt for user view
        return request.copyWith();
      }).toList();

      requests.sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
      return requests;
    });
  }

  /// Get host's booking requests
  Stream<List<BookingRequest>> getHostRequests(String hostId) {
    return _firestore
        .collection('BookingRequests')
        .where('hostId', isEqualTo: hostId)
        .snapshots()
        .map((snapshot) {
      final requests = snapshot.docs.map((doc) {
        BookingRequest request = BookingRequest.fromMap(doc.data(), doc.id);

        // Keep the stored values intact here.
        // The host UI decrypts display fields explicitly and can fall back
        // to plaintext only when the value is clearly not encrypted.
        return request.copyWith();
      }).toList();

      requests.sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
      return requests;
    });
  }

  /// Approve booking request
  Future<void> approveRequest(String requestId, String hostId,
      {String? message}) async {
    try {
      final requestDoc =
          await _firestore.collection('BookingRequests').doc(requestId).get();
      if (!requestDoc.exists) {
        throw Exception('Request not found');
      }
      final data = requestDoc.data() as Map<String, dynamic>;
      final responseMessage = (message != null && message.trim().isNotEmpty)
          ? message.trim()
          : 'Your booking has been accepted.';

      await _firestore.collection('BookingRequests').doc(requestId).update({
        'status': 'approved',
        'hostRespondedAt': FieldValue.serverTimestamp(),
        'hostResponseMessage': responseMessage,
      });

      await _sendBookingDecisionMessage(
        requestId: requestId,
        hostId: hostId,
        requestData: data,
        approved: true,
        message: responseMessage,
      );

      debugPrint('[BookingRequestService] Approved request $requestId');

      // Log action
      await _logService.logAction(
        category: LogCategory.booking,
        action: 'booking_approved',
        performedBy: hostId,
        details: {'requestId': requestId},
      );
    } catch (e) {
      debugPrint('[BookingRequestService] Error approving request: $e');
      rethrow;
    }
  }

  /// Reject booking request
  /// Uses a WriteBatch for atomicity — both status update and date removal
  /// succeed or fail together.
  Future<void> rejectRequest(
      String requestId, String hostId, String reason) async {
    try {
      DocumentSnapshot requestDoc =
          await _firestore.collection('BookingRequests').doc(requestId).get();

      if (!requestDoc.exists) {
        throw Exception('Request not found');
      }
      final data = requestDoc.data() as Map<String, dynamic>;

      // Free the dates in HallList
      final hallId = data['hallId'];
      final requestedDate = data['requestedDate'];
      final requestedEndDate = data['requestedEndDate'] as String?;
      final List<String> datesToFree = _withLegacyFormats(
        inclusiveDateStrings(requestedDate, requestedEndDate),
      );

      // Use a WriteBatch for atomicity — both status update and date removal
      // succeed or fail together.
      final batch = _firestore.batch();
      batch.update(
        _firestore.collection('BookingRequests').doc(requestId),
        {
          'status': 'rejected',
          'hostRespondedAt': FieldValue.serverTimestamp(),
          'hostResponseMessage': reason,
        },
      );
      batch.update(
        _firestore.collection('HallList').doc(hallId),
        {
          'bookedDates': FieldValue.arrayRemove(datesToFree),
          'unavailableDates': FieldValue.arrayRemove(datesToFree),
        },
      );
      await batch.commit();

      await _sendBookingDecisionMessage(
        requestId: requestId,
        hostId: hostId,
        requestData: data,
        approved: false,
        message: 'Your booking has been rejected.',
        reason: reason.trim(),
      );

      debugPrint('[BookingRequestService] Rejected request $requestId');

      // Log action
      await _logService.logAction(
        category: LogCategory.booking,
        action: 'booking_rejected',
        performedBy: hostId,
        details: {'requestId': requestId, 'reason': reason},
      );
    } catch (e) {
      debugPrint('[BookingRequestService] Error rejecting request: $e');
      rethrow;
    }
  }

  Future<void> _sendBookingDecisionMessage({
    required String requestId,
    required String hostId,
    required Map<String, dynamic> requestData,
    required bool approved,
    required String message,
    String? reason,
  }) async {
    final String guestId = (requestData['userId'] ?? '').toString();
    final String hallId = (requestData['hallId'] ?? '').toString();
    if (guestId.isEmpty || hallId.isEmpty) return;

    final String conversationId = '${guestId}__${hostId}__$hallId';
    final convRef =
        _firestore.collection(_hostConversationCollection).doc(conversationId);
    final msgRef = convRef.collection('messages').doc();

    final String hallName = (requestData['hallName'] ?? 'Hall').toString();
    final String hallImage = (requestData['hallImage'] ?? '').toString();
    final String hostName = (requestData['hostName'] ?? 'Host').toString();
    final String guestName = (requestData['userName'] ?? 'Guest').toString();
    final String plainText = approved
        ? '$hostName accepted your booking for $hallName.'
        : '$hostName rejected your booking for $hallName.';

    final payload = <String, dynamic>{
      'senderId': hostId,
      'text': message,
      'type': 'booking_decision',
      'bookingStatus': approved ? 'approved' : 'rejected',
      'hallName': hallName,
      'hallImage': hallImage,
      'bookingRequestId': requestId,
      'createdAt': FieldValue.serverTimestamp(),
      if (!approved && reason != null && reason.isNotEmpty) 'reason': reason,
    };

    final batch = _firestore.batch();
    batch.set(
        convRef,
        {
          'guestId': guestId,
          'hostId': hostId,
          'hallId': hallId,
          'hallName': hallName,
          'hostName': hostName,
          'guestName': guestName,
          'lastMessage': plainText,
          'lastMessageAt': FieldValue.serverTimestamp(),
          'guestArchived': false,
          'hostArchived': false,
          'updatedAt': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true));
    batch.set(msgRef, payload);
    await batch.commit();
  }

  /// Cancel booking request (by user)
  /// Delegates to the cancelBookingRequest Cloud Function which runs with
  /// admin privileges, bypassing Firestore security rules that would block
  /// non-owner updates to HallList.bookedDates.
  Future<void> cancelRequest(String requestId, String userId) async {
    try {
      // Fetch request details before cancellation to send the message
      final requestDoc =
          await _firestore.collection('BookingRequests').doc(requestId).get();
      Map<String, dynamic>? requestData;
      if (requestDoc.exists) {
        requestData = requestDoc.data() as Map<String, dynamic>;
      }

      final function = FirebaseFunctions.instance.httpsCallable(
        'cancelBookingRequest',
      );
      await function.call({
        'requestId': requestId,
      });

      // Send automated cancellation message to the host
      if (requestData != null) {
        await _sendBookingCancelledMessage(
          requestId: requestId,
          userId: userId,
          requestData: requestData,
        );
      }

      debugPrint('[BookingRequestService] Cancelled request $requestId');

      // Log action client-side
      await _logService.logAction(
        category: LogCategory.booking,
        action: 'booking_cancelled',
        performedBy: userId,
        details: {'requestId': requestId},
      );
    } catch (e) {
      debugPrint('[BookingRequestService] Error cancelling request: $e');
      if (e is FirebaseFunctionsException) {
        debugPrint(
          '[BookingRequestService] 🔍 FunctionsException code="${e.code}", '
          'message="${e.message}"',
        );
      } else {
        debugPrint(
          '[BookingRequestService] 🔍 Non-FunctionsException type=${e.runtimeType}',
        );
      }
      rethrow;
    }
  }

  Future<void> _sendBookingCancelledMessage({
    required String requestId,
    required String userId,
    required Map<String, dynamic> requestData,
  }) async {
    final String hostId = (requestData['hostId'] ?? '').toString();
    final String guestId = (requestData['userId'] ?? '').toString();
    final String hallId = (requestData['hallId'] ?? '').toString();
    if (guestId.isEmpty || hallId.isEmpty || hostId.isEmpty) return;

    final String conversationId = '${guestId}__${hostId}__$hallId';
    final convRef =
        _firestore.collection(_hostConversationCollection).doc(conversationId);
    final msgRef = convRef.collection('messages').doc();

    final String hallName = (requestData['hallName'] ?? 'Hall').toString();
    final String hallImage = (requestData['hallImage'] ?? '').toString();
    final String hostName = (requestData['hostName'] ?? 'Host').toString();
    final String guestName = (requestData['userName'] ?? 'Guest').toString();

    const String messageText =
        'I have cancelled my booking request for this hall.';

    final payload = <String, dynamic>{
      'senderId': userId,
      'text': messageText,
      'type': 'booking_decision',
      'bookingStatus': 'cancelled',
      'hallName': hallName,
      'hallImage': hallImage,
      'bookingRequestId': requestId,
      'createdAt': FieldValue.serverTimestamp(),
    };

    final batch = _firestore.batch();
    batch.set(
        convRef,
        {
          'guestId': guestId,
          'hostId': hostId,
          'hallId': hallId,
          'hallName': hallName,
          'hostName': hostName,
          'guestName': guestName,
          'lastMessage': '$guestName cancelled the booking for $hallName.',
          'lastMessageAt': FieldValue.serverTimestamp(),
          'guestArchived': false,
          'hostArchived': false,
          'updatedAt': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true));
    batch.set(msgRef, payload);
    await batch.commit();
  }

  /// Update payment status
  Future<void> updatePaymentStatus(
      String requestId, String paymentStatus, String? receiptId) async {
    try {
      await _firestore.collection('BookingRequests').doc(requestId).update({
        'paymentStatus': paymentStatus,
        'paymentReceiptId': receiptId,
      });

      debugPrint(
          '[BookingRequestService] Updated payment status: $paymentStatus');
    } catch (e) {
      debugPrint('[BookingRequestService] Error updating payment status: $e');
      rethrow;
    }
  }

  /// Complete booking (after payment verified) â€” uses a transaction
  /// to prevent double-booking race conditions.
  /// Automatically retries up to 3 times with exponential backoff
  /// on transient Firestore contention errors (ABORTED / UNAVAILABLE).
  /// Race Condition & Double-Booking Prevention
  /// Uses Firestore Atomic Transactions here. If two users successfully pay for
  /// the exact same date simultaneously, the database locks the HallList document.
  /// The second transaction will fail, rollback, and prevent a double-booking anomaly.
  Future<void> completeBooking(String requestId) async {
    try {
      final requestRef =
          _firestore.collection('BookingRequests').doc(requestId);

      await withExponentialBackoff(
        () => _firestore.runTransaction((transaction) async {
          // Read request doc inside transaction
          final requestDoc = await transaction.get(requestRef);
          if (!requestDoc.exists) {
            throw Exception('Request not found');
          }

          final requestData = requestDoc.data()!;
          final String hallId = requestData['hallId'];
          final String requestedDate = requestData['requestedDate'];
          final String? requestedEndDate =
              requestData['requestedEndDate'] as String?;
          final List<String> datesToBook =
              inclusiveDateStrings(requestedDate, requestedEndDate);

          // Read hall doc inside transaction
          final hallRef = _firestore.collection('HallList').doc(hallId);
          final hallDoc = await transaction.get(hallRef);
          if (!hallDoc.exists) {
            throw Exception('Hall not found');
          }

          // Check for conflicts
          final hallData = hallDoc.data()!;
          final List<dynamic> bookedDates = hallData['bookedDates'] ?? [];
          for (final date in datesToBook) {
            if (bookedDates.contains(date)) {
              throw Exception(
                  'Date $date is already booked. Cannot complete this booking.');
            }
          }

          // All clear â€” atomically update both docs
          transaction.update(requestRef, {
            'status': 'completed',
            'paymentStatus': 'paid',
            'completedAt': FieldValue.serverTimestamp(),
          });
          transaction.update(hallRef, {
            'bookedDates': FieldValue.arrayUnion(datesToBook),
            'unavailableDates': FieldValue.arrayRemove(datesToBook),
          });
        }),
        maxAttempts: 3,
        initialDelay: const Duration(milliseconds: 500),
      );

      debugPrint('[BookingRequestService] Completed booking $requestId');

      // Log outside transaction (non-critical)
      final requestDoc = await requestRef.get();
      if (requestDoc.exists) {
        final data = requestDoc.data()!;
        await _logService.logAction(
          category: LogCategory.booking,
          action: 'booking_completed',
          performedBy: data['hostId'] ?? '',
          details: {
            'requestId': requestId,
            'hallId': data['hallId'] ?? '',
          },
        );
      }
    } catch (e) {
      debugPrint('[BookingRequestService] Error completing booking: $e');
      rethrow;
    }
  }

  /// Get single booking request
  Future<BookingRequest?> getRequest(String requestId) async {
    try {
      DocumentSnapshot doc =
          await _firestore.collection('BookingRequests').doc(requestId).get();

      if (!doc.exists) return null;

      BookingRequest request =
          BookingRequest.fromMap(doc.data() as Map<String, dynamic>, doc.id);

      // Keep the stored values intact here as well.
      return request.copyWith();
    } catch (e) {
      debugPrint('[BookingRequestService] Error getting request: $e');
      return null;
    }
  }

  /// Temporary one‑time backfill: replace old encrypted email/phone fields
  /// in Firestore with known plaintext values.
  ///
  /// Instead of trying to decrypt (which requires the original per‑device
  /// AES‑256 key that may have been lost on reinstall), this method:
  /// 1. Reads matching docs via two rule‑compliant queries (userId + hostId)
  /// 2. Identifies docs with encrypted fields (iv:ciphertext format)
  /// 3. Calls the `backfillBookingContactInfo` Cloud Function (admin SDK)
  ///    to perform the writes, bypassing restrictive client‑side rules.
  Future<Map<String, dynamic>> backfillOldRecords(
    String userId, {
    String? knownEmail,
    String? knownPhone,
  }) async {
    int scanned = 0;
    int updatedEmail = 0;
    int updatedPhone = 0;
    int skippedPlaintext = 0;
    int errors = 0;

    try {
      // ── Run two rule‑compliant queries and merge by doc id ──────────────
      final mergedDocs =
          <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};

      // Query 1: records where the user is the guest (userId)
      final snap1 = await _firestore
          .collection('BookingRequests')
          .where('userId', isEqualTo: userId)
          .get();
      for (final doc in snap1.docs) {
        mergedDocs[doc.id] = doc;
      }

      // Query 2: records where the user is the host (hostId)
      final snap2 = await _firestore
          .collection('BookingRequests')
          .where('hostId', isEqualTo: userId)
          .get();
      for (final doc in snap2.docs) {
        mergedDocs[doc.id] = doc;
      }

      debugPrint(
          '[BookingRequestService] Backfill: fetched ${mergedDocs.length} unique docs '
          '(q1=${snap1.docs.length} + q2=${snap2.docs.length})');

      if (knownEmail == null && knownPhone == null) {
        debugPrint(
            '[BookingRequestService] Backfill: no knownEmail/knownPhone provided');
      }

      // ── Collect IDs of docs that need updating ──────────────────────────
      final emailBookingIds = <String>[];
      final phoneBookingIds = <String>[];
      scanned = mergedDocs.length;

      for (final doc in mergedDocs.values) {
        final data = doc.data();
        final String? email = data['userEmail'] as String?;
        final String? phone = data['userPhone'] as String?;

        // Detect encrypted email (format: iv:ciphertext) — no need to check
        // knownEmail/knownPhone because the Cloud Function now looks up
        // values from Firebase Auth directly via admin.auth().getUser(uid).
        if (email != null && email.contains(':') && email.length > 20) {
          emailBookingIds.add(doc.id);
        } else if (email != null && email.isNotEmpty && !email.contains(':')) {
          skippedPlaintext++;
        }

        // Detect encrypted phone (format: iv:ciphertext)
        if (phone != null && phone.contains(':') && phone.length > 20) {
          phoneBookingIds.add(doc.id);
        } else if (phone != null && phone.isNotEmpty && !phone.contains(':')) {
          skippedPlaintext++;
        }
      }

      // ── Call the Cloud Function to perform writes (admin privileges) ────
      final allBookingIds = [
        ...{...emailBookingIds, ...phoneBookingIds},
      ];

      if (allBookingIds.isNotEmpty) {
        final function = FirebaseFunctions.instance.httpsCallable(
          'backfillBookingContactInfo',
        );

        final result = await function.call({
          'bookingIds': allBookingIds,
        });

        final data = result.data as Map<String, dynamic>;
        updatedEmail = (data['updatedEmail'] as num?)?.toInt() ?? 0;
        updatedPhone = (data['updatedPhone'] as num?)?.toInt() ?? 0;
        errors = (data['errors'] as num?)?.toInt() ?? 0;

        debugPrint('[BookingRequestService] Backfill: function returned '
            'email=$updatedEmail phone=$updatedPhone errors=$errors');
      } else {
        debugPrint(
            '[BookingRequestService] Backfill: no encrypted fields to update');
      }

      debugPrint('[BookingRequestService] Backfill done: scanned=$scanned '
          'email=$updatedEmail phone=$updatedPhone '
          'plaintext=$skippedPlaintext errors=$errors');
    } catch (e) {
      debugPrint('[BookingRequestService] Backfill error: $e');
      errors++;
    }

    return {
      'scanned': scanned,
      'updatedEmail': updatedEmail,
      'updatedPhone': updatedPhone,
      'skippedPlaintext': skippedPlaintext,
      'errors': errors,
    };
  }
}
