import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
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

  /// Upload payment receipt
  Future<String> uploadReceipt({
    required File receiptImage,
    required String bookingRequestId,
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
        uploadedBy: uploadedBy,
        uploadedByName: sanitizedName,
        receiptImageUrl: imageUrl,
        encryptedMetadata: encryptedMetadata,
        plainMetadata: plainMetadata,
        uploadedAt: DateTime.now(),
      );

      // Save to Firestore
      DocumentReference docRef =
          await _firestore.collection('PaymentReceipts').add(receipt.toMap());

      // Update booking request
      await _bookingService.updatePaymentStatus(
          bookingRequestId, 'pending_verification', docRef.id);

      debugPrint('[ReceiptService] Created receipt ${docRef.id}');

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

  /// Get pending receipts for host
  Stream<List<PaymentReceipt>> getPendingReceipts(String hostId) {
    return _firestore
        .collection('PaymentReceipts')
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .asyncMap((snapshot) async {
      List<PaymentReceipt> receipts = [];

      for (var doc in snapshot.docs) {
        PaymentReceipt receipt = PaymentReceipt.fromMap(doc.data(), doc.id);

        // Check if booking request belongs to this host
        var bookingDoc = await _firestore
            .collection('BookingRequests')
            .doc(receipt.bookingRequestId)
            .get();

        if (bookingDoc.exists) {
          var bookingData = bookingDoc.data() as Map<String, dynamic>;
          if (bookingData['hostId'] == hostId) {
            receipts.add(receipt);
          }
        }
      }

      return receipts;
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

  /// Verify receipt (by host)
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
