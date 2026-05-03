import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/models/hall_listing_draft.dart';

/// Document type for host applications
class ApplicationDocument {
  final String
      type; // businessLicense, identificationPhoto, selfie, taxCertificate
  final String url;
  final String? urlSha256;
  final DateTime uploadedAt;

  ApplicationDocument({
    required this.type,
    required this.url,
    this.urlSha256,
    required this.uploadedAt,
  });

  Map<String, dynamic> toMap() => {
        'type': type,
        'url': url,
        if (urlSha256 != null && urlSha256!.isNotEmpty) 'urlSha256': urlSha256,
        'uploadedAt': Timestamp.fromDate(uploadedAt),
      };

  factory ApplicationDocument.fromMap(Map<String, dynamic> map) {
    return ApplicationDocument(
      type: map['type'] ?? '',
      url: map['url'] ?? '',
      urlSha256: map['urlSha256'] as String?,
      uploadedAt: (map['uploadedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}

/// Host application model
class HostApplication {
  final String? applicationId;
  final String userId;
  final String userName;
  final int userVerificationLevel;
  final String userEmail; // Encrypted
  final String phoneNumber; // Encrypted
  final String businessName;
  final String businessType;
  final String? businessRegistration; // Encrypted
  final String address;
  final String city;
  final String description;

  /// Venue details collected in the multi-step host flow (map, photos, pricing, etc.)
  final HallListingDraft? hallListing;
  final List<ApplicationDocument> documents;
  final String status; // pending, approved, rejected
  final DateTime appliedAt;
  final DateTime? reviewedAt;
  final String? reviewedBy;
  final String? reviewedByName;
  final String? rejectionReason;

  HostApplication({
    this.applicationId,
    required this.userId,
    required this.userName,
    this.userVerificationLevel = 0,
    required this.userEmail,
    required this.phoneNumber,
    required this.businessName,
    required this.businessType,
    this.businessRegistration,
    required this.address,
    required this.city,
    required this.description,
    this.hallListing,
    required this.documents,
    this.status = 'pending',
    required this.appliedAt,
    this.reviewedAt,
    this.reviewedBy,
    this.reviewedByName,
    this.rejectionReason,
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'userName': userName,
      'userVerificationLevel': userVerificationLevel,
      'userEmail': userEmail,
      'phoneNumber': phoneNumber,
      'businessName': businessName,
      'businessType': businessType,
      'businessRegistration': businessRegistration,
      'address': address,
      'city': city,
      'description': description,
      if (hallListing != null) 'hallListing': hallListing!.toMap(),
      'documents': documents.map((d) => d.toMap()).toList(),
      'status': status,
      'appliedAt': Timestamp.fromDate(appliedAt),
      'reviewedAt': reviewedAt != null ? Timestamp.fromDate(reviewedAt!) : null,
      'reviewedBy': reviewedBy,
      'reviewedByName': reviewedByName,
      'rejectionReason': rejectionReason,
    };
  }

  factory HostApplication.fromMap(
      Map<String, dynamic> map, String applicationId) {
    return HostApplication(
      applicationId: applicationId,
      userId: map['userId'] ?? '',
      userName: map['userName'] ?? '',
      userVerificationLevel:
          ((map['userVerificationLevel'] as num?) ?? 0).toInt(),
      userEmail: map['userEmail'] ?? '',
      phoneNumber: map['phoneNumber'] ?? '',
      businessName: map['businessName'] ?? '',
      businessType: map['businessType'] ?? '',
      businessRegistration: map['businessRegistration'],
      address: map['address'] ?? '',
      city: map['city'] ?? '',
      description: map['description'] ?? '',
      hallListing: HallListingDraft.maybeFromMap(map['hallListing']),
      documents: (map['documents'] as List<dynamic>?)
              ?.map(
                  (d) => ApplicationDocument.fromMap(d as Map<String, dynamic>))
              .toList() ??
          [],
      status: map['status'] ?? 'pending',
      appliedAt: (map['appliedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      reviewedAt: (map['reviewedAt'] as Timestamp?)?.toDate(),
      reviewedBy: map['reviewedBy'],
      reviewedByName: map['reviewedByName'],
      rejectionReason: map['rejectionReason'],
    );
  }

  HostApplication copyWith({
    String? status,
    DateTime? reviewedAt,
    String? reviewedBy,
    String? reviewedByName,
    String? rejectionReason,
    HallListingDraft? hallListing,
  }) {
    return HostApplication(
      applicationId: applicationId,
      userId: userId,
      userName: userName,
      userVerificationLevel: userVerificationLevel,
      userEmail: userEmail,
      phoneNumber: phoneNumber,
      businessName: businessName,
      businessType: businessType,
      businessRegistration: businessRegistration,
      address: address,
      city: city,
      description: description,
      hallListing: hallListing ?? this.hallListing,
      documents: documents,
      status: status ?? this.status,
      appliedAt: appliedAt,
      reviewedAt: reviewedAt ?? this.reviewedAt,
      reviewedBy: reviewedBy ?? this.reviewedBy,
      reviewedByName: reviewedByName ?? this.reviewedByName,
      rejectionReason: rejectionReason ?? this.rejectionReason,
    );
  }

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';
}
