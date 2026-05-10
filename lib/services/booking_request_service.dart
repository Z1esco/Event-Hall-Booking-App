import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:eventbookingapp/models/booking_request.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/input_validation_service.dart';
import 'package:eventbookingapp/services/masking_service.dart';
import 'package:eventbookingapp/services/retry_service.dart';

/// Service for managing booking requests
/// - Creates, reads, and updates BookingRequest documents
/// - Encrypts/decrypts sensitive user fields (email, phone)
class BookingRequestService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final EncryptionService _encryption = EncryptionService();
  final InputValidationService _validator = InputValidationService();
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
  static List<String> inclusiveDateStrings(String start, String? end) {
    final DateTime s = DateTime.parse(start);
    final String endStr = (end == null || end.isEmpty) ? start : end;
    final DateTime e = DateTime.parse(endStr);
    final out = <String>[];
    for (var d = DateTime(s.year, s.month, s.day);
        !d.isAfter(DateTime(e.year, e.month, e.day));
        d = d.add(const Duration(days: 1))) {
      out.add(DateFormat('yyyy-MM-dd').format(d));
    }
    return out;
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

      // Encrypt sensitive user data
      String encryptedEmail = _encryption.encrypt(sanitizedEmail);
      String encryptedPhone = _encryption.encrypt(sanitizedPhone);

      BookingRequest encryptedRequest = BookingRequest(
        hallId: request.hallId,
        hallName: sanitizedHallName,
        hallImage: request.hallImage,
        hostId: request.hostId,
        hostName: sanitizedHostName,
        hostVerificationLevel: levels[1],
        userId: request.userId,
        userName: sanitizedUserName,
        userVerificationLevel: levels[0],
        userEmail: encryptedEmail,
        userPhone: encryptedPhone,
        requestedDate: request.requestedDate,
        requestedEndDate: request.requestedEndDate,
        numberOfGuests: request.numberOfGuests,
        eventType: sanitizedEventType,
        specialRequests: sanitizedSpecialRequests,
        totalAmount: request.totalAmount,
        requestedAt: request.requestedAt,
      );

      DocumentReference docRef = await _firestore
          .collection('BookingRequests')
          .add(encryptedRequest.toMap());

      // Block the dates in HallList immediately to prevent double booking requests
      final List<String> datesToBlock =
          inclusiveDateStrings(request.requestedDate, request.requestedEndDate);
      await _firestore.collection('HallList').doc(request.hallId).update({
        'unavailableDates': FieldValue.arrayUnion(datesToBlock),
      });

      debugPrint('[BookingRequestService] Created request ${docRef.id}');

      //Log action
      await _logAction(
        action: 'booking_requested',
        performedBy: request.userId,
        details: {
          'requestId': docRef.id,
          'hallId': request.hallId,
          'date': request.requestedDate,
        },
      );

      return docRef.id;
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

        // Decrypt for host view
        return BookingRequest(
          requestId: request.requestId,
          hallId: request.hallId,
          hallName: request.hallName,
          hallImage: request.hallImage,
          hostId: request.hostId,
          hostName: request.hostName,
          hostVerificationLevel: request.hostVerificationLevel,
          userId: request.userId,
          userName: request.userName,
          userVerificationLevel: request.userVerificationLevel,
          userEmail: _encryption.decrypt(request.userEmail),
          userPhone: _encryption.decrypt(request.userPhone),
          requestedDate: request.requestedDate,
          requestedEndDate: request.requestedEndDate,
          numberOfGuests: request.numberOfGuests,
          eventType: request.eventType,
          specialRequests: request.specialRequests,
          totalAmount: request.totalAmount,
          status: request.status,
          requestedAt: request.requestedAt,
          hostRespondedAt: request.hostRespondedAt,
          hostResponseMessage: request.hostResponseMessage,
          paymentStatus: request.paymentStatus,
          paymentReceiptId: request.paymentReceiptId,
          completedAt: request.completedAt,
        );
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
      await _logAction(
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
  Future<void> rejectRequest(
      String requestId, String hostId, String reason) async {
    try {
      DocumentSnapshot requestDoc =
          await _firestore.collection('BookingRequests').doc(requestId).get();

      if (!requestDoc.exists) {
        throw Exception('Request not found');
      }
      final data = requestDoc.data() as Map<String, dynamic>;

      await _firestore.collection('BookingRequests').doc(requestId).update({
        'status': 'rejected',
        'hostRespondedAt': FieldValue.serverTimestamp(),
        'hostResponseMessage': reason,
      });

      await _sendBookingDecisionMessage(
        requestId: requestId,
        hostId: hostId,
        requestData: data,
        approved: false,
        message: 'Your booking has been rejected.',
        reason: reason.trim(),
      );

      // Free the dates in HallList
      final hallId = data['hallId'];
      final requestedDate = data['requestedDate'];
      final requestedEndDate = data['requestedEndDate'] as String?;
      final List<String> datesToFree =
          inclusiveDateStrings(requestedDate, requestedEndDate);

      await _firestore.collection('HallList').doc(hallId).update({
        'unavailableDates': FieldValue.arrayRemove(datesToFree),
      });

      debugPrint('[BookingRequestService] Rejected request $requestId');

      // Log action
      await _logAction(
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
    batch.set(convRef, {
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
    }, SetOptions(merge: true));
    batch.set(msgRef, payload);
    await batch.commit();
  }

  /// Cancel booking request (by user)
  Future<void> cancelRequest(String requestId, String userId) async {
    try {
      final requestDoc =
          await _firestore.collection('BookingRequests').doc(requestId).get();
      final data = requestDoc.data()!;
      final hallId = data['hallId'];
      final requestedDate = data['requestedDate'];
      final requestedEndDate = data['requestedEndDate'] as String?;
      final List<String> datesToFree =
          inclusiveDateStrings(requestedDate, requestedEndDate);

      await _firestore.collection('BookingRequests').doc(requestId).update({
        'status': 'cancelled',
      });

      // Free the dates in HallList
      await _firestore.collection('HallList').doc(hallId).update({
        'unavailableDates': FieldValue.arrayRemove(datesToFree),
      });

      debugPrint('[BookingRequestService] Cancelled request $requestId');

      // Log action
      await _logAction(
        action: 'booking_cancelled',
        performedBy: userId,
        details: {'requestId': requestId},
      );
    } catch (e) {
      debugPrint('[BookingRequestService] Error cancelling request: $e');
      rethrow;
    }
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

  /// Complete booking (after payment verified) — uses a transaction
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

          // All clear — atomically update both docs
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
        await _logAction(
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

      // Decrypt sensitive data
      return BookingRequest(
        requestId: request.requestId,
        hallId: request.hallId,
        hallName: request.hallName,
        hallImage: request.hallImage,
        hostId: request.hostId,
        hostName: request.hostName,
        hostVerificationLevel: request.hostVerificationLevel,
        userId: request.userId,
        userName: request.userName,
        userVerificationLevel: request.userVerificationLevel,
        userEmail: _encryption.decrypt(request.userEmail),
        userPhone: _encryption.decrypt(request.userPhone),
        requestedDate: request.requestedDate,
        requestedEndDate: request.requestedEndDate,
        numberOfGuests: request.numberOfGuests,
        eventType: request.eventType,
        specialRequests: request.specialRequests,
        totalAmount: request.totalAmount,
        status: request.status,
        requestedAt: request.requestedAt,
        hostRespondedAt: request.hostRespondedAt,
        hostResponseMessage: request.hostResponseMessage,
        paymentStatus: request.paymentStatus,
        paymentReceiptId: request.paymentReceiptId,
        completedAt: request.completedAt,
      );
    } catch (e) {
      debugPrint('[BookingRequestService] Error getting request: $e');
      return null;
    }
  }

  /// Log system action with PII masking for security
  Future<void> _logAction({
    required String action,
    required String performedBy,
    Map<String, dynamic>? details,
  }) async {
    try {
      // Create a masked copy of details for security/privacy
      Map<String, dynamic>? maskedDetails;
      if (details != null) {
        maskedDetails = _maskMapPii(Map<String, dynamic>.from(details));
      }

      await _firestore.collection('SystemLogs').add({
        'action': action,
        'performedBy': performedBy,
        'details': maskedDetails,
        'timestamp': FieldValue.serverTimestamp(),
        'severity': 'info',
      });
    } catch (e) {
      debugPrint('[BookingRequestService] Error logging action: $e');
    }
  }

  /// Recursively masks email and phone fields in a map
  /// Audit Log Data Minimization
  /// Retains SystemLogs for administrative auditing, but applies PII Masking
  /// (e.g. converting john@doe.com to j***n@d**.com) before logging. This limits
  /// data exposure in case the logs are ever exported or compromised.
  Map<String, dynamic> _maskMapPii(Map<String, dynamic> map) {
    map.forEach((key, value) {
      if (value is Map<String, dynamic>) {
        _maskMapPii(value);
      } else if (value is String) {
        final lowerKey = key.toLowerCase();
        if (lowerKey.contains('email')) {
          map[key] = MaskingService.maskEmail(value);
        } else if (lowerKey.contains('phone')) {
          map[key] = MaskingService.maskPhone(value);
        }
      }
    });
    return map;
  }
}
