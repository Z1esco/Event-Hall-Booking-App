import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:eventbookingapp/models/hall_listing_draft.dart';
import 'package:eventbookingapp/models/host_application.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/input_validation_service.dart';

/// Service for managing host applications
/// - Creates and reviews HostApplication documents
/// - Encrypts/decrypts sensitive business and contact data
class HostService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final EncryptionService _encryption = EncryptionService();
  final InputValidationService _validator = InputValidationService();

  bool _isSensitiveDocumentType(String type) {
    return type == 'businessLicense' ||
        type == 'identificationPhoto' ||
        type == 'identificationPdf' ||
        type == 'selfie';
  }

  List<ApplicationDocument> _protectDocuments(List<ApplicationDocument> docs) {
    return docs.map((doc) {
      if (!_isSensitiveDocumentType(doc.type)) return doc;
      return ApplicationDocument(
        type: doc.type,
        url: _encryption.encrypt(doc.url),
        urlSha256: _encryption.hash(doc.url),
        uploadedAt: doc.uploadedAt,
      );
    }).toList();
  }

  List<ApplicationDocument> _revealDocuments(List<ApplicationDocument> docs) {
    return docs.map((doc) {
      if (!_isSensitiveDocumentType(doc.type)) return doc;
      final decrypted = _encryption.decrypt(doc.url);
      return ApplicationDocument(
        type: doc.type,
        // Backward-compatible: keep old plaintext URLs readable.
        url: decrypted.isNotEmpty ? decrypted : doc.url,
        urlSha256: doc.urlSha256,
        uploadedAt: doc.uploadedAt,
      );
    }).toList();
  }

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

  HallListingDraft? _sanitizeHallListing(HallListingDraft? hl) {
    if (hl == null) return null;
    return HallListingDraft(
      hallType: _validator.sanitizeText(hl.hallType, maxLength: 80),
      latitude: hl.latitude,
      longitude: hl.longitude,
      placeAddress: _validator.sanitizeText(hl.placeAddress, maxLength: 300),
      toiletCount: hl.toiletCount.clamp(0, 9999),
      prayerRoomCount: hl.prayerRoomCount.clamp(0, 999),
      maxGuests: hl.maxGuests.clamp(1, 100000),
      amenities: hl.amenities
          .map((a) => _validator.sanitizeText(a, maxLength: 60))
          .toList(),
      photoUrls: List<String>.from(hl.photoUrls),
      hallTitle: _validator.sanitizeText(hl.hallTitle, maxLength: 50),
      highlights: hl.highlights
          .take(2)
          .map((h) => _validator.sanitizeText(h, maxLength: 40))
          .toList(),
      hallDescription:
          _validator.sanitizeText(hl.hallDescription, maxLength: 2000),
      weekdayPriceRm: hl.weekdayPriceRm.clamp(0, 1e7),
      weekendPriceRm: hl.weekendPriceRm.clamp(0, 1e7),
    );
  }

  /// Create a new host application
  Future<String> createApplication(HostApplication application) async {
    try {
      // Validate and sanitize inputs
      if (!_validator.isValidEmail(application.userEmail)) {
        throw Exception('Invalid email format');
      }
      if (!_validator.isValidPhone(application.phoneNumber)) {
        throw Exception('Invalid phone number format');
      }
      if (!_validator.isValidName(application.userName)) {
        throw Exception('Invalid name format');
      }

      // Sanitize all text inputs
      String sanitizedBusinessName =
          _validator.sanitizeText(application.businessName, maxLength: 200);
      String sanitizedBusinessType =
          _validator.sanitizeText(application.businessType, maxLength: 100);
      String sanitizedAddress =
          _validator.sanitizeText(application.address, maxLength: 300);
      String sanitizedCity =
          _validator.sanitizeText(application.city, maxLength: 100);
      String sanitizedDescription =
          _validator.sanitizeText(application.description, maxLength: 1000);
      String sanitizedEmail =
          _validator.sanitizeText(application.userEmail, maxLength: 255);
      String sanitizedPhone =
          _validator.sanitizeText(application.phoneNumber, maxLength: 20);
      String? sanitizedBizReg = application.businessRegistration != null
          ? _validator.sanitizeText(application.businessRegistration!,
              maxLength: 100)
          : null;

      // Encrypt sensitive data after sanitization
      String encryptedEmail = _encryption.encrypt(sanitizedEmail);
      String encryptedPhone = _encryption.encrypt(sanitizedPhone);
      String? encryptedBizReg =
          sanitizedBizReg != null ? _encryption.encrypt(sanitizedBizReg) : null;

      final HallListingDraft? safeHall =
          _sanitizeHallListing(application.hallListing);
      final int userVerificationLevel =
          await _getUserVerificationLevel(application.userId);

      HostApplication encryptedApp = HostApplication(
        userId: application.userId,
        userName: _validator.sanitizeText(application.userName, maxLength: 100),
        userVerificationLevel: userVerificationLevel,
        userEmail: encryptedEmail,
        phoneNumber: encryptedPhone,
        businessName: sanitizedBusinessName,
        businessType: sanitizedBusinessType,
        businessRegistration: encryptedBizReg,
        address: sanitizedAddress,
        city: sanitizedCity,
        description: sanitizedDescription,
        hallListing: safeHall,
        documents: _protectDocuments(application.documents),
        appliedAt: application.appliedAt,
      );

      DocumentReference docRef = await _firestore
          .collection('HostApplications')
          .add(encryptedApp.toMap());

      // Update user document — only hostStatus is allowed by rules here.
      // hostApplicationId is set later by the promoteToHost Cloud Function.
      await _firestore.collection('users').doc(application.userId).update({
        'hostStatus': 'pending',
      });

      debugPrint('[HostService] Created application ${docRef.id}');
      return docRef.id;
    } catch (e) {
      debugPrint('[HostService] Error creating application: $e');
      rethrow;
    }
  }

  /// Get user's host application
  Future<HostApplication?> getUserApplication(String userId) async {
    try {
      QuerySnapshot snapshot = await _firestore
          .collection('HostApplications')
          .where('userId', isEqualTo: userId)
          .limit(1)
          .get();

      if (snapshot.docs.isEmpty) return null;

      DocumentSnapshot doc = snapshot.docs.first;
      HostApplication app =
          HostApplication.fromMap(doc.data() as Map<String, dynamic>, doc.id);

      // Decrypt sensitive data
      return HostApplication(
        applicationId: app.applicationId,
        userId: app.userId,
        userName: app.userName,
        userVerificationLevel: app.userVerificationLevel,
        userEmail: _encryption.decrypt(app.userEmail),
        phoneNumber: _encryption.decrypt(app.phoneNumber),
        businessName: app.businessName,
        businessType: app.businessType,
        businessRegistration: app.businessRegistration != null
            ? _encryption.decrypt(app.businessRegistration!)
            : null,
        address: app.address,
        city: app.city,
        description: app.description,
        hallListing: app.hallListing,
        documents: _revealDocuments(app.documents),
        status: app.status,
        appliedAt: app.appliedAt,
        reviewedAt: app.reviewedAt,
        reviewedBy: app.reviewedBy,
        reviewedByName: app.reviewedByName,
        rejectionReason: app.rejectionReason,
      );
    } catch (e) {
      debugPrint('[HostService] Error getting user application: $e');
      return null;
    }
  }

  /// Get pending applications stream (for admin)
  Stream<List<HostApplication>> getPendingApplications() {
    return _firestore
        .collection('HostApplications')
        .where('status', isEqualTo: 'pending')
        .orderBy('appliedAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        HostApplication app = HostApplication.fromMap(doc.data(), doc.id);

        // Decrypt for admin view
        return HostApplication(
          applicationId: app.applicationId,
          userId: app.userId,
          userName: app.userName,
          userVerificationLevel: app.userVerificationLevel,
          userEmail: _encryption.decrypt(app.userEmail),
          phoneNumber: _encryption.decrypt(app.phoneNumber),
          businessName: app.businessName,
          businessType: app.businessType,
          businessRegistration: app.businessRegistration != null
              ? _encryption.decrypt(app.businessRegistration!)
              : null,
          address: app.address,
          city: app.city,
          description: app.description,
          hallListing: app.hallListing,
            documents: _revealDocuments(app.documents),
          status: app.status,
          appliedAt: app.appliedAt,
          reviewedAt: app.reviewedAt,
          reviewedBy: app.reviewedBy,
          reviewedByName: app.reviewedByName,
          rejectionReason: app.rejectionReason,
        );
      }).toList();
    });
  }

  /// Approve host application
  Future<void> approveApplication(
      String applicationId, String adminId, String adminName) async {
    try {
      // Get application
      DocumentSnapshot appDoc = await _firestore
          .collection('HostApplications')
          .doc(applicationId)
          .get();

      if (!appDoc.exists) {
        throw Exception('Application not found');
      }

      Map<String, dynamic> appData = appDoc.data() as Map<String, dynamic>;
      String userId = appData['userId'];

      // Update application status
      await _firestore
          .collection('HostApplications')
          .doc(applicationId)
          .update({
        'status': 'approved',
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewedBy': adminId,
        'reviewedByName': adminName,
      });

      // Assign host role directly — admin is allowed by Firestore rules.
      // (We don't use _roleService.assignHostRole here because that calls
      //  the promoteToHost callable which authenticates as the *caller*.)
      await _firestore.collection('users').doc(userId).update({
        'role': 'host',
        'isHost': true,
        'hostStatus': 'approved',
        'hostApplicationId': applicationId,
        'hostApprovedAt': FieldValue.serverTimestamp(),
      });

      debugPrint('[HostService] Approved application $applicationId');

      // Log action
      await _logAction(
        action: 'host_approved',
        performedBy: adminId,
        targetUser: userId,
        details: {'applicationId': applicationId},
      );
    } catch (e) {
      debugPrint('[HostService] Error approving application: $e');
      rethrow;
    }
  }

  /// Reject host application
  Future<void> rejectApplication(String applicationId, String adminId,
      String adminName, String reason) async {
    try {
      // Get application
      DocumentSnapshot appDoc = await _firestore
          .collection('HostApplications')
          .doc(applicationId)
          .get();

      if (!appDoc.exists) {
        throw Exception('Application not found');
      }

      Map<String, dynamic> appData = appDoc.data() as Map<String, dynamic>;
      String userId = appData['userId'];

      // Update application status
      await _firestore
          .collection('HostApplications')
          .doc(applicationId)
          .update({
        'status': 'rejected',
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewedBy': adminId,
        'reviewedByName': adminName,
        'rejectionReason': reason,
      });

      // Update user document
      await _firestore.collection('users').doc(userId).update({
        'hostStatus': 'rejected',
      });

      debugPrint('[HostService] Rejected application $applicationId');

      // Log action
      await _logAction(
        action: 'host_rejected',
        performedBy: adminId,
        targetUser: userId,
        details: {'applicationId': applicationId, 'reason': reason},
      );
    } catch (e) {
      debugPrint('[HostService] Error rejecting application: $e');
      rethrow;
    }
  }

  /// Get all applications (for admin)
  Stream<List<HostApplication>> getAllApplications() {
    return _firestore
        .collection('HostApplications')
        .orderBy('appliedAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        HostApplication app = HostApplication.fromMap(doc.data(), doc.id);

        // Decrypt for admin view
        return HostApplication(
          applicationId: app.applicationId,
          userId: app.userId,
          userName: app.userName,
          userVerificationLevel: app.userVerificationLevel,
          userEmail: _encryption.decrypt(app.userEmail),
          phoneNumber: _encryption.decrypt(app.phoneNumber),
          businessName: app.businessName,
          businessType: app.businessType,
          businessRegistration: app.businessRegistration != null
              ? _encryption.decrypt(app.businessRegistration!)
              : null,
          address: app.address,
          city: app.city,
          description: app.description,
          hallListing: app.hallListing,
            documents: _revealDocuments(app.documents),
          status: app.status,
          appliedAt: app.appliedAt,
          reviewedAt: app.reviewedAt,
          reviewedBy: app.reviewedBy,
          reviewedByName: app.reviewedByName,
          rejectionReason: app.rejectionReason,
        );
      }).toList();
    });
  }

  /// Log system action
  Future<void> _logAction({
    required String action,
    required String performedBy,
    String? targetUser,
    Map<String, dynamic>? details,
  }) async {
    try {
      await _firestore.collection('SystemLogs').add({
        'action': action,
        'performedBy': performedBy,
        'targetUser': targetUser,
        'details': details,
        'timestamp': FieldValue.serverTimestamp(),
        'severity': 'info',
      });
    } catch (e) {
      debugPrint('[HostService] Error logging action: $e');
    }
  }
}
