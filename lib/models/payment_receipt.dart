import 'package:cloud_firestore/cloud_firestore.dart';

/// Payment receipt model with encrypted sensitive data
class PaymentReceipt {
  final String? receiptId;
  final String bookingRequestId;
  final String hostId;
  final String uploadedBy;
  final String uploadedByName;
  final String receiptImageUrl;
  final Map<String, String>
      encryptedMetadata; // Account #, Transaction ID, Sender Name
  final Map<String, dynamic> plainMetadata; // Bank name, amount, payment method
  final DateTime uploadedAt;
  final DateTime? verifiedAt;
  final String? verifiedBy;
  final String? verifiedByName;
  final String status; // pending, verified, rejected
  final String? rejectionReason;

  PaymentReceipt({
    this.receiptId,
    required this.bookingRequestId,
    required this.hostId,
    required this.uploadedBy,
    required this.uploadedByName,
    required this.receiptImageUrl,
    required this.encryptedMetadata,
    required this.plainMetadata,
    required this.uploadedAt,
    this.verifiedAt,
    this.verifiedBy,
    this.verifiedByName,
    this.status = 'pending',
    this.rejectionReason,
  });

  Map<String, dynamic> toMap() {
    return {
      'bookingRequestId': bookingRequestId,
      'hostId': hostId,
      'uploadedBy': uploadedBy,
      'uploadedByName': uploadedByName,
      'receiptImageUrl': receiptImageUrl,
      'encryptedMetadata': encryptedMetadata,
      'plainMetadata': plainMetadata,
      'uploadedAt': Timestamp.fromDate(uploadedAt),
      'verifiedAt': verifiedAt != null ? Timestamp.fromDate(verifiedAt!) : null,
      'verifiedBy': verifiedBy,
      'verifiedByName': verifiedByName,
      'status': status,
      'rejectionReason': rejectionReason,
    };
  }

  factory PaymentReceipt.fromMap(Map<String, dynamic> map, String receiptId) {
    return PaymentReceipt(
      receiptId: receiptId,
      bookingRequestId: map['bookingRequestId'] ?? '',
      hostId: map['hostId'] ?? '',
      uploadedBy: map['uploadedBy'] ?? '',
      uploadedByName: map['uploadedByName'] ?? '',
      receiptImageUrl: map['receiptImageUrl'] ?? '',
      encryptedMetadata:
          Map<String, String>.from(map['encryptedMetadata'] ?? {}),
      plainMetadata: Map<String, dynamic>.from(map['plainMetadata'] ?? {}),
      uploadedAt: (map['uploadedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      verifiedAt: (map['verifiedAt'] as Timestamp?)?.toDate(),
      verifiedBy: map['verifiedBy'],
      verifiedByName: map['verifiedByName'],
      status: map['status'] ?? 'pending',
      rejectionReason: map['rejectionReason'],
    );
  }

  PaymentReceipt copyWith({
    String? status,
    DateTime? verifiedAt,
    String? verifiedBy,
    String? verifiedByName,
    String? rejectionReason,
  }) {
    return PaymentReceipt(
      receiptId: receiptId,
      bookingRequestId: bookingRequestId,
      hostId: hostId,
      uploadedBy: uploadedBy,
      uploadedByName: uploadedByName,
      receiptImageUrl: receiptImageUrl,
      encryptedMetadata: encryptedMetadata,
      plainMetadata: plainMetadata,
      uploadedAt: uploadedAt,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      verifiedBy: verifiedBy ?? this.verifiedBy,
      verifiedByName: verifiedByName ?? this.verifiedByName,
      status: status ?? this.status,
      rejectionReason: rejectionReason ?? this.rejectionReason,
    );
  }

  bool get isPending => status == 'pending';
  bool get isVerified => status == 'verified';
  bool get isRejected => status == 'rejected';

  // Get decrypted account number (requires EncryptionService)
  String getDecryptedAccountNumber(String Function(String) decrypt) {
    String? encrypted = encryptedMetadata['accountNumber'];
    return encrypted != null ? decrypt(encrypted) : 'N/A';
  }

  // Get decrypted transaction ID
  String getDecryptedTransactionId(String Function(String) decrypt) {
    String? encrypted = encryptedMetadata['transactionId'];
    return encrypted != null ? decrypt(encrypted) : 'N/A';
  }

  // Get decrypted sender name
  String getDecryptedSenderName(String Function(String) decrypt) {
    String? encrypted = encryptedMetadata['senderName'];
    return encrypted != null ? decrypt(encrypted) : 'N/A';
  }

  // Get plain metadata values
  String get bankName => plainMetadata['bankName'] ?? 'Unknown';
  double get amount => (plainMetadata['amount'] ?? 0).toDouble();
  String get paymentMethod => plainMetadata['paymentMethod'] ?? 'Unknown';
}
