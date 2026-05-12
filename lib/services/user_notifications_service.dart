import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:flutter/material.dart';

class UserNotificationItem {
  UserNotificationItem({
    required this.id,
    required this.title,
    required this.message,
    required this.icon,
    required this.iconColor,
    required this.timestamp,
  });

  final String id;
  final String title;
  final String message;
  final IconData icon;
  final Color iconColor;
  final DateTime timestamp;
}

class UserNotificationsService {
  UserNotificationsService({
    FirebaseFirestore? firestore,
    SharedpreferenceHelper? prefs,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _prefs = prefs ?? SharedpreferenceHelper();

  final FirebaseFirestore _firestore;
  final SharedpreferenceHelper _prefs;

  Stream<List<UserNotificationItem>> notificationsStream(String uid) {
    final bookingStream = _firestore
        .collection('BookingRequests')
        .where('userId', isEqualTo: uid)
        .snapshots();

    final hostAppStream = _firestore
        .collection('HostApplications')
        .where('userId', isEqualTo: uid)
        .snapshots();

    late final StreamController<List<UserNotificationItem>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? bookingSub;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? hostSub;

    List<QueryDocumentSnapshot<Map<String, dynamic>>> bookingDocs =
        const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    List<QueryDocumentSnapshot<Map<String, dynamic>>> hostDocs =
        const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    var hasBookingData = false;
    var hasHostData = false;

    void emitIfReady() {
      if (!hasBookingData || !hasHostData || controller.isClosed) return;
      controller.add(buildNotifications(bookingDocs, hostDocs));
    }

    controller = StreamController<List<UserNotificationItem>>.broadcast(
      onListen: () {
        bookingSub = bookingStream.listen(
          (snapshot) {
            bookingDocs = snapshot.docs;
            hasBookingData = true;
            emitIfReady();
          },
          onError: controller.addError,
        );

        hostSub = hostAppStream.listen(
          (snapshot) {
            hostDocs = snapshot.docs;
            hasHostData = true;
            emitIfReady();
          },
          onError: controller.addError,
        );
      },
      onCancel: () async {
        await bookingSub?.cancel();
        await hostSub?.cancel();
      },
    );

    return controller.stream;
  }

  Stream<int> unreadCountStream(String uid) {
    return notificationsStream(uid).asyncMap((items) async {
      final readIds = await _prefs.getReadNotificationIds(uid);
      return items.where((item) => !readIds.contains(item.id)).length;
    });
  }

  Future<Set<String>> getReadNotificationIds(String uid) {
    return _prefs.getReadNotificationIds(uid);
  }

  Future<void> markAsRead(String uid, String notificationId) async {
    await _prefs.markNotificationRead(uid, notificationId);
  }

  Future<void> markAllAsRead(String uid, Iterable<String> ids) async {
    await _prefs.markAllNotificationsRead(uid, ids);
  }

  List<UserNotificationItem> buildNotifications(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> bookingDocs,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> hostDocs,
  ) {
    final items = <UserNotificationItem>[];

    for (final doc in bookingDocs) {
      final data = doc.data();
      final hallName = (data['hallName'] ?? 'your booking').toString();
      final status = (data['status'] ?? '').toString();
      final response = (data['hostResponseMessage'] ?? '').toString();
      final paymentStatus = (data['paymentStatus'] ?? '').toString();

      final respondedAt = (data['hostRespondedAt'] as Timestamp?)?.toDate();
      final completedAt = (data['completedAt'] as Timestamp?)?.toDate();
      final requestedAt = (data['requestedAt'] as Timestamp?)?.toDate();

      if (status == 'approved') {
        items.add(
          UserNotificationItem(
            id: 'booking:${doc.id}:status:approved',
            title: 'Booking Approved',
            message: response.isEmpty
                ? 'Your booking for $hallName was approved.'
                : response,
            icon: Icons.check_circle_outline,
            iconColor: const Color(0xFF1E8E3E),
            timestamp: respondedAt ?? requestedAt ?? DateTime.now(),
          ),
        );
      } else if (status == 'rejected') {
        items.add(
          UserNotificationItem(
            id: 'booking:${doc.id}:status:rejected',
            title: 'Booking Rejected',
            message: response.isEmpty
                ? 'Your booking for $hallName was rejected.'
                : response,
            icon: Icons.cancel_outlined,
            iconColor: const Color(0xFFC62828),
            timestamp: respondedAt ?? requestedAt ?? DateTime.now(),
          ),
        );
      } else if (status == 'completed') {
        items.add(
          UserNotificationItem(
            id: 'booking:${doc.id}:status:completed',
            title: 'Booking Completed',
            message: 'Your booking for $hallName is marked complete.',
            icon: Icons.task_alt,
            iconColor: const Color(0xFF1976D2),
            timestamp:
                completedAt ?? respondedAt ?? requestedAt ?? DateTime.now(),
          ),
        );
      }

      if (paymentStatus == 'paid') {
        items.add(
          UserNotificationItem(
            id: 'booking:${doc.id}:payment:paid',
            title: 'Payment Verified',
            message: 'Your payment for $hallName has been verified.',
            icon: Icons.payments_outlined,
            iconColor: const Color(0xFF6A1B9A),
            timestamp:
                completedAt ?? respondedAt ?? requestedAt ?? DateTime.now(),
          ),
        );
      }
    }

    for (final doc in hostDocs) {
      final data = doc.data();
      final status = (data['status'] ?? '').toString();
      final businessName =
          (data['businessName'] ?? 'your host application').toString();
      final reviewedAt = (data['reviewedAt'] as Timestamp?)?.toDate();
      final appliedAt = (data['appliedAt'] as Timestamp?)?.toDate();
      final rejectionReason = (data['rejectionReason'] ?? '').toString();

      if (status == 'approved') {
        items.add(
          UserNotificationItem(
            id: 'hostApp:${doc.id}:status:approved',
            title: 'Host Application Approved',
            message: 'Your host application for $businessName was approved.',
            icon: Icons.verified_outlined,
            iconColor: const Color(0xFF1E8E3E),
            timestamp: reviewedAt ?? appliedAt ?? DateTime.now(),
          ),
        );
      } else if (status == 'rejected') {
        items.add(
          UserNotificationItem(
            id: 'hostApp:${doc.id}:status:rejected',
            title: 'Host Application Rejected',
            message: rejectionReason.isEmpty
                ? 'Your host application for $businessName was rejected.'
                : rejectionReason,
            icon: Icons.gpp_bad_outlined,
            iconColor: const Color(0xFFC62828),
            timestamp: reviewedAt ?? appliedAt ?? DateTime.now(),
          ),
        );
      }
    }

    items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return items;
  }
}
