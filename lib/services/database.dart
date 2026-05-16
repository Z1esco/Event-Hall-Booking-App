import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:eventbookingapp/services/system_log_service.dart';

class DatabaseMethods {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final SystemLogService _logService = SystemLogService();

  // Creates or merges user details into the 'users' collection in Firestore.
  // SetOptions(merge: true) ensures we don't overwrite existing fields if they already exist.
  Future<void> addUserDetail(
      Map<String, dynamic> userInfoMap, String id) async {
    try {
      await _firestore
          .collection('users')
          .doc(id)
          .set(userInfoMap, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Error adding user detail: $e');
      rethrow;
    }
  }

  Future<void> updateUserProfile(
      String userId, Map<String, dynamic> userInfoMap) async {
    try {
      await _firestore.collection('users').doc(userId).update(userInfoMap);
    } catch (e) {
      debugPrint('Error updating user profile in Firestore: $e');
      rethrow;
    }
  }

  Future<DocumentSnapshot?> getUserInfo(String userId) async {
    try {
      DocumentSnapshot documentSnapshot =
          await _firestore.collection('users').doc(userId).get();
      if (documentSnapshot.exists) {
        return documentSnapshot;
      } else {
        debugPrint('User document does not exist for ID: $userId');
        return null;
      }
    } catch (e) {
      debugPrint('Error getting user info from Firestore: $e');
      return null;
    }
  }

  Future<void> addHall(Map<String, dynamic> hallInfoMap, String hallId) async {
    try {
      await _firestore.collection('HallList').doc(hallId).set(hallInfoMap);
      
      await _logService.logAction(
        category: LogCategory.hall,
        action: 'hall_added',
        performedBy: (hallInfoMap['ownerId'] ?? 'unknown').toString(),
        details: {'hallId': hallId},
      );
    } catch (e) {
      debugPrint('Error adding hall: $e');
      rethrow;
    }
  }

  // Returns a real-time stream of all available halls from the database.
  // This is used to populate the main home screen list dynamically.
  Stream<QuerySnapshot<Map<String, dynamic>>> getallHalls() {
    try {
      // Only return halls that are active (visible to public listings)
      return _firestore
          .collection('HallList')
          .where('isActive', isEqualTo: true)
          .snapshots();
    } catch (e) {
      debugPrint('Error getting all halls stream: $e');
      return Stream.error(
          FirebaseException(plugin: 'Firestore', message: e.toString()));
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getHallCategories(
      String category) {
    try {
      // Only include active halls in category listings
      return _firestore
          .collection('HallList')
          .where('category', isEqualTo: category)
          .where('isActive', isEqualTo: true)
          .snapshots();
    } catch (e) {
      debugPrint('Error getting hall categories: $e');
      return Stream.error(
          FirebaseException(plugin: 'Firestore', message: e.toString()));
    }
  }

  /// Searches halls by matching keywords using Firestore's array-contains.
  /// The query is split into individual words and matched against the
  /// 'keywords' field stored on each hall document.
  Future<QuerySnapshot<Map<String, dynamic>>> searchHalls(String query) async {
    try {
      if (query.trim().isEmpty) {
        return _firestore
            .collection('HallList')
            .where('isActive', isEqualTo: true)
            .get();
      }

      // Split query into individual lowercase keywords
      final words = query
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();

      if (words.isEmpty) {
        return _firestore
            .collection('HallList')
            .where('isActive', isEqualTo: true)
            .get();
      }

      // Use the first keyword with array-contains (Firestore limitation:
      // array-contains matches a single value). This is a significant
      // improvement over the old single-letter prefix search.
      return _firestore
          .collection('HallList')
          .where('keywords', arrayContains: words.first)
          .where('isActive', isEqualTo: true)
          .get();
    } catch (e) {
      debugPrint('Error searching halls: $e');
      rethrow;
    }
  }

  Future<void> addUserBooking(
      Map<String, dynamic> bookingInfoMap, String userId) async {
    try {
      Map<String, dynamic> updatedBookingInfoMap = Map.from(bookingInfoMap);
      updatedBookingInfoMap['BookingTimestamp'] = FieldValue.serverTimestamp();

      await _firestore
          .collection('users')
          .doc(userId)
          .collection('Booking')
          .add(updatedBookingInfoMap);
    } catch (e) {
      debugPrint('Error adding user booking: $e');
      rethrow;
    }
  }

  // Transaction-based booking to prevent double bookings.
  // If two users try to book the same hall on the same date exactly at the same time,
  // the transaction will lock the document, process the first request, and reject the second.
  // Returns a map with 'success' (bool) and 'message' (String).
  Future<Map<String, dynamic>> addUserBookingWithTransaction(
      Map<String, dynamic> bookingInfoMap,
      String userId,
      String hallId,
      String selectedDate) async {
    try {
      // Reference to the hall document
      DocumentReference hallRef = _firestore.collection('HallList').doc(hallId);

      // Use transaction to prevent race conditions
      return await _firestore
          .runTransaction<Map<String, dynamic>>((transaction) async {
        DocumentSnapshot hallSnapshot = await transaction.get(hallRef);

        if (!hallSnapshot.exists) {
          throw Exception('Hall not found');
        }

        // Get existing bookings for this hall
        Map<String, dynamic> hallData =
            hallSnapshot.data() as Map<String, dynamic>;
        List<dynamic> bookedDates = hallData['bookedDates'] ?? [];

        // Check if the date is already booked
        if (bookedDates.contains(selectedDate)) {
          return {
            'success': false,
            'message':
                'This hall is already booked for the selected date. Please choose another date.'
          };
        }

        // Add timestamp to booking
        Map<String, dynamic> updatedBookingInfoMap = Map.from(bookingInfoMap);
        updatedBookingInfoMap['BookingTimestamp'] =
            FieldValue.serverTimestamp();
        updatedBookingInfoMap['BookingStatus'] = 'confirmed';
        updatedBookingInfoMap['BookedDate'] = selectedDate;

        // Add booking to user's collection
        DocumentReference bookingRef = _firestore
            .collection('users')
            .doc(userId)
            .collection('Booking')
            .doc(); // Auto-generate ID

        transaction.set(bookingRef, updatedBookingInfoMap);

        // Update hall's booked dates
        List<dynamic> updatedBookedDates = List.from(bookedDates)
          ..add(selectedDate);
        transaction.update(hallRef, {'bookedDates': updatedBookedDates});

        debugPrint(
            'Transaction completed: Booked $hallId for $selectedDate by user $userId');

        return {
          'success': true,
          'bookingId': bookingRef.id,
          'message': 'Booking confirmed successfully!'
        };
      });
    } catch (e) {
      debugPrint('Error adding user booking with transaction: $e');
      if (e.toString().contains('already booked')) {
        return {
          'success': false,
          'message':
              'Sorry, this hall is already booked for the selected date. Please choose another date.'
        };
      }
      return {'success': false, 'message': 'Booking failed: ${e.toString()}'};
    }
  }

  /// Check hall availability for a specific date
  Future<bool> checkHallAvailability(String hallId, String date) async {
    try {
      DocumentSnapshot hallDoc =
          await _firestore.collection('HallList').doc(hallId).get();

      if (!hallDoc.exists) {
        debugPrint('Hall $hallId does not exist');
        return false;
      }

      Map<String, dynamic> hallData = hallDoc.data() as Map<String, dynamic>;
      List<dynamic> bookedDates = hallData['bookedDates'] ?? [];

      bool isAvailable = !bookedDates.contains(date);
      debugPrint(
          "Hall $hallId availability for $date: ${isAvailable ? 'available' : 'booked'}");
      return isAvailable;
    } catch (e) {
      debugPrint('Error checking hall availability: $e');
      return false;
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getUserBookings(String userId) {
    try {
      return _firestore
          .collection('users')
          .doc(userId)
          .collection('Booking')
          .orderBy('BookingTimestamp', descending: true)
          .snapshots();
    } catch (e) {
      debugPrint('Error getting user bookings stream: $e');
      return Stream.error(FirebaseException(
          plugin: 'Firestore',
          code: 'get-user-bookings-failed',
          message: e.toString()));
    }
  }

  Future<void> deleteUserBooking(String userId, String bookingId) async {
    try {
      await _firestore
          .collection('users')
          .doc(userId)
          .collection('Booking')
          .doc(bookingId)
          .delete();
    } catch (e) {
      debugPrint('Error deleting user booking: $e');
      rethrow;
    }
  }

  Future<void> addBookingToAdminOverview(
      Map<String, dynamic> bookingInfoMap) async {
    try {
      await _firestore.collection('AdminBookings').add(bookingInfoMap);
    } catch (e) {
      debugPrint('Error adding booking to admin overview: $e');
      rethrow;
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getAllAdminBookings() {
    try {
      return _firestore.collection('AdminBookings').snapshots();
    } catch (e) {
      debugPrint('Error getting all admin bookings stream: $e');
      return Stream.error(
          FirebaseException(plugin: 'Firestore', message: e.toString()));
    }
  }
}
