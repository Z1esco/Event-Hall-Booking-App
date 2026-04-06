import 'package:flutter/material.dart';
import 'package:eventbookingapp/models/host_application.dart';
import 'package:eventbookingapp/services/masking_service.dart';
import 'package:eventbookingapp/services/host_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:eventbookingapp/widgets/verification_badge.dart';

class ReviewApplications extends StatefulWidget {
  const ReviewApplications({Key? key}) : super(key: key);

  @override
  State<ReviewApplications> createState() => _ReviewApplicationsState();
}

class _ReviewApplicationsState extends State<ReviewApplications>
    with SingleTickerProviderStateMixin {
  final HostService _hostService = HostService();
  late TabController _tabController;
  String? _adminId;
  String? _adminName;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadAdminData();
  }

  Future<void> _loadAdminData() async {
    _adminId = await SharedpreferenceHelper().getUserId();
    _adminName = await SharedpreferenceHelper().getUserName();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Host Applications'),
        backgroundColor: AppColors.primary,
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Pending'),
            Tab(text: 'Approved'),
            Tab(text: 'Rejected'),
          ],
          indicatorColor: Colors.white,
        ),
      ),
      body: _adminId == null
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildApplicationsList('pending'),
                _buildApplicationsList('approved'),
                _buildApplicationsList('rejected'),
              ],
            ),
    );
  }

  Widget _buildApplicationsList(String filter) {
    Stream<List<HostApplication>> stream = filter == 'pending'
        ? _hostService.getPendingApplications()
        : _hostService.getAllApplications();

    return StreamBuilder<List<HostApplication>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _buildEmptyState('No applications');
        }

        List<HostApplication> applications = snapshot.data!;
        if (filter != 'pending') {
          applications = applications.where((a) => a.status == filter).toList();
        }

        if (applications.isEmpty) {
          return _buildEmptyState('No $filter applications');
        }

        return ListView.builder(
          padding: const EdgeInsets.all(15),
          itemCount: applications.length,
          itemBuilder: (context, index) {
            return _buildApplicationCard(applications[index]);
          },
        );
      },
    );
  }

  Widget _buildEmptyState(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.assignment_outlined,
              size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 15),
          Text(message,
              style: TextStyle(fontSize: 16, color: Colors.grey.shade600)),
        ],
      ),
    );
  }

  Widget _buildApplicationCard(HostApplication app) {
    Color statusColor = app.isPending
        ? Colors.orange
        : app.isApproved
            ? Colors.green
            : Colors.red;

    return Card(
      margin: const EdgeInsets.only(bottom: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      elevation: 2,
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: statusColor.withValues(alpha: 0.2),
          child: Icon(
            app.isPending
                ? Icons.pending
                : app.isApproved
                    ? Icons.check
                    : Icons.close,
            color: statusColor,
          ),
        ),
        title: Text(
          app.businessName,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: VerifiedNameText(
          name: app.userName,
          verificationLevel: app.userVerificationLevel,
          style: const TextStyle(),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            app.status.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: statusColor,
            ),
          ),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildInfoRow('Business Type', app.businessType),
                _buildInfoRow('Email', app.userEmail),
                _buildInfoRow('Phone', app.phoneNumber),
                _buildInfoRow('City', app.city),
                _buildInfoRow('Address', app.address),
                if (app.businessRegistration != null)
                  _buildInfoRow('Registration', app.businessRegistration!),
                const SizedBox(height: 12),
                Text(
                  'Description:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(app.description),
                if (app.hallListing != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Hall listing',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.grey.shade700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildInfoRow('Hall type', app.hallListing!.hallType),
                  _buildInfoRow('Title', app.hallListing!.hallTitle),
                  _buildInfoRow(
                    'Location',
                    '${app.hallListing!.placeAddress} (${app.hallListing!.latitude?.toStringAsFixed(5) ?? "?"}, ${app.hallListing!.longitude?.toStringAsFixed(5) ?? "?"})',
                  ),
                  _buildInfoRow('Max guests', '${app.hallListing!.maxGuests}'),
                  _buildInfoRow(
                    'Pricing',
                    'Weekday RM ${app.hallListing!.weekdayPriceRm.toStringAsFixed(0)} · Weekend RM ${app.hallListing!.weekendPriceRm.toStringAsFixed(0)}',
                  ),
                  _buildInfoRow('Highlights',
                      app.hallListing!.highlights.join(', ')),
                  _buildInfoRow('Amenities',
                      app.hallListing!.amenities.join(', ')),
                  const SizedBox(height: 4),
                  Text(app.hallListing!.hallDescription,
                      style: TextStyle(color: Colors.grey.shade800)),
                ],
                const SizedBox(height: 12),
                Text(
                  'Documents (${app.documents.length}):',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 8),
                ...app.documents.map((doc) => _buildDocumentChip(doc)),
                if (app.isPending) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _showRejectDialog(app),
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
                          onPressed: () => _approveApplication(app),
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
                if (app.isRejected && app.rejectionReason != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Rejection Reason:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.red.shade700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(app.rejectionReason!,
                            style: TextStyle(color: Colors.red.shade700)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    final String labelLower = label.toLowerCase();
    String displayValue = value;

    if (labelLower.contains('email')) {
      displayValue = MaskingService.maskEmail(value);
    } else if (labelLower.contains('phone')) {
      displayValue = MaskingService.maskPhone(value);
    } else if (labelLower.contains('registration') || labelLower.contains('id')) {
      displayValue = MaskingService.maskId(value);
    }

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
          Expanded(child: Text(displayValue)),
        ],
      ),
    );
  }

  Widget _buildDocumentChip(ApplicationDocument doc) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () {
          // Open document in browser or image viewer
        },
        child: Chip(
          avatar: const Icon(Icons.file_present, size: 18),
          label: Text(doc.type),
        ),
      ),
    );
  }

  void _showRejectDialog(HostApplication app) {
    final TextEditingController reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject Application'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Reject ${app.businessName}?'),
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
              await _rejectApplication(app, reasonController.text);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Reject', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _approveApplication(HostApplication app) async {
    if (app.applicationId == null || _adminId == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Missing application or admin ID'), backgroundColor: Colors.red),
        );
      }
      return;
    }
    try {
      await _hostService.approveApplication(
        app.applicationId!,
        _adminId!,
        _adminName ?? 'Admin',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Application approved!'),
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

  Future<void> _rejectApplication(HostApplication app, String reason) async {
    if (app.applicationId == null || _adminId == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Missing application or admin ID'), backgroundColor: Colors.red),
        );
      }
      return;
    }
    try {
      await _hostService.rejectApplication(
        app.applicationId!,
        _adminId!,
        _adminName ?? 'Admin',
        reason,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Application rejected'),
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

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }
}
