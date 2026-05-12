import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:eventbookingapp/models/payment_receipt.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/input_validation_service.dart';
import 'package:eventbookingapp/services/booking_request_service.dart';

/// Service for managing payment receipts
class ReceiptService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final EncryptionService _encryption = EncryptionService();
  final InputValidationService _validator = InputValidationService();
  final BookingRequestService _bookingService = BookingRequestService();

  static const String _hostConversationCollection = 'HostConversations';

  /// Upload payment receipt
  Future<String> uploadReceipt({
    required File receiptImage,
    required String bookingRequestId,
    required String hostId,
    required String uploadedBy,
    required String uploadedByName,
    required String accountNumber,
    required String transactionId,
    required String senderName,
    required String bankName,
    required double amount,
    required String paymentMethod,
  }) async {
    try {
      // Sanitize and validate inputs
      String sanitizedName =
          _validator.sanitizeText(uploadedByName, maxLength: 100);
      String sanitizedAccountNumber =
          _validator.sanitizeText(accountNumber, maxLength: 50);
      String sanitizedTransactionId =
          _validator.sanitizeText(transactionId, maxLength: 100);
      String sanitizedSenderName =
          _validator.sanitizeText(senderName, maxLength: 100);
      String sanitizedBankName =
          _validator.sanitizeText(bankName, maxLength: 100);
      String sanitizedPaymentMethod =
          _validator.sanitizeText(paymentMethod, maxLength: 50);

      // Upload image to Firebase Storage
      String fileName =
          'receipts/$uploadedBy/${bookingRequestId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      Reference ref = _storage.ref(fileName);
      UploadTask uploadTask = ref.putFile(receiptImage);
      TaskSnapshot snapshot = await uploadTask;
      String imageUrl = await snapshot.ref.getDownloadURL();

      debugPrint('[ReceiptService] Uploaded receipt image: $imageUrl');

      // Encrypt sensitive metadata after sanitization
      Map<String, String> encryptedMetadata = {
        'accountNumber': _encryption.encrypt(sanitizedAccountNumber),
        'transactionId': _encryption.encrypt(sanitizedTransactionId),
        'senderName': _encryption.encrypt(sanitizedSenderName),
      };

      // Plain metadata (sanitized)
      Map<String, dynamic> plainMetadata = {
        'bankName': sanitizedBankName,
        'amount': amount,
        'paymentMethod': sanitizedPaymentMethod,
      };

      PaymentReceipt receipt = PaymentReceipt(
        bookingRequestId: bookingRequestId,
        hostId: hostId,
        uploadedBy: uploadedBy,
        uploadedByName: sanitizedName,
        receiptImageUrl: imageUrl,
        encryptedMetadata: encryptedMetadata,
        plainMetadata: plainMetadata,
        uploadedAt: DateTime.now(),
      );

      // Save to Firestore
      final receiptMap = receipt.toMap();
      debugPrint(
          '[ReceiptService] DEBUG: bookingRequestId=${receiptMap['bookingRequestId']}');
      debugPrint(
          '[ReceiptService] DEBUG: uploadedBy=${receiptMap['uploadedBy']}');
      debugPrint('[ReceiptService] DEBUG: status=${receiptMap['status']}');
      DocumentReference docRef =
          await _firestore.collection('PaymentReceipts').add(receiptMap);

      // Update booking request
      await _bookingService.updatePaymentStatus(
          bookingRequestId, 'pending_verification', docRef.id);

      debugPrint('[ReceiptService] Created receipt ${docRef.id}');

      // Notify host about the receipt upload
      await _sendHostReceiptNotification(
        bookingRequestId: bookingRequestId,
        bankName: sanitizedBankName,
        amount: amount,
      );

      // Log action
      await _logAction(
        action: 'receipt_uploaded',
        performedBy: uploadedBy,
        details: {
          'receiptId': docRef.id,
          'bookingRequestId': bookingRequestId,
        },
      );

      return docRef.id;
    } catch (e) {
      debugPrint('[ReceiptService] Error uploading receipt: $e');
      rethrow;
    }
  }

  /// Send a notification to the host's conversation about a receipt upload
  Future<void> _sendHostReceiptNotification({
    required String bookingRequestId,
    required String bankName,
    required double amount,
  }) async {
    try {
      // Get booking request data
      final requestDoc = await _firestore
          .collection('BookingRequests')
          .doc(bookingRequestId)
          .get();

      if (!requestDoc.exists) return;

      final data = requestDoc.data() as Map<String, dynamic>;
      final String guestId = (data['userId'] ?? '').toString();
      final String hostId = (data['hostId'] ?? '').toString();
      final String hallId = (data['hallId'] ?? '').toString();
      final String hallName = (data['hallName'] ?? 'Hall').toString();
      final String guestName = (data['userName'] ?? 'Guest').toString();
      final String hostName = (data['hostName'] ?? 'Host').toString();

      if (guestId.isEmpty || hostId.isEmpty || hallId.isEmpty) return;

      final String conversationId = '${guestId}__${hostId}__$hallId';
      final convRef = _firestore
          .collection(_hostConversationCollection)
          .doc(conversationId);
      final msgRef = convRef.collection('messages').doc();

      final String notificationText =
          'A payment receipt of RM ${amount.toStringAsFixed(2)} via $bankName '
          'has been uploaded for $hallName. Please verify.';

      final batch = _firestore.batch();
      batch.set(msgRef, {
        'senderId': guestId,
        'text': notificationText,
        'type': 'receipt_uploaded',
        'bookingRequestId': bookingRequestId,
        'hallName': hallName,
        'createdAt': FieldValue.serverTimestamp(),
      });

      batch.set(
          convRef,
          {
            'guestId': guestId,
            'hostId': hostId,
            'hallId': hallId,
            'hallName': hallName,
            'hostName': hostName,
            'guestName': guestName,
            'lastMessage': notificationText,
            'lastMessageAt': FieldValue.serverTimestamp(),
            'guestArchived': false,
            'hostArchived': false,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true));

      await batch.commit();

      debugPrint(
          '[ReceiptService] Sent receipt notification to conversation $conversationId');
    } catch (e) {
      debugPrint('[ReceiptService] Error sending receipt notification: $e');
    }
  }

  /// Auto-generate and send a booking confirmation receipt to the user
  /// with a unique verification ID after host verifies payment.
  Future<void> sendReceiptConfirmationMessage({
    required String receiptId,
    required String bookingRequestId,
    required String hostId,
    required String hostName,
  }) async {
    try {
      // Generate unique verification ID
      final String verificationId = const Uuid().v4();

      // Read receipt data
      final receiptDoc =
          await _firestore.collection('PaymentReceipts').doc(receiptId).get();
      if (!receiptDoc.exists) {
        debugPrint('[ReceiptService] Receipt doc not found for confirmation');
        return;
      }
      final receiptData = receiptDoc.data() as Map<String, dynamic>;
      final plainMeta = receiptData['plainMetadata'] as Map<String, dynamic>?;
      final String bankName = plainMeta?['bankName']?.toString() ?? '';
      final String paymentMethod =
          plainMeta?['paymentMethod']?.toString() ?? '';
      final double amount = (plainMeta?['amount'] as num?)?.toDouble() ?? 0;

      // Read booking request data
      final requestDoc = await _firestore
          .collection('BookingRequests')
          .doc(bookingRequestId)
          .get();
      if (!requestDoc.exists) {
        debugPrint(
            '[ReceiptService] Booking request not found for confirmation');
        return;
      }
      final requestData = requestDoc.data() as Map<String, dynamic>;
      final String guestId = (requestData['userId'] ?? '').toString();
      final String hallId = (requestData['hallId'] ?? '').toString();
      final String hallName = (requestData['hallName'] ?? 'Hall').toString();
      final String hallImage = (requestData['hallImage'] ?? '').toString();
      final String guestName = (requestData['userName'] ?? 'Guest').toString();
      final String requestedDate =
          (requestData['requestedDate'] ?? '').toString();
      final String? requestedEndDate =
          requestData['requestedEndDate']?.toString();

      if (guestId.isEmpty || hallId.isEmpty) return;

      final String conversationId = '${guestId}__${hostId}__$hallId';
      final convRef = _firestore
          .collection(_hostConversationCollection)
          .doc(conversationId);
      final msgRef = convRef.collection('messages').doc();

      final String confirmationText =
          'Your booking for $hallName has been confirmed. '
          'Payment of RM ${amount.toStringAsFixed(2)} via $bankName ($paymentMethod) has been verified. '
          'Use verification ID: $verificationId for future reference.';

      final batch = _firestore.batch();

      batch.set(msgRef, {
        'senderId': hostId,
        'text': confirmationText,
        'type': 'booking_receipt',
        'bookingStatus': 'completed',
        'bookingRequestId': bookingRequestId,
        'hallId': hallId,
        'hallName': hallName,
        'hallImage': hallImage,
        'requestedDate': requestedDate,
        'requestedEndDate': requestedEndDate,
        'totalAmount': amount,
        'verificationId': verificationId,
        'paymentMethod': paymentMethod,
        'bankName': bankName,
        'createdAt': FieldValue.serverTimestamp(),
      });

      batch.set(
          convRef,
          {
            'guestId': guestId,
            'hostId': hostId,
            'hallId': hallId,
            'hallName': hallName,
            'hostName': hostName,
            'guestName': guestName,
            'lastMessage':
                'Booking confirmed for $hallName — ID: $verificationId',
            'lastMessageAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
            'guestArchived': false,
            'hostArchived': false,
          },
          SetOptions(merge: true));

      await batch.commit();

      debugPrint(
          '[ReceiptService] Sent booking receipt verification ID: $verificationId');

      // Log action
      await _logAction(
        action: 'receipt_confirmation_sent',
        performedBy: hostId,
        details: {
          'receiptId': receiptId,
          'bookingRequestId': bookingRequestId,
          'verificationId': verificationId,
        },
      );
    } catch (e) {
      debugPrint(
          '[ReceiptService] Error sending receipt confirmation message: $e');
    }
  }

  /// Get pending receipts for host
  Stream<List<PaymentReceipt>> getPendingReceipts(String hostId) {
    debugPrint(
        '[ReceiptService] getPendingReceipts called with hostId=$hostId');
    return _firestore
        .collection('PaymentReceipts')
        .where('hostId', isEqualTo: hostId)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((snapshot) {
      debugPrint(
          '[ReceiptService] getPendingReceipts: got ${snapshot.docs.length} docs');
      for (var doc in snapshot.docs) {
        debugPrint(
            '[ReceiptService]   doc ${doc.id}: hostId=${doc.data()['hostId']}, status=${doc.data()['status']}');
      }
      return snapshot.docs
          .map((doc) => PaymentReceipt.fromMap(doc.data(), doc.id))
          .toList();
    }).handleError((error) {
      debugPrint('[ReceiptService] getPendingReceipts ERROR: $error');
      return <PaymentReceipt>[]; // Return empty list on error
    });
  }

  /// Get receipt by ID with decrypted data
  Future<PaymentReceipt?> getReceiptWithDecryption(String receiptId) async {
    try {
      DocumentSnapshot doc =
          await _firestore.collection('PaymentReceipts').doc(receiptId).get();

      if (!doc.exists) return null;

      return PaymentReceipt.fromMap(doc.data() as Map<String, dynamic>, doc.id);
    } catch (e) {
      debugPrint('[ReceiptService] Error getting receipt: $e');
      return null;
    }
  }

  /// Verify receipt (by host) — completes booking + sends confirmation message
  Future<void> verifyReceipt(
      String receiptId, String hostId, String hostName) async {
    try {
      // Get receipt
      DocumentSnapshot receiptDoc =
          await _firestore.collection('PaymentReceipts').doc(receiptId).get();

      if (!receiptDoc.exists) {
        throw Exception('Receipt not found');
      }

      Map<String, dynamic> receiptData =
          receiptDoc.data() as Map<String, dynamic>;
      String bookingRequestId = receiptData['bookingRequestId'];

      // Update receipt status
      await _firestore.collection('PaymentReceipts').doc(receiptId).update({
        'status': 'verified',
        'verifiedAt': FieldValue.serverTimestamp(),
        'verifiedBy': hostId,
        'verifiedByName': hostName,
      });

      // Complete the booking
      await _bookingService.completeBooking(bookingRequestId);

      // Send auto-generated receipt confirmation message to user
      await sendReceiptConfirmationMessage(
        receiptId: receiptId,
        bookingRequestId: bookingRequestId,
        hostId: hostId,
        hostName: hostName,
      );

      debugPrint('[ReceiptService] Verified receipt $receiptId');

      // Log action
      await _logAction(
        action: 'receipt_verified',
        performedBy: hostId,
        details: {
          'receiptId': receiptId,
          'bookingRequestId': bookingRequestId,
        },
      );
    } catch (e) {
      debugPrint('[ReceiptService] Error verifying receipt: $e');
      rethrow;
    }
  }

  /// Reject receipt (by host)
  Future<void> rejectReceipt(
      String receiptId, String hostId, String reason) async {
    try {
      // Get receipt
      DocumentSnapshot receiptDoc =
          await _firestore.collection('PaymentReceipts').doc(receiptId).get();

      if (!receiptDoc.exists) {
        throw Exception('Receipt not found');
      }

      Map<String, dynamic> receiptData =
          receiptDoc.data() as Map<String, dynamic>;
      String bookingRequestId = receiptData['bookingRequestId'];

      // Update receipt status
      await _firestore.collection('PaymentReceipts').doc(receiptId).update({
        'status': 'rejected',
        'rejectionReason': reason,
      });

      // Update booking request payment status
      await _bookingService.updatePaymentStatus(
          bookingRequestId, 'unpaid', null);

      debugPrint('[ReceiptService] Rejected receipt $receiptId');

      // Log action
      await _logAction(
        action: 'receipt_rejected',
        performedBy: hostId,
        details: {
          'receiptId': receiptId,
          'bookingRequestId': bookingRequestId,
          'reason': reason,
        },
      );
    } catch (e) {
      debugPrint('[ReceiptService] Error rejecting receipt: $e');
      rethrow;
    }
  }

  /// Get receipts for a booking request
  Future<List<PaymentReceipt>> getReceiptsForBooking(
      String bookingRequestId) async {
    try {
      QuerySnapshot snapshot = await _firestore
          .collection('PaymentReceipts')
          .where('bookingRequestId', isEqualTo: bookingRequestId)
          .orderBy('uploadedAt', descending: true)
          .get();

      return snapshot.docs
          .map((doc) => PaymentReceipt.fromMap(
              doc.data() as Map<String, dynamic>, doc.id))
          .toList();
    } catch (e) {
      debugPrint('[ReceiptService] Error getting receipts for booking: $e');
      return [];
    }
  }

  /// Decrypt receipt metadata (for authorized users)
  Map<String, String> decryptMetadata(Map<String, String> encryptedMetadata) {
    return {
      'accountNumber':
          _encryption.decrypt(encryptedMetadata['accountNumber'] ?? ''),
      'transactionId':
          _encryption.decrypt(encryptedMetadata['transactionId'] ?? ''),
      'senderName': _encryption.decrypt(encryptedMetadata['senderName'] ?? ''),
    };
  }

  /// Log system action
  Future<void> _logAction({
    required String action,
    required String performedBy,
    Map<String, dynamic>? details,
  }) async {
    try {
      await _firestore.collection('SystemLogs').add({
        'action': action,
        'performedBy': performedBy,
        'details': details,
        'timestamp': FieldValue.serverTimestamp(),
        'severity': 'info',
      });
    } catch (e) {
      debugPrint('[ReceiptService] Error logging action: $e');
    }
  }
}
