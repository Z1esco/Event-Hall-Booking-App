import 'package:cloud_firestore/cloud_firestore.dart';

/// Booking request model for host approval workflow
class BookingRequest {
  final String? requestId;
  final String hallId;
  final String hallName;
  final String hallImage;
  final String hostId;
  final String hostName;
  final int hostVerificationLevel;
  final String userId;
  final String userName;
  final int userVerificationLevel;
  final String userEmail; // Plaintext (sanitised); confidentiality via Firestore rules.
  final String userPhone; // Plaintext (sanitised); confidentiality via Firestore rules.
  final String requestedDate; // yyyy-MM-dd (start / single day)
  /// Inclusive end date yyyy-MM-dd; if null or same as [requestedDate], booking is one day.
  final String? requestedEndDate;
  final int numberOfGuests;
  final String eventType;
  final String? specialRequests;
  final double totalAmount;
  final String status; // pending, approved, rejected, cancelled, completed
  final DateTime requestedAt;
  final DateTime? hostRespondedAt;
  final String? hostResponseMessage;
  final String paymentStatus; // unpaid, pending_verification, paid
  final String? paymentReceiptId;
  final DateTime? completedAt;

  BookingRequest({
    this.requestId,
    required this.hallId,
    required this.hallName,
    required this.hallImage,
    required this.hostId,
    required this.hostName,
    this.hostVerificationLevel = 0,
    required this.userId,
    required this.userName,
    this.userVerificationLevel = 0,
    required this.userEmail,
    required this.userPhone,
    required this.requestedDate,
    this.requestedEndDate,
    required this.numberOfGuests,
    required this.eventType,
    this.specialRequests,
    required this.totalAmount,
    this.status = 'pending',
    required this.requestedAt,
    this.hostRespondedAt,
    this.hostResponseMessage,
    this.paymentStatus = 'unpaid',
    this.paymentReceiptId,
    this.completedAt,
  });

  Map<String, dynamic> toMap() {
    final requestedDates =
        _inclusiveDateStrings(requestedDate, requestedEndDate);

    return {
      'hallId': hallId,
      'hallName': hallName,
      'hallImage': hallImage,
      'hostId': hostId,
      'hostName': hostName,
      'hostVerificationLevel': hostVerificationLevel,
      'userId': userId,
      'userName': userName,
      'userVerificationLevel': userVerificationLevel,
      'userEmail': userEmail,
      'userPhone': userPhone,
      'requestedDate': requestedDate,
      'requestedEndDate': requestedEndDate,
      'requestedDates': requestedDates,
      'numberOfGuests': numberOfGuests,
      'eventType': eventType,
      'specialRequests': specialRequests,
      'totalAmount': totalAmount,
      'status': status,
      'requestedAt': Timestamp.fromDate(requestedAt),
      'hostRespondedAt':
          hostRespondedAt != null ? Timestamp.fromDate(hostRespondedAt!) : null,
      'hostResponseMessage': hostResponseMessage,
      'paymentStatus': paymentStatus,
      'paymentReceiptId': paymentReceiptId,
      'completedAt':
          completedAt != null ? Timestamp.fromDate(completedAt!) : null,
    };
  }

  factory BookingRequest.fromMap(Map<String, dynamic> map, String requestId) {
    return BookingRequest(
      requestId: requestId,
      hallId: map['hallId'] ?? '',
      hallName: map['hallName'] ?? '',
      hallImage: map['hallImage'] ?? '',
      hostId: map['hostId'] ?? '',
      hostName: map['hostName'] ?? '',
      hostVerificationLevel:
          ((map['hostVerificationLevel'] as num?) ?? 0).toInt(),
      userId: map['userId'] ?? '',
      userName: map['userName'] ?? '',
      userVerificationLevel:
          ((map['userVerificationLevel'] as num?) ?? 0).toInt(),
      userEmail: map['userEmail'] ?? '',
      userPhone: map['userPhone'] ?? '',
      requestedDate: map['requestedDate'] ?? '',
      requestedEndDate: map['requestedEndDate'] as String?,
      numberOfGuests: map['numberOfGuests'] ?? 0,
      eventType: map['eventType'] ?? '',
      specialRequests: map['specialRequests'],
      totalAmount: (map['totalAmount'] ?? 0).toDouble(),
      status: map['status'] ?? 'pending',
      requestedAt:
          (map['requestedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      hostRespondedAt: (map['hostRespondedAt'] as Timestamp?)?.toDate(),
      hostResponseMessage: map['hostResponseMessage'],
      paymentStatus: map['paymentStatus'] ?? 'unpaid',
      paymentReceiptId: map['paymentReceiptId'],
      completedAt: (map['completedAt'] as Timestamp?)?.toDate(),
    );
  }

  BookingRequest copyWith({
    String? status,
    DateTime? hostRespondedAt,
    String? hostResponseMessage,
    String? paymentStatus,
    String? paymentReceiptId,
    DateTime? completedAt,
    String? requestedEndDate,
  }) {
    return BookingRequest(
      requestId: requestId,
      hallId: hallId,
      hallName: hallName,
      hallImage: hallImage,
      hostId: hostId,
      hostName: hostName,
      hostVerificationLevel: hostVerificationLevel,
      userId: userId,
      userName: userName,
      userVerificationLevel: userVerificationLevel,
      userEmail: userEmail,
      userPhone: userPhone,
      requestedDate: requestedDate,
      requestedEndDate: requestedEndDate ?? this.requestedEndDate,
      numberOfGuests: numberOfGuests,
      eventType: eventType,
      specialRequests: specialRequests,
      totalAmount: totalAmount,
      status: status ?? this.status,
      requestedAt: requestedAt,
      hostRespondedAt: hostRespondedAt ?? this.hostRespondedAt,
      hostResponseMessage: hostResponseMessage ?? this.hostResponseMessage,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      paymentReceiptId: paymentReceiptId ?? this.paymentReceiptId,
      completedAt: completedAt ?? this.completedAt,
    );
  }

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';
  bool get isCancelled => status == 'cancelled';
  bool get isCompleted => status == 'completed';

  bool get isPaymentPending => paymentStatus == 'pending_verification';
  bool get isPaid => paymentStatus == 'paid';

  /// Human-readable booking dates for UI (single day or range).
  String get requestedDateDisplay {
    final end = requestedEndDate;
    if (end == null || end.isEmpty || end == requestedDate) {
      return requestedDate;
    }
    return '$requestedDate – $end';
  }

  List<String> _inclusiveDateStrings(String start, String? end) {
    final DateTime startDate = DateTime.parse(start);
    final String endString = (end == null || end.isEmpty) ? start : end;
    final DateTime endDate = DateTime.parse(endString);

    final out = <String>[];
    for (var current = DateTime(startDate.year, startDate.month, startDate.day);
        !current.isAfter(DateTime(endDate.year, endDate.month, endDate.day));
        current = current.add(const Duration(days: 1))) {
      out.add(current.toIso8601String().split('T').first);
    }
    return out;
  }
}
