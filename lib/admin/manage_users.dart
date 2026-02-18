import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/services/role_service.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

class ManageUsers extends StatefulWidget {
  const ManageUsers({Key? key}) : super(key: key);

  @override
  State<ManageUsers> createState() => _ManageUsersState();
}

class _ManageUsersState extends State<ManageUsers> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final RoleService _roleService = RoleService();
  String _filterRole = 'all';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Users'),
        backgroundColor: AppColors.primary,
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              setState(() {
                _filterRole = value;
              });
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'all', child: Text('All Users')),
              const PopupMenuItem(value: 'user', child: Text('Users Only')),
              const PopupMenuItem(value: 'host', child: Text('Hosts Only')),
            ],
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _firestore.collection('users').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(child: Text('No users found'));
          }

          List<DocumentSnapshot> users = snapshot.data!.docs;

          // Filter by role
          if (_filterRole != 'all') {
            users = users.where((doc) {
              Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
              return data['role'] == _filterRole;
            }).toList();
          }

          return ListView.builder(
            padding: const EdgeInsets.all(15),
            itemCount: users.length,
            itemBuilder: (context, index) {
              return _buildUserCard(
                  users[index].id, users[index].data() as Map<String, dynamic>);
            },
          );
        },
      ),
    );
  }

  Widget _buildUserCard(String userId, Map<String, dynamic> data) {
    String role = data['role'] ?? 'user';
    bool isHost = data['isHost'] ?? false;
    String hostStatus = data['hostStatus'] ?? '';

    Color roleColor = role == 'admin'
        ? Colors.red
        : isHost
            ? Colors.green
            : Colors.blue;

    return Card(
      margin: const EdgeInsets.only(bottom: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      elevation: 2,
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: CircleAvatar(
          radius: 30,
          backgroundImage:
              data['Image'] != null ? NetworkImage(data['Image']) : null,
          backgroundColor: roleColor.withValues(alpha: 0.2),
          child: data['Image'] == null
              ? Icon(Icons.person, color: roleColor)
              : null,
        ),
        title: Text(
          data['Name'] ?? 'Unknown',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: roleColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    role.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: roleColor,
                    ),
                  ),
                ),
                if (isHost) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: _getHostStatusColor(hostStatus)
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      hostStatus.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _getHostStatusColor(hostStatus),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        trailing: role != 'admin'
            ? PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'suspend_host') {
                    _suspendHost(userId, data['Name'] ?? 'User');
                  } else if (value == 'activate_host') {
                    _activateHost(userId);
                  }
                },
                itemBuilder: (context) {
                  List<PopupMenuEntry<String>> items = [];
                  if (isHost && hostStatus == 'approved') {
                    items.add(const PopupMenuItem(
                      value: 'suspend_host',
                      child: Text('Suspend Host'),
                    ));
                  } else if (isHost && hostStatus == 'suspended') {
                    items.add(const PopupMenuItem(
                      value: 'activate_host',
                      child: Text('Activate Host'),
                    ));
                  }
                  return items;
                },
              )
            : null,
      ),
    );
  }

  Color _getHostStatusColor(String status) {
    switch (status) {
      case 'approved':
        return Colors.green;
      case 'suspended':
        return Colors.red;
      case 'pending':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  Future<void> _suspendHost(String userId, String userName) async {
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Suspend Host'),
        content: Text('Are you sure you want to suspend $userName as a host?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Suspend', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _roleService.revokeHostRole(userId, 'Suspended by admin');

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Host suspended'),
              backgroundColor: Colors.orange,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  Future<void> _activateHost(String userId) async {
    try {
      await _roleService.activateHost(userId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Host activated'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }
}
