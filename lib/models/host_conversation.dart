import 'package:cloud_firestore/cloud_firestore.dart';

/// One thread between a guest and a host about a specific hall (inquiry / Airbnb-style messaging).
class HostConversationSummary {
  HostConversationSummary({
    required this.id,
    required this.hallId,
    required this.hallName,
    required this.hostId,
    required this.guestId,
    required this.hostName,
    this.hostImageUrl = '',
    required this.guestName,
    this.guestImageUrl = '',
    required this.lastMessage,
    required this.lastMessageAt,
    this.hostVerificationLevel = 0,
    this.guestVerificationLevel = 0,
    this.guestArchived = false,
    this.hostArchived = false,
  });

  final String id;
  final String hallId;
  final String hallName;
  final String hostId;
  final String guestId;
  final String hostName;
  final String hostImageUrl;

  /// Denormalized for host inbox list.
  final String guestName;
  final String guestImageUrl;
  final int hostVerificationLevel;
  final int guestVerificationLevel;
  final String lastMessage;
  final DateTime? lastMessageAt;

  /// Hidden from guest inbox until unarchived.
  final bool guestArchived;

  /// Hidden from host inbox until unarchived.
  final bool hostArchived;

  factory HostConversationSummary.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final m = doc.data() ?? {};
    final ts = m['lastMessageAt'];
    DateTime? at;
    if (ts is Timestamp) at = ts.toDate();
    return HostConversationSummary(
      id: doc.id,
      hallId: m['hallId']?.toString() ?? '',
      hallName: m['hallName']?.toString() ?? 'Hall',
      hostId: m['hostId']?.toString() ?? '',
      guestId: m['guestId']?.toString() ?? '',
      hostName: m['hostName']?.toString() ?? 'Host',
      hostImageUrl: m['hostImageUrl']?.toString() ?? '',
      guestName: m['guestName']?.toString() ?? 'Guest',
      guestImageUrl: m['guestImageUrl']?.toString() ?? '',
      hostVerificationLevel:
          ((m['hostVerificationLevel'] as num?) ?? 0).toInt(),
      guestVerificationLevel:
          ((m['guestVerificationLevel'] as num?) ?? 0).toInt(),
      lastMessage: m['lastMessage']?.toString() ?? '',
      lastMessageAt: at,
      guestArchived: m['guestArchived'] == true,
      hostArchived: m['hostArchived'] == true,
    );
  }
}

class HostChatMessage {
  HostChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.createdAt,
    this.type = 'text',
    this.bookingStatus,
    this.hallId,
    this.hallName,
    this.hallImage,
    this.requestedDate,
    this.requestedEndDate,
    this.totalAmount,
    this.reason,
    this.bookingRequestId,
    this.verificationId,
    this.paymentMethod,
    this.bankName,
  });

  final String id;
  final String senderId;
  final String text;
  final DateTime? createdAt;
  final String type;
  final String? bookingStatus;
  final String? hallId;
  final String? hallName;
  final String? hallImage;
  final String? requestedDate;
  final String? requestedEndDate;
  final double? totalAmount;
  final String? reason;
  final String? bookingRequestId;
  final String? verificationId;
  final String? paymentMethod;
  final String? bankName;

  factory HostChatMessage.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final m = doc.data() ?? {};
    final ts = m['createdAt'];
    DateTime? at;
    if (ts is Timestamp) at = ts.toDate();
    return HostChatMessage(
      id: doc.id,
      senderId: m['senderId']?.toString() ?? '',
      text: m['text']?.toString() ?? '',
      createdAt: at,
      type: m['type']?.toString() ?? 'text',
      bookingStatus: m['bookingStatus']?.toString(),
      hallId: m['hallId']?.toString(),
      hallName: m['hallName']?.toString(),
      hallImage: m['hallImage']?.toString(),
      requestedDate: m['requestedDate']?.toString(),
      requestedEndDate: m['requestedEndDate']?.toString(),
      totalAmount: (m['totalAmount'] as num?)?.toDouble(),
      reason: m['reason']?.toString(),
      bookingRequestId: m['bookingRequestId']?.toString(),
      verificationId: m['verificationId']?.toString(),
      paymentMethod: m['paymentMethod']?.toString(),
      bankName: m['bankName']?.toString(),
    );
  }
}
