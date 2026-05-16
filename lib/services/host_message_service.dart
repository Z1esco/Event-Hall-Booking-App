import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/models/host_conversation.dart';
import 'package:flutter/foundation.dart';

/// Guest ↔ host inquiries per hall. Collection: `HostConversations`.
class HostMessageService {
  HostMessageService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  static const String _collection = 'HostConversations';

  Future<int> _getUserVerificationLevel(String userId) async {
    try {
      final doc = await _db.collection('users').doc(userId).get();
      final data = doc.data();
      final raw = data?['verificationLevel'];
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      return 0;
    } catch (_) {
      return 0;
    }
  }

  String conversationId(String guestId, String hostId, String hallId) {
    return '${guestId}__${hostId}__$hallId';
  }

  /// Creates the conversation doc if missing; returns conversation id.
  Future<String> ensureConversation({
    required String guestId,
    required String guestName,
    String guestImageUrl = '',
    required String hostId,
    required String hallId,
    required String hallName,
    required String hostName,
    String hostImageUrl = '',
  }) async {
    if (guestId.isEmpty || hostId.isEmpty || hallId.isEmpty) {
      throw ArgumentError('guestId, hostId, and hallId are required');
    }
    if (guestId == hostId) {
      throw ArgumentError('Cannot message yourself');
    }

    final id = conversationId(guestId, hostId, hallId);
    final ref = _db.collection(_collection).doc(id);
    final levels = await Future.wait<int>([
      _getUserVerificationLevel(guestId),
      _getUserVerificationLevel(hostId),
    ]);
    final int guestVerificationLevel = levels[0];
    final int hostVerificationLevel = levels[1];

    try {
      await ref.update({
        'guestId': guestId,
        'hostId': hostId,
        'hallId': hallId,
        'hallName': hallName,
        'hostName': hostName,
        'hostImageUrl': hostImageUrl,
        'guestName': guestName,
        'guestImageUrl': guestImageUrl,
        'guestVerificationLevel': guestVerificationLevel,
        'hostVerificationLevel': hostVerificationLevel,
      });
    } on FirebaseException catch (e) {
      // First contact path: doc doesn't exist yet, so create it.
      if (e.code != 'not-found') rethrow;
      await ref.set({
        'guestId': guestId,
        'guestName': guestName,
        'guestVerificationLevel': guestVerificationLevel,
        'hostId': hostId,
        'hallId': hallId,
        'hallName': hallName,
        'hostName': hostName,
        'hostImageUrl': hostImageUrl,
        'hostVerificationLevel': hostVerificationLevel,
        'guestImageUrl': guestImageUrl,
        'lastMessage': '',
        'lastMessageAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    return id;
  }

  Future<void> sendMessage({
    required String conversationId,
    required String senderId,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final batch = _db.batch();
    final convRef = _db.collection(_collection).doc(conversationId);
    final msgRef = convRef.collection('messages').doc();

    batch.set(msgRef, {
      'senderId': senderId,
      'text': trimmed,
      'createdAt': FieldValue.serverTimestamp(),
    });

    batch.update(convRef, {
      'lastMessage': trimmed,
      'lastMessageAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  Future<void> deleteConversation(String conversationId) async {
    final convRef = _db.collection(_collection).doc(conversationId);
    final messagesSnap = await convRef.collection('messages').get();

    var batch = _db.batch();
    var opCount = 0;
    for (final doc in messagesSnap.docs) {
      batch.delete(doc.reference);
      opCount++;

      if (opCount >= 450) {
        await batch.commit();
        batch = _db.batch();
        opCount = 0;
      }
    }

    batch.delete(convRef);
    await batch.commit();
  }

  Future<String> sendBookingRequestMessage({
    required String requestId,
    required String guestId,
    required String guestName,
    String guestImageUrl = '',
    required String hostId,
    required String hostName,
    String hostImageUrl = '',
    required String hallId,
    required String hallName,
    required String hallImage,
    required String requestedDate,
    String? requestedEndDate,
    required double totalAmount,
    String? comment,
  }) async {
    final conversationId = await ensureConversation(
      guestId: guestId,
      guestName: guestName,
      guestImageUrl: guestImageUrl,
      hostId: hostId,
      hallId: hallId,
      hallName: hallName,
      hostName: hostName,
      hostImageUrl: hostImageUrl,
    );

    final trimmedComment = comment?.trim() ?? '';
    final messageText = trimmedComment.isEmpty
        ? 'I have requested to book this hall.'
        : 'I have requested to book this hall.\n\nComment: $trimmedComment';

    final batch = _db.batch();
    final convRef = _db.collection(_collection).doc(conversationId);
    final msgRef = convRef.collection('messages').doc();

    batch.set(msgRef, {
      'senderId': guestId,
      'text': messageText,
      'type': 'booking_request',
      'bookingStatus': 'pending',
      'hallId': hallId,
      'hallName': hallName,
      'hallImage': hallImage,
      'bookingRequestId': requestId,
      'requestedDate': requestedDate,
      'requestedEndDate': requestedEndDate,
      'totalAmount': totalAmount,
      'createdAt': FieldValue.serverTimestamp(),
    });

    batch.set(
        convRef,
        {
          'lastMessage': 'Booking request for $hallName',
          'lastMessageAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'guestArchived': false,
        },
        SetOptions(merge: true));

    await batch.commit();
    return conversationId;
  }

  /// Conversations where the current user is the guest (renter).
  Stream<List<HostConversationSummary>> guestConversationsStream(
      String guestId) {
    return _db
        .collection(_collection)
        .where('guestId', isEqualTo: guestId)
        .snapshots()
        .map((snap) {
      final list = snap.docs.map(HostConversationSummary.fromDoc).toList();
      list.sort((a, b) {
        final ta = a.lastMessageAt;
        final tb = b.lastMessageAt;
        if (ta == null && tb == null) return 0;
        if (ta == null) return 1;
        if (tb == null) return -1;
        return tb.compareTo(ta);
      });
      return list;
    });
  }

  /// Conversations where the current user is the host.
  Stream<List<HostConversationSummary>> hostInboxStream(String hostId) {
    return _db
        .collection(_collection)
        .where('hostId', isEqualTo: hostId)
        .snapshots()
        .map((snap) {
      final list = snap.docs.map(HostConversationSummary.fromDoc).toList();
      list.sort((a, b) {
        final ta = a.lastMessageAt;
        final tb = b.lastMessageAt;
        if (ta == null && tb == null) return 0;
        if (ta == null) return 1;
        if (tb == null) return -1;
        return tb.compareTo(ta);
      });
      return list;
    });
  }

  Stream<List<HostChatMessage>> messagesStream(String conversationId) {
    return _db
        .collection(_collection)
        .doc(conversationId)
        .collection('messages')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snap) => snap.docs.map(HostChatMessage.fromDoc).toList())
        .handleError((e, st) {
      debugPrint('[HostMessageService] messagesStream error: $e');
    });
  }

  Stream<HostConversationSummary?> conversationSummaryStream(
    String conversationId,
  ) {
    return _db
        .collection(_collection)
        .doc(conversationId)
        .snapshots()
        .map((snap) {
      if (!snap.exists) return null;
      return HostConversationSummary.fromDoc(snap);
    });
  }

  Future<void> setGuestArchived(String conversationId, bool archived) async {
    await _db.collection(_collection).doc(conversationId).set(
      {'guestArchived': archived},
      SetOptions(merge: true),
    );
  }

  Future<void> setHostArchived(String conversationId, bool archived) async {
    await _db.collection(_collection).doc(conversationId).set(
      {'hostArchived': archived},
      SetOptions(merge: true),
    );
  }
}
