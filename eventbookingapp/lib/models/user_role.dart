import 'package:cloud_firestore/cloud_firestore.dart';

/// User roles in the system
enum UserRole {
  user,
  host,
  admin;

  String get displayName {
    switch (this) {
      case UserRole.user:
        return 'User';
      case UserRole.host:
        return 'Host';
      case UserRole.admin:
        return 'Admin';
    }
  }

  static UserRole fromString(String role) {
    return UserRole.values.firstWhere(
      (e) => e.name == role.toLowerCase(),
      orElse: () => UserRole.user,
    );
  }
}

/// User role data model
class UserRoleData {
  final String userId;
  final UserRole role;
  final bool isHost;
  final String? hostApplicationId;
  final String? hostStatus; // pending, approved, rejected, suspended
  final DateTime? hostApprovedAt;
  final DateTime createdAt;
  final DateTime lastLogin;

  UserRoleData({
    required this.userId,
    required this.role,
    this.isHost = false,
    this.hostApplicationId,
    this.hostStatus,
    this.hostApprovedAt,
    required this.createdAt,
    required this.lastLogin,
  });

  Map<String, dynamic> toMap() {
    return {
      'role': role.name,
      'isHost': isHost,
      'hostApplicationId': hostApplicationId,
      'hostStatus': hostStatus,
      'hostApprovedAt':
          hostApprovedAt != null ? Timestamp.fromDate(hostApprovedAt!) : null,
      'createdAt': Timestamp.fromDate(createdAt),
      'lastLogin': Timestamp.fromDate(lastLogin),
    };
  }

  factory UserRoleData.fromMap(Map<String, dynamic> map, String userId) {
    return UserRoleData(
      userId: userId,
      role: UserRole.fromString(map['role'] ?? 'user'),
      isHost: map['isHost'] ?? false,
      hostApplicationId: map['hostApplicationId'],
      hostStatus: map['hostStatus'],
      hostApprovedAt: map['hostApprovedAt']?.toDate(),
      createdAt: map['createdAt']?.toDate() ?? DateTime.now(),
      lastLogin: map['lastLogin']?.toDate() ?? DateTime.now(),
    );
  }

  UserRoleData copyWith({
    UserRole? role,
    bool? isHost,
    String? hostApplicationId,
    String? hostStatus,
    DateTime? hostApprovedAt,
    DateTime? lastLogin,
  }) {
    return UserRoleData(
      userId: userId,
      role: role ?? this.role,
      isHost: isHost ?? this.isHost,
      hostApplicationId: hostApplicationId ?? this.hostApplicationId,
      hostStatus: hostStatus ?? this.hostStatus,
      hostApprovedAt: hostApprovedAt ?? this.hostApprovedAt,
      createdAt: createdAt,
      lastLogin: lastLogin ?? this.lastLogin,
    );
  }
}
