import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:eventbookingapp/models/user_role.dart';

/// Service for managing user roles
/// - Reads and updates role flags on user documents
/// - Provides helper queries for hosts
/// Role-Based Access Control (RBAC)
/// Manages user roles (User vs Host) primarily through Firebase Auth Custom Claims,
/// which are embedded directly into the authentication token. This ensures secure, 
/// server-enforced authorization that cannot be manipulated by the client.
class RoleService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Get user's role data
  Future<UserRoleData?> getUserRole(String userId) async {
    try {
      DocumentSnapshot doc =
          await _firestore.collection('users').doc(userId).get();

      if (!doc.exists) {
        debugPrint('[RoleService] User document not found for $userId');
        return null;
      }

      Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
      return UserRoleData.fromMap(data, userId);
    } catch (e) {
      debugPrint('[RoleService] Error getting user role: $e');
      return null;
    }
  }

  /// Check if user is a host
  Future<bool> isHost(String userId) async {
    UserRoleData? roleData = await getUserRole(userId);
    return roleData?.role == UserRole.host;
  }

  /// Assign host role to user via the `promoteToHost` Cloud Function.
  ///
  /// The function verifies automatedVerification.status == 'passed' and
  /// the HostApplications doc exists before promoting with Admin SDK.
  /// Firestore rules block clients from writing privilege fields directly.
  /// Secure Role Promotion
  /// Clients cannot grant themselves the 'Host' role. Instead, a secure
  /// Cloud Function (`promoteToHost`) is called to verify background checks and 
  /// application status before using the Firebase Admin SDK to attach the custom claim.
  Future<void> assignHostRole(String userId, String applicationId) async {
    try {
      final authUser = FirebaseAuth.instance.currentUser;
      if (authUser == null) {
        throw FirebaseFunctionsException(
          code: 'unauthenticated',
          message: 'Sign in required before host promotion.',
        );
      }

      await authUser.getIdToken(true);
      final callable =
          FirebaseFunctions.instance.httpsCallable('promoteToHost');
      dynamic result;
      try {
        result = await callable
            .call(<String, dynamic>{'applicationId': applicationId});
      } on FirebaseFunctionsException catch (e) {
        if (e.code != 'unauthenticated') rethrow;

        await authUser.reload();
        final refreshedUser = FirebaseAuth.instance.currentUser;
        if (refreshedUser == null) rethrow;
        await refreshedUser.getIdToken(true);
        result = await callable
            .call(<String, dynamic>{'applicationId': applicationId});
      }

      final data = result.data;
      if (data is! Map || data['ok'] != true) {
        throw Exception(
          'Server refused host promotion. Ensure verification passed.',
        );
      }

      // Force refresh the token to retrieve the new 'isHost' custom claim
      await authUser.getIdToken(true);

      debugPrint(
        '[RoleService] Host role assigned via Cloud Function for $userId',
      );
    } catch (e) {
      debugPrint('[RoleService] Error assigning host role: $e');
      rethrow;
    }
  }

  /// Revoke host role (suspend) — done by platform owner via Firebase Console.
  Future<void> revokeHostRole(String userId, String reason) async {
    try {
      await _firestore.collection('users').doc(userId).update({
        'role': UserRole.user.name,
        'isHost': false,
        'hostStatus': 'suspended',
      });

      debugPrint('[RoleService] Revoked host role from user $userId');

      // Log the action
      await _logAction(
        action: 'host_suspended',
        performedBy: 'admin', // Should be actual admin ID
        targetUser: userId,
        details: {'reason': reason},
      );
    } catch (e) {
      debugPrint('[RoleService] Error revoking host role: $e');
      rethrow;
    }
  }

  /// Activate suspended host — done by platform owner via Firebase Console.
  Future<void> activateHost(String userId) async {
    try {
      await _firestore.collection('users').doc(userId).update({
        'role': UserRole.host.name,
        'isHost': true,
        'hostStatus': 'approved',
      });

      debugPrint('[RoleService] Activated host $userId');
    } catch (e) {
      debugPrint('[RoleService] Error activating host: $e');
      rethrow;
    }
  }

  /// Update user's last login
  Future<void> updateLastLogin(String userId) async {
    try {
      await _firestore.collection('users').doc(userId).update({
        'lastLogin': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('[RoleService] Error updating last login: $e');
    }
  }

  /// Initialize role for new user
  Future<void> initializeUserRole(
      String userId, String name, String email) async {
    try {
      await _firestore.collection('users').doc(userId).set({
        'role': UserRole.user.name,
        'isHost': false,
        'hostStatus': null,
        'createdAt': FieldValue.serverTimestamp(),
        'lastLogin': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      debugPrint('[RoleService] Initialized role for new user $userId');
    } catch (e) {
      debugPrint('[RoleService] Error initializing user role: $e');
    }
  }

  /// Log system action
  Future<void> _logAction({
    required String action,
    required String performedBy,
    String? targetUser,
    Map<String, dynamic>? details,
  }) async {
    try {
      await _firestore.collection('SystemLogs').add({
        'action': action,
        'performedBy': performedBy,
        'targetUser': targetUser,
        'details': details,
        'timestamp': FieldValue.serverTimestamp(),
        'severity': 'info',
      });
    } catch (e) {
      debugPrint('[RoleService] Error logging action: $e');
    }
  }

  /// Get all approved hosts
  Stream<List<UserRoleData>> getAllHosts() {
    return _firestore
        .collection('users')
        .where('isHost', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => UserRoleData.fromMap(doc.data(), doc.id))
          .toList();
    });
  }

  /// Get all users by role
  Stream<List<UserRoleData>> getUsersByRole(UserRole role) {
    return _firestore
        .collection('users')
        .where('role', isEqualTo: role.name)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => UserRoleData.fromMap(doc.data(), doc.id))
          .toList();
    });
  }

  /// Switch user's active role to host (for users who have been approved as hosts)
  Future<void> switchToHostRole(String userId) async {
    try {
      final roleData = await getUserRole(userId);
      if (roleData == null ||
          roleData.isHost != true ||
          roleData.hostStatus != 'approved') {
        throw Exception('User is not approved as a host');
      }

      await _firestore.collection('users').doc(userId).update({
        'role': UserRole.host.name,
      });

      debugPrint('[RoleService] Switched to host mode for $userId');
    } catch (e) {
      debugPrint('[RoleService] Error switching to host: $e');
      rethrow;
    }
  }

  /// Switch host's active role back to user
  Future<void> switchToUserRole(String userId) async {
    try {
      await _firestore.collection('users').doc(userId).update({
        'role': UserRole.user.name,
      });

      debugPrint('[RoleService] Switched to user mode for $userId');
    } catch (e) {
      debugPrint('[RoleService] Error switching to user: $e');
      rethrow;
    }
  }
}
