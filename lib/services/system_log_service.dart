import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:eventbookingapp/services/masking_service.dart';

enum LogCategory { auth, hall, booking, host, payment, system }

class SystemLogService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static const int _recentEventsLimit = 50;

  /// Logs an event under SystemLogs/{category}/events/{eventId} and
  /// keeps a compact recent-events array on SystemLogs/{category}.
  Future<void> logAction({
    required LogCategory category,
    required String action,
    required String performedBy,
    Map<String, dynamic>? details,
  }) async {
    try {
      // Create a masked copy of details for security/privacy
      Map<String, dynamic>? maskedDetails;
      if (details != null) {
        maskedDetails = _maskMapPii(Map<String, dynamic>.from(details));
      }

      final String categoryName = category.name;
      final Timestamp now = Timestamp.now();
      final categoryRef = _firestore.collection('SystemLogs').doc(categoryName);
      final eventRef = categoryRef.collection('events').doc();

      final Map<String, dynamic> summaryEvent = {
        'eventId': eventRef.id,
        'action': action,
        'performedBy': performedBy,
        'details': maskedDetails,
        'loggedAt': now,
      };

      await _firestore.runTransaction((transaction) async {
        final categorySnapshot = await transaction.get(categoryRef);
        final List<Map<String, dynamic>> recentEvents =
            ((categorySnapshot.data()?['recentEvents'] as List?) ?? const [])
                .whereType<Map>()
                .map(Map<String, dynamic>.from)
                .toList();

        recentEvents.add(summaryEvent);
        if (recentEvents.length > _recentEventsLimit) {
          recentEvents.removeRange(0, recentEvents.length - _recentEventsLimit);
        }

        transaction.set(
          categoryRef,
          {
            'category': categoryName,
            'lastAction': action,
            'lastPerformedBy': performedBy,
            'lastEventAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
            'totalEvents': FieldValue.increment(1),
            'recentEvents': recentEvents,
          },
          SetOptions(merge: true),
        );

        transaction.set(eventRef, {
          'eventId': eventRef.id,
          'category': categoryName,
          'action': action,
          'performedBy': performedBy,
          'details': maskedDetails,
          'timestamp': FieldValue.serverTimestamp(),
          'loggedAt': now,
          'severity': 'info',
        });
      });
    } catch (e) {
      debugPrint('[SystemLogService] Error logging action: $e');
    }
  }

  /// Recursively masks email and phone fields in a map
  Map<String, dynamic> _maskMapPii(Map<String, dynamic> map) {
    map.forEach((key, value) {
      if (value is Map<String, dynamic>) {
        _maskMapPii(value);
      } else if (value is String) {
        final lowerKey = key.toLowerCase();
        if (lowerKey.contains('email')) {
          map[key] = MaskingService.maskEmail(value);
        } else if (lowerKey.contains('phone')) {
          map[key] = MaskingService.maskPhone(value);
        } else if (lowerKey.contains('name') && lowerKey != 'hallname') {
          map[key] = MaskingService.maskName(value);
        }
      }
    });
    return map;
  }
}
