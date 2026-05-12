// ===========================================================================
// Host booking requests screen
// - Lists pending/completed/all requests for the current host
// - "Pending" tab: shows requests waiting for user to upload receipt
//   + payment receipt actions once receipt is uploaded
// - "Completed" tab: shows verified/completed bookings only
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
    super.key,
    this.showBackButton = false,
    this.onViewReceiptTap,
  });

  final bool showBackButton;
  final VoidCallback? onViewReceiptTap;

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
                Tab(text: 'Completed'),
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
                        _buildRequestsList('completed'),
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
        if (filter == 'pending') {
          requests = requests.where((r) => r.status == 'pending').toList();
        } else if (filter == 'completed') {
          requests = requests.where((r) => r.status == 'completed').toList();
        }
        // 'all' shows everything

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
    Color statusColor = request.status == 'completed'
        ? Colors.green
        : request.status == 'rejected'
            ? Colors.red
            : Colors.orange;

    // Determine payment status display
    final bool hasPendingReceipt =
        request.paymentStatus == 'pending_verification';

    final cardContent = Card(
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
            if (hasPendingReceipt) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.receipt_long,
                        color: Colors.blue.shade700, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Payment receipt uploaded — pending verification',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.blue.shade700,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
                  if (hasPendingReceipt) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          if (widget.onViewReceiptTap != null) {
                            widget.onViewReceiptTap!();
                          } else {
                            Navigator.of(context).maybePop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'Open "Payment Verification" tab to review the receipt'),
                                duration: Duration(seconds: 3),
                              ),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.receipt_long, size: 18),
                        label: const Text('View Receipt'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );

    // Make completed/approved cards clickable to show full details
    if (request.status == 'completed' || request.status == 'approved') {
      return InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _showCompletedBookingDetails(request),
        child: cardContent,
      );
    }
    return cardContent;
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


  void _showCompletedBookingDetails(BookingRequest request) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final colorScheme = Theme.of(ctx).colorScheme;

        // Format dates for display
        String formatTimestamp(DateTime? dt) {
          if (dt == null) return '—';
          return '${dt.day.toString().padLeft(2, '0')}/'
              '${dt.month.toString().padLeft(2, '0')}/'
              '${dt.year} ${dt.hour.toString().padLeft(2, '0')}:'
              '${dt.minute.toString().padLeft(2, '0')}';
        }

        return DraggableScrollableSheet(
          initialChildSize: 0.85,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          expand: false,
          builder: (ctx, scrollController) {
            return SingleChildScrollView(
              controller: scrollController,
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 12,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Drag handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color:
                            colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  // Header
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          request.hallName,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          request.status.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.green,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (request.hallImage.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        request.hallImage,
                        height: 140,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),

                  // ── Section: Guest Information ──
                  _sectionHeader(ctx, Icons.person, 'Guest Information'),
                  const SizedBox(height: 8),
                  _detailRow(ctx, 'Name', request.userName,
                      verificationLevel: request.userVerificationLevel),
                  _detailRow(ctx, 'Email', request.userEmail),
                  _detailRow(ctx, 'Phone', request.userPhone),
                  const SizedBox(height: 16),

                  // ── Section: Booking Details ──
                  _sectionHeader(ctx, Icons.event, 'Booking Details'),
                  const SizedBox(height: 8),
                  _detailRow(ctx, 'Date(s)', request.requestedDateDisplay),
                  _detailRow(ctx, 'Guests', '${request.numberOfGuests}'),
                  _detailRow(ctx, 'Event Type', request.eventType),
                  if (request.specialRequests != null &&
                      request.specialRequests!.trim().isNotEmpty)
                    _detailRow(
                        ctx, 'Special Requests', request.specialRequests!),
                  const SizedBox(height: 16),

                  // ── Section: Payment Information ──
                  _sectionHeader(
                      ctx, Icons.receipt_long, 'Payment Information'),
                  const SizedBox(height: 8),
                  _detailRow(ctx, 'Total Amount',
                      'RM ${request.totalAmount.toStringAsFixed(2)}'),
                  _detailRow(ctx, 'Payment Status',
                      _paymentStatusLabel(request.paymentStatus),
                      valueColor: request.paymentStatus == 'paid'
                          ? Colors.green
                          : request.paymentStatus == 'pending_verification'
                              ? Colors.orange
                              : null),
                  if (request.paymentReceiptId != null &&
                      request.paymentReceiptId!.trim().isNotEmpty)
                    _detailRow(ctx, 'Receipt ID', request.paymentReceiptId!),
                  const SizedBox(height: 16),

                  // ── Section: Timeline ──
                  _sectionHeader(ctx, Icons.schedule, 'Timeline'),
                  const SizedBox(height: 8),
                  _detailRow(ctx, 'Requested At',
                      formatTimestamp(request.requestedAt)),
                  if (request.hostRespondedAt != null)
                    _detailRow(ctx, 'Responded At',
                        formatTimestamp(request.hostRespondedAt)),
                  if (request.completedAt != null)
                    _detailRow(ctx, 'Completed At',
                        formatTimestamp(request.completedAt)),
                  if (request.hostResponseMessage != null &&
                      request.hostResponseMessage!.trim().isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _sectionHeader(ctx, Icons.chat, 'Host Notes'),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: colorScheme.outlineVariant),
                      ),
                      child: Text(
                        request.hostResponseMessage!,
                        style: TextStyle(
                          fontSize: 14,
                          color: colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _sectionHeader(BuildContext ctx, IconData icon, String title) {
    final cs = Theme.of(ctx).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: cs.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: cs.onSurface,
          ),
        ),
      ],
    );
  }

  Widget _detailRow(
    BuildContext ctx,
    String label,
    String value, {
    Color? valueColor,
    int? verificationLevel,
  }) {
    final cs = Theme.of(ctx).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: label == 'Name' && verificationLevel != null
                ? VerifiedNameText(
                    name: value,
                    verificationLevel: verificationLevel,
                    style: TextStyle(
                        fontSize: 14, color: valueColor ?? cs.onSurface),
                  )
                : Text(
                    value,
                    style: TextStyle(
                      fontSize: 14,
                      color: valueColor ?? cs.onSurface,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  String _paymentStatusLabel(String? status) {
    switch (status) {
      case 'unpaid':
        return 'Unpaid';
      case 'pending_verification':
        return 'Pending Verification';
      case 'paid':
        return 'Paid';
      default:
        return status ?? '—';
    }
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

  Future<void> _rejectRequest(String requestId, String reason) async {
    try {
      await _bookingService.rejectRequest(requestId, _hostId!, reason);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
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

