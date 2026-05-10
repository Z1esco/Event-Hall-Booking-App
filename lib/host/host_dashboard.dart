import 'package:flutter/material.dart';
import 'package:eventbookingapp/widgets/skeleton_loading.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/host/booking_requests.dart';
import 'package:eventbookingapp/host/create_hall.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

class HostDashboard extends StatefulWidget {
  const HostDashboard({Key? key}) : super(key: key);

  @override
  State<HostDashboard> createState() => _HostDashboardState();
}

class _HostDashboardState extends State<HostDashboard> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  String? _hostId;
  int _totalHalls = 0;
  int _pendingRequests = 0;
  int _activeBookings = 0;

  @override
  void initState() {
    super.initState();
    // Initialize dashboard by fetching the current host's ID and then loading their specific statistics.
    _loadHostData();
  }

  Future<void> _loadHostData() async {
    _hostId = await SharedpreferenceHelper().getUserId();
    if (_hostId != null) {
      _loadStats();
    }
  }

  // Fetches aggregated statistics for the host dashboard.
  // It queries Firestore to calculate total halls owned, pending booking requests, and completed bookings.
  Future<void> _loadStats() async {
    // Get total halls
    QuerySnapshot hallsSnapshot = await _firestore
        .collection('HallList')
        .where('ownerId', isEqualTo: _hostId)
        .get();

    // Get pending requests
    QuerySnapshot requestsSnapshot = await _firestore
        .collection('BookingRequests')
        .where('hostId', isEqualTo: _hostId)
        .where('status', isEqualTo: 'pending')
        .get();

    // Get active bookings
    QuerySnapshot bookingsSnapshot = await _firestore
        .collection('BookingRequests')
        .where('hostId', isEqualTo: _hostId)
        .where('status', isEqualTo: 'completed')
        .get();

    if (!mounted) return;
    setState(() {
      _totalHalls = hallsSnapshot.docs.length;
      _pendingRequests = requestsSnapshot.docs.length;
      _activeBookings = bookingsSnapshot.docs.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: _hostId == null
            ? const SingleChildScrollView(
                child: SkeletonHostDashboard(),
              )
            : RefreshIndicator(
                onRefresh: _loadStats,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            'Host',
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
                            tooltip: 'Refresh',
                            onPressed: _loadStats,
                            icon: Icon(
                              Icons.refresh,
                              color: colorScheme.onSurfaceVariant,
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Overview',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: _buildStatCard(
                              'Total Halls',
                              _totalHalls.toString(),
                              Icons.home_work,
                              Colors.blue,
                            ),
                          ),
                          const SizedBox(width: 15),
                          Expanded(
                            child: _buildStatCard(
                              'Pending',
                              _pendingRequests.toString(),
                              Icons.pending_actions,
                              Colors.orange,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 15),
                      Row(
                        children: [
                          Expanded(
                            child: _buildStatCard(
                              'Active Bookings',
                              _activeBookings.toString(),
                              Icons.event_available,
                              Colors.green,
                            ),
                          ),
                          const SizedBox(width: 15),
                          Expanded(
                            child: _buildStatCard(
                              'This Month',
                              '0',
                              Icons.calendar_month,
                              Colors.purple,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 30),
                      const Text(
                        'Quick Actions',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 15),
                      _buildActionButton(
                        'Create New Hall',
                        'List a new venue',
                        Icons.add_business,
                        () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const CreateHall(),
                            ),
                          ).then((_) => _loadStats());
                        },
                      ),
                      const SizedBox(height: 10),
                      _buildActionButton(
                        'View Booking Requests',
                        '$_pendingRequests pending approval',
                        Icons.request_page,
                        () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const HostBookingRequests(showBackButton: true),
                            ),
                          ).then((_) => _loadStats());
                        },
                      ),
                      const SizedBox(height: 30),
                      const Text(
                        'Recent Activity',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 15),
                      _buildRecentActivity(),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildStatCard(
      String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey.shade700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(
      String title, String subtitle, IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.shade200,
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: AppColors.primary, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentActivity() {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore
          .collection('BookingRequests')
          .where('hostId', isEqualTo: _hostId)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return ShimmerLoading(
            child: Column(
              children: List.generate(
                3,
                (_) => const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: SkeletonBox(
                    width: double.infinity,
                    height: 60,
                    borderRadius: 10,
                  ),
                ),
              ),
            ),
          );
        }

        final docs = [...snapshot.data!.docs];
        docs.sort((a, b) {
          final aTs =
              (a.data() as Map<String, dynamic>)['requestedAt'] as Timestamp?;
          final bTs =
              (b.data() as Map<String, dynamic>)['requestedAt'] as Timestamp?;
          final aDate = aTs?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bDate = bTs?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0);
          return bDate.compareTo(aDate);
        });
        final recent = docs.take(5).toList();

        if (recent.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(30),
              child: Text(
                'No recent activity',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey.shade600,
                ),
              ),
            ),
          );
        }

        return Column(
          children: recent.map((doc) {
            Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
            return _buildActivityItem(
              data['hallName'] ?? 'Unknown Hall',
              data['userName'] ?? 'Unknown User',
              data['status'] ?? 'pending',
              (data['requestedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildActivityItem(
      String hallName, String userName, String status, DateTime date) {
    Color statusColor = status == 'approved'
        ? Colors.green
        : status == 'rejected'
            ? Colors.red
            : Colors.orange;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: statusColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$userName requested $hallName',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _formatDate(date),
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              status,
              style: TextStyle(
                fontSize: 12,
                color: statusColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inDays == 0) {
      if (diff.inHours == 0) {
        return '${diff.inMinutes}m ago';
      }
      return '${diff.inHours}h ago';
    } else if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    } else {
      return '${date.day}/${date.month}/${date.year}';
    }
  }
}
