import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/system_log_service.dart';
import 'package:eventbookingapp/host/create_hall.dart';
import 'package:eventbookingapp/host/hall_bookings_details.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

class MyHalls extends StatefulWidget {
  const MyHalls({
    super.key,
    this.showBackButton = false,
  });

  final bool showBackButton;

  @override
  State<MyHalls> createState() => _MyHallsState();
}

class _MyHallsState extends State<MyHalls> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final SystemLogService _logService = SystemLogService();
  String? _hostId;

  @override
  void initState() {
    super.initState();
    _loadHostId();
  }

  Future<void> _loadHostId() async {
    _hostId = await SharedpreferenceHelper().getUserId();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
              child: Row(
                children: [
                  if (widget.showBackButton)
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                    ),
                  Text(
                    'My Halls',
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    iconSize: 22,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    tooltip: 'Create Hall',
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const CreateHall(),
                        ),
                      );
                    },
                    icon: Icon(
                      Icons.add,
                      color: colorScheme.onSurfaceVariant,
                      size: 22,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _hostId == null
                  ? Center(
                      child:
                          CircularProgressIndicator(color: colorScheme.primary),
                    )
                  : StreamBuilder<QuerySnapshot>(
                      stream: _firestore
                          .collection('HallList')
                          .where('ownerId', isEqualTo: _hostId)
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return Center(
                            child: CircularProgressIndicator(
                              color: colorScheme.primary,
                            ),
                          );
                        }

                        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                          return _buildEmptyState();
                        }

                        return ListView.builder(
                          padding: const EdgeInsets.fromLTRB(15, 8, 15, 24),
                          itemCount: snapshot.data!.docs.length,
                          itemBuilder: (context, index) {
                            DocumentSnapshot doc = snapshot.data!.docs[index];
                            Map<String, dynamic> data =
                                doc.data() as Map<String, dynamic>;
                            return _buildHallCard(doc.id, data);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.home_work_outlined,
              size: 100, color: Colors.grey.shade300),
          const SizedBox(height: 20),
          Text(
            'No halls yet',
            style: TextStyle(fontSize: 20, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 10),
          Text(
            'Create your first hall listing',
            style: TextStyle(fontSize: 16, color: Colors.grey.shade500),
          ),
          const SizedBox(height: 30),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const CreateHall()),
              );
            },
            icon: const Icon(Icons.add, color: Colors.white),
            label: const Text('Create Hall',
                style: TextStyle(color: Colors.white)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHallCard(String hallId, Map<String, dynamic> data) {
    bool isActive = data['isActive'] ?? true;
    List<dynamic> bookedDates = data['bookedDates'] ?? [];

    return Card(
      margin: const EdgeInsets.only(bottom: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      elevation: 2,
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () {
          if (_hostId == null) return;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => HallBookingsDetailsPage(
                hallId: hallId,
                hallName: (data['name'] ?? 'Unnamed Hall').toString(),
                hostId: _hostId!,
              ),
            ),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hall Image
            ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(15)),
              child: Image.network(
                data['image'] ?? '',
                height: 180,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  height: 180,
                  color: Colors.grey.shade200,
                  child: Icon(Icons.image_not_supported,
                      size: 60, color: Colors.grey.shade400),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          data['name'] ?? 'Unnamed Hall',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isActive
                              ? Colors.green.withValues(alpha: 0.1)
                              : Colors.red.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          isActive ? 'Active' : 'Inactive',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isActive ? Colors.green : Colors.red,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.location_on,
                          size: 16, color: Colors.grey.shade600),
                      const SizedBox(width: 4),
                      Text(
                        data['location'] ?? 'Unknown',
                        style: TextStyle(
                            fontSize: 14, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(Icons.attach_money,
                          size: 16, color: Colors.grey.shade600),
                      Text(
                        'RM ${data['price']}/day',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                      const Spacer(),
                      Icon(Icons.event_available,
                          size: 16, color: Colors.grey.shade600),
                      const SizedBox(width: 4),
                      Text(
                        '${bookedDates.length} bookings',
                        style: TextStyle(
                            fontSize: 14, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              _toggleActiveStatus(hallId, !isActive),
                          icon: Icon(isActive ? Icons.pause : Icons.play_arrow,
                              size: 18),
                          label: Text(isActive ? 'Deactivate' : 'Activate'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor:
                                isActive ? Colors.red : Colors.green,
                            side: BorderSide(
                                color: isActive ? Colors.red : Colors.green),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => CreateHall(
                                  existingHallId: hallId,
                                  existingHallData: data,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.edit,
                              size: 18, color: Colors.white),
                          label: const Text('Edit',
                              style: TextStyle(color: Colors.white)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _showDeleteConfirmation(
                          hallId, data['name'] ?? 'Unnamed Hall'),
                      icon: const Icon(Icons.delete,
                          size: 16, color: Color(0xFFDE350B)),
                      label: const Text('Delete',
                          style: TextStyle(
                              color: Color(0xFFDE350B), fontSize: 13)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFDE350B)),
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleActiveStatus(String hallId, bool newStatus) async {
    try {
      // Force refresh auth token so Firestore rules can read isHost claim
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await user.getIdToken(true);
      }

      await _firestore.collection('HallList').doc(hallId).update({
        'isActive': newStatus,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await _logService.logAction(
        category: LogCategory.hall,
        action: newStatus ? 'hall_activated' : 'hall_deactivated',
        performedBy: (_hostId ?? 'unknown'),
        details: {'hallId': hallId},
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Hall ${newStatus ? "activated" : "deactivated"} successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppErrorMessages.forUser(e)),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showDeleteConfirmation(String hallId, String hallName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Hall'),
        content: Text(
          'Are you sure you want to delete "$hallName"? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _deleteHall(hallId, hallName);
            },
            child: const Text('Delete',
                style: TextStyle(color: Color(0xFFDE350B))),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteHall(String hallId, String hallName) async {
    try {
      await _firestore.collection('HallList').doc(hallId).delete();

      await _logService.logAction(
        category: LogCategory.hall,
        action: 'hall_deleted',
        performedBy: (_hostId ?? 'unknown'),
        details: {'hallId': hallId, 'hallName': hallName},
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Hall "$hallName" deleted successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppErrorMessages.forUser(e)),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
