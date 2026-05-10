// ===========================================================================
// Host booking requests screen
// - Lists pending/approved/all requests for the current host
// - Allows hosts to approve or reject booking requests
// ===========================================================================

import 'package:eventbookingapp/models/booking_request.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/booking_request_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:flutter/material.dart';
import 'package:eventbookingapp/widgets/skeleton_loading.dart';
import 'package:eventbookingapp/widgets/verification_badge.dart';

class HostBookingRequests extends StatefulWidget {
  const HostBookingRequests({
    Key? key,
    this.showBackButton = false,
  }) : super(key: key);

  final bool showBackButton;

  @override
  State<HostBookingRequests> createState() => _HostBookingRequestsState();
}

class _HostBookingRequestsState extends State<HostBookingRequests>
    with SingleTickerProviderStateMixin {
  final BookingRequestService _bookingService = BookingRequestService();
  late TabController _tabController;
  String? _hostId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadHostId();
  }

  Future<void> _loadHostId() async {
    _hostId = await SharedpreferenceHelper().getUserId();
    setState(() {});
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
                    'Booking Requests',
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            TabBar(
              controller: _tabController,
              tabs: const [
                Tab(text: 'Pending'),
                Tab(text: 'Approved'),
                Tab(text: 'All'),
              ],
              indicatorColor: colorScheme.primary,
              labelColor: colorScheme.primary,
              unselectedLabelColor: colorScheme.onSurfaceVariant,
            ),
            Expanded(
              child: _hostId == null
                  ? const SkeletonBookingRequestsList(count: 3)
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildRequestsList('pending'),
                        _buildRequestsList('approved'),
                        _buildRequestsList('all'),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRequestsList(String filter) {
    return StreamBuilder<List<BookingRequest>>(
      stream: _bookingService.getHostRequests(_hostId!),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SkeletonBookingRequestsList(count: 3);
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.inbox_outlined,
                    size: 80, color: Colors.grey.shade300),
                const SizedBox(height: 15),
                Text(
                  'No booking requests',
                  style: TextStyle(fontSize: 18, color: Colors.grey.shade600),
                ),
              ],
            ),
          );
        }

        List<BookingRequest> requests = snapshot.data!;

        // Filter based on tab
        if (filter != 'all') {
          requests = requests.where((r) => r.status == filter).toList();
        }

        if (requests.isEmpty) {
          return Center(
            child: Text(
              'No $filter requests',
              style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(15),
          itemCount: requests.length,
          itemBuilder: (context, index) {
            return _buildRequestCard(requests[index]);
          },
        );
      },
    );
  }

  Widget _buildRequestCard(BookingRequest request) {
    Color statusColor = request.status == 'approved'
        ? Colors.green
        : request.status == 'rejected'
            ? Colors.red
            : Colors.orange;

    return Card(
      margin: const EdgeInsets.only(bottom: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    request.hallName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    request.status.toUpperCase(),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            _buildGuestRow(request),
            const SizedBox(height: 8),
            _buildInfoRow(Icons.event, 'Date', request.requestedDateDisplay),
            const SizedBox(height: 8),
            _buildInfoRow(Icons.people, 'Guests', '${request.numberOfGuests}'),
            const SizedBox(height: 8),
            _buildInfoRow(Icons.category, 'Event', request.eventType),
            const SizedBox(height: 8),
            _buildInfoRow(Icons.attach_money, 'Amount',
                'RM ${request.totalAmount.toStringAsFixed(2)}'),
            if (request.specialRequests != null &&
                request.specialRequests!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Special Requests:',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                request.specialRequests!,
                style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
              ),
            ],
            if (request.status == 'pending') ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _showRejectDialog(request),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                      ),
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _showApproveDialog(request),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                      ),
                      child: const Text('Approve',
                          style: TextStyle(color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.grey.shade600),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.grey.shade700,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 14),
          ),
        ),
      ],
    );
  }

  Widget _buildGuestRow(BookingRequest request) {
    return Row(
      children: [
        Icon(Icons.person, size: 18, color: Colors.grey.shade600),
        const SizedBox(width: 8),
        Text(
          'Guest: ',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.grey.shade700,
          ),
        ),
        Expanded(
          child: VerifiedNameText(
            name: request.userName,
            verificationLevel: request.userVerificationLevel,
            style: const TextStyle(fontSize: 14),
          ),
        ),
      ],
    );
  }

  void _showApproveDialog(BookingRequest request) {
    final TextEditingController messageController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Approve Booking'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Approve booking for ${request.userName}?'),
            const SizedBox(height: 15),
            TextField(
              controller: messageController,
              decoration: const InputDecoration(
                labelText: 'Message (Optional)',
                hintText: 'Add a message for the guest',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (request.requestId == null) return;
              Navigator.pop(context);
              await _approveRequest(request.requestId!, messageController.text);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            child: const Text('Approve', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showRejectDialog(BookingRequest request) {
    final TextEditingController reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject Booking'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Reject booking for ${request.userName}?'),
            const SizedBox(height: 15),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason *',
                hintText: 'Please provide a reason',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (reasonController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please provide a reason')),
                );
                return;
              }
              Navigator.pop(context);
              if (request.requestId == null) return;
              await _rejectRequest(request.requestId!, reasonController.text);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Reject', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _approveRequest(String requestId, String message) async {
    try {
      await _bookingService.approveRequest(
        requestId,
        _hostId!,
        message: message.isNotEmpty ? message : null,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppErrorMessages.bookingApproved),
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

  Future<void> _rejectRequest(String requestId, String reason) async {
    try {
      await _bookingService.rejectRequest(requestId, _hostId!, reason);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppErrorMessages.bookingRejected),
            backgroundColor: Colors.orange,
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

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }
}
