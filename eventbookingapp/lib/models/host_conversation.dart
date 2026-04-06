import 'package:cloud_firestore/cloud_firestore.dart';

/// One thread between a guest and a host about a specific hall (inquiry / Airbnb-style messaging).
class HostConversationSummary {
  HostConversationSummary({
    required this.id,
    required this.hallId,
    required this.hallName,
    required this.hostId,
    required this.hostName,
    required this.guestName,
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
  final String hostName;
  /// Denormalized for host inbox list.
  final String guestName;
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
      hostName: m['hostName']?.toString() ?? 'Host',
      guestName: m['guestName']?.toString() ?? 'Guest',
        hostVerificationLevel: ((m['hostVerificationLevel'] as num?) ?? 0).toInt(),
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
  });

  final String id;
  final String senderId;
  final String text;
  final DateTime? createdAt;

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
    );
  }
}
