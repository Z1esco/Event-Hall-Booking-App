import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

class SystemLogs extends StatefulWidget {
  const SystemLogs({Key? key}) : super(key: key);

  @override
  State<SystemLogs> createState() => _SystemLogsState();
}

class _SystemLogsState extends State<SystemLogs> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  String _filterAction = 'all';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('System Logs'),
        backgroundColor: AppColors.primary,
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              setState(() {
                _filterAction = value;
              });
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'all', child: Text('All Actions')),
              const PopupMenuItem(
                  value: 'host_approved', child: Text('Host Approved')),
              const PopupMenuItem(
                  value: 'host_rejected', child: Text('Host Rejected')),
              const PopupMenuItem(
                  value: 'booking_approved', child: Text('Booking Approved')),
              const PopupMenuItem(
                  value: 'booking_rejected', child: Text('Booking Rejected')),
              const PopupMenuItem(
                  value: 'receipt_uploaded', child: Text('Receipt Uploaded')),
              const PopupMenuItem(
                  value: 'receipt_verified', child: Text('Receipt Verified')),
            ],
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _firestore
            .collection('SystemLogs')
            .orderBy('timestamp', descending: true)
            .limit(100)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(child: Text('No logs found'));
          }

          List<DocumentSnapshot> logs = snapshot.data!.docs;

          // Filter by action
          if (_filterAction != 'all') {
            logs = logs.where((doc) {
              Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
              return data['action'] == _filterAction;
            }).toList();
          }

          if (logs.isEmpty) {
            return const Center(child: Text('No logs matching filter'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(15),
            itemCount: logs.length,
            itemBuilder: (context, index) {
              return _buildLogCard(logs[index].data() as Map<String, dynamic>);
            },
          );
        },
      ),
    );
  }

  Widget _buildLogCard(Map<String, dynamic> data) {
    String action = data['action'] ?? 'unknown';
    String performedBy = data['performedBy'] ?? 'unknown';
    Timestamp? timestamp = data['timestamp'] as Timestamp?;
    Map<String, dynamic>? details = data['details'] as Map<String, dynamic>?;

    IconData icon = _getActionIcon(action);
    Color color = _getActionColor(action);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ExpansionTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 24),
        ),
        title: Text(
          action.replaceAll('_', ' ').toUpperCase(),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          timestamp != null
              ? DateFormat('MMM dd, yyyy - hh:mm a').format(timestamp.toDate())
              : 'Unknown time',
          style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDetailRow('Performed By', performedBy),
                if (details != null) ...[
                  const Divider(height: 20),
                  const Text(
                    'Details:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ...details.entries.map((entry) =>
                      _buildDetailRow(entry.key, entry.value.toString())),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade700,
              ),
            ),
          ),
          Expanded(
            child: Text(value),
          ),
        ],
      ),
    );
  }

  IconData _getActionIcon(String action) {
    if (action.contains('approved')) return Icons.check_circle;
    if (action.contains('rejected')) return Icons.cancel;
    if (action.contains('suspended')) return Icons.block;
    if (action.contains('uploaded')) return Icons.upload;
    if (action.contains('verified')) return Icons.verified;
    if (action.contains('created')) return Icons.add_circle;
    if (action.contains('requested')) return Icons.request_page;
    if (action.contains('cancelled')) return Icons.cancel_outlined;
    return Icons.info;
  }

  Color _getActionColor(String action) {
    if (action.contains('approved') || action.contains('verified')) {
      return Colors.green;
    }
    if (action.contains('rejected') || action.contains('suspended')) {
      return Colors.red;
    }
    if (action.contains('uploaded') || action.contains('created')) {
      return Colors.blue;
    }
    if (action.contains('requested') || action.contains('pending')) {
      return Colors.orange;
    }
    return Colors.grey;
  }
}
