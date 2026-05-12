import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/widgets/skeleton_loading.dart';
import 'package:eventbookingapp/models/booking_request.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/booking_request_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/pages/detail_page.dart';
import 'package:eventbookingapp/pages/upload_receipt.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:eventbookingapp/widgets/verification_badge.dart';

class MyRequests extends StatefulWidget {
  const MyRequests({super.key});

  @override
  State<MyRequests> createState() => _MyRequestsState();
}

class _MyRequestsState extends State<MyRequests>
    with SingleTickerProviderStateMixin {
  final BookingRequestService _bookingService = BookingRequestService();
  late TabController _tabController;
  String? _userId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadUserId();
  }

  Future<void> _loadUserId() async {
    _userId = await SharedpreferenceHelper().getUserId();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Booking'),
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Pending'),
            Tab(text: 'Approved'),
            Tab(text: 'Rejected'),
            Tab(text: 'Completed'),
          ],
          indicatorColor: AppColors.primary,
          labelColor: AppColors.primary,
          unselectedLabelColor: colorScheme.onSurfaceVariant,
        ),
      ),
      body: _userId == null
          ? const SkeletonBookingRequestsList(count: 3)
          : TabBarView(
              controller: _tabController,
              children: [
                _buildRequestsList('pending'),
                _buildRequestsList('approved'),
                _buildRequestsList('rejected'),
                _buildRequestsList('completed'),
              ],
            ),
    );
  }

  Widget _buildRequestsList(String filter) {
    return StreamBuilder<List<BookingRequest>>(
      stream: _bookingService.getUserRequests(_userId!),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SkeletonBookingRequestsList(count: 3);
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _buildEmptyState('No booking requests yet');
        }

        List<BookingRequest> requests = snapshot.data!;
        requests = requests.where((r) => r.status == filter).toList();

        if (requests.isEmpty) {
          return _buildEmptyState('No $filter requests');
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

  Widget _buildEmptyState(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_outlined,
                size: 80, color: Theme.of(context).colorScheme.outlineVariant),
            const SizedBox(height: 15),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRequestCard(BookingRequest request) {
    final colorScheme = Theme.of(context).colorScheme;
    final statusColor = _getStatusColor(request.status);
    final statusIcon = _getStatusIcon(request.status);

    return Card(
      margin: const EdgeInsets.only(bottom: 15),
      elevation: 0,
      color: colorScheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: request.status == 'completed'
            ? () => _showCompletedBookingDetails(request)
            : () => _openHallDetails(request),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              child: Image.network(
                request.hallImage,
                height: 150,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  height: 150,
                  color: colorScheme.surfaceContainerLow,
                  child: Icon(Icons.image,
                      size: 60, color: colorScheme.onSurfaceVariant),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          request.hallName,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(statusIcon, size: 14, color: statusColor),
                            const SizedBox(width: 4),
                            Text(
                              request.status.toUpperCase(),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: statusColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Divider(height: 20, color: colorScheme.outlineVariant),
                  _buildInfoRow(
                      Icons.event, 'Date', request.requestedDateDisplay),
                  _buildInfoRow(
                      Icons.people, 'Guests', '${request.numberOfGuests}'),
                  _buildInfoRow(Icons.attach_money, 'Amount',
                      'RM ${request.totalAmount.toStringAsFixed(2)}'),
                  if (request.status == 'pending' &&
                      request.paymentStatus == 'unpaid') ...[
                    const SizedBox(height: 15),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  UploadReceiptPage(request: request),
                            ),
                          );
                        },
                        icon:
                            const Icon(Icons.upload_file, color: Colors.white),
                        label: const Text('Upload Payment Receipt',
                            style: TextStyle(color: Colors.white)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (request.status == 'pending' &&
                      request.paymentStatus == 'pending_verification') ...[
                    const SizedBox(height: 15),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.orange.shade200),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.pending, color: Colors.orange.shade700),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Payment receipt pending verification',
                              style: TextStyle(
                                color: Colors.orange.shade700,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (request.status == 'rejected' &&
                      request.hostResponseMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Reason:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.red.shade700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            request.hostResponseMessage!,
                            style: TextStyle(color: Colors.red.shade700),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (request.status == 'pending') ...[
                    const SizedBox(height: 15),
                    OutlinedButton(
                      onPressed: () => _cancelRequest(request),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text('Cancel Request'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openHallDetails(BookingRequest request) async {
    try {
      final hallDoc = await FirebaseFirestore.instance
          .collection('HallList')
          .doc(request.hallId)
          .get();

      if (!hallDoc.exists) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Hall details are no longer available.')),
        );
        return;
      }

      final data = hallDoc.data() ?? <String, dynamic>{};
      final hallName = (data['name'] ?? request.hallName).toString();
      final hallImage = (data['image'] ?? request.hallImage).toString();
      final hallLocation = (data['location'] ?? '').toString();
      final hallDetail = (data['detail'] ?? '').toString();
      final hallPrice = (data['price'] ?? data['pricePerDay'] ?? '').toString();

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => DetailPage(
            date: request.requestedDate,
            detail: hallDetail,
            image: hallImage,
            location: hallLocation,
            name: hallName,
            price: hallPrice,
            hallDocId: request.hallId,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppErrorMessages.forUser(e))),
      );
    }
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          Expanded(
            child: Text(value,
                style: TextStyle(
                  fontSize: 14,
                  color: colorScheme.onSurface,
                )),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'approved':
      case 'completed':
        return Colors.green;
      case 'rejected':
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'approved':
      case 'completed':
        return Icons.check_circle;
      case 'rejected':
      case 'cancelled':
        return Icons.cancel;
      default:
        return Icons.pending;
    }
  }

  Future<void> _cancelRequest(BookingRequest request) async {
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel Request'),
        content:
            const Text('Are you sure you want to cancel this booking request?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Yes, Cancel'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _bookingService.cancelRequest(request.requestId!, _userId!);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Request cancelled'),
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
  }

  // ═══════════════════════════════════════════════════════════════
  // 🏁 Completed booking details bottom sheet (like host mode)
  // ═══════════════════════════════════════════════════════════════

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
                  // Header: hall name + status badge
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

                  // ── Section: Host Information ──
                  _sectionHeader(ctx, Icons.person, 'Host Information'),
                  const SizedBox(height: 8),
                  _detailRow(ctx, 'Name', request.hostName,
                      verificationLevel: request.hostVerificationLevel),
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

  // ── Helper widgets for the bottom sheet ──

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

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }
}
