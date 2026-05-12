import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class UserDisplay {
  /// Returns the preferred username for a given uid, or null if not available.
  static Future<String?> preferredUsernameForUid(String uid) async {
    try {
      final doc =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final data = doc.data();
      if (data == null) return null;
      final username = (data['Username'] ?? data['username'])?.toString();
      if (username != null && username.isNotEmpty) return username;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Returns the preferred username for the currently signed-in user.
  static Future<String?> preferredUsernameForCurrentUser() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return preferredUsernameForUid(uid);
  }
}
