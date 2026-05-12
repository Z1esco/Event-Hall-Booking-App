import 'package:flutter/material.dart';
import 'package:eventbookingapp/models/payment_receipt.dart';
import 'package:eventbookingapp/services/receipt_service.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/widgets/skeleton_loading.dart';

/// Host receipt verification page
/// - Lists all pending payment receipts for this host
/// - Each card shows: receipt image (tap to view full), decrypted bank/amount details,
///   booking request info (hall name, guest, dates), and Verify & Approve / Reject buttons
class HostReceiptVerification extends StatefulWidget {
  const HostReceiptVerification({super.key});

  @override
  State<HostReceiptVerification> createState() =>
      _HostReceiptVerificationState();
}

class _HostReceiptVerificationState extends State<HostReceiptVerification> {
  final ReceiptService _receiptService = ReceiptService();
  final EncryptionService _encryption = EncryptionService();
  String? _hostId;
  String? _hostName;

  @override
  void initState() {
    super.initState();
    _loadHostData();
  }

  Future<void> _loadHostData() async {
    debugPrint('[ReceiptVerification] _loadHostData called');
    final prefs = SharedpreferenceHelper();
    final userId = await prefs.getUserId();
    final userName = await prefs.getUserName();
    debugPrint(
        '[ReceiptVerification] _loadHostData: userId="$userId", userName="$userName", mounted=$mounted');
    if (mounted) {
      setState(() {
        _hostId = userId;
        _hostName = userName;
      });
      debugPrint(
          '[ReceiptVerification] _loadHostData: _hostId set to "$_hostId"');
    }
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
                  Text(
                    'Payment Verification',
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _hostId == null
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          const SkeletonBookingRequestsList(count: 3),
                          const SizedBox(height: 16),
                          Text(
                            'Loading user data...',
                            style: TextStyle(
                                fontSize: 14, color: Colors.grey.shade500),
                          ),
                        ],
                      ),
                    )
                  : (_hostId!.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.person_off,
                                  size: 64, color: Colors.red.shade300),
                              const SizedBox(height: 12),
                              Text(
                                'Host ID is empty',
                                style: TextStyle(
                                    fontSize: 18,
                                    color: Colors.red.shade600,
                                    fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Cannot load receipts without a valid user ID',
                                style: TextStyle(
                                    fontSize: 14, color: Colors.grey.shade600),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        )
                      : _buildReceiptList()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReceiptList() {
    return StreamBuilder<List<PaymentReceipt>>(
      stream: _receiptService.getPendingReceipts(_hostId!),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SkeletonBookingRequestsList(count: 3);
        }

        if (snapshot.hasError) {
          final errorMsg = snapshot.error.toString();
          debugPrint('[ReceiptVerification] Stream error: $errorMsg');
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.error_outline,
                      size: 80, color: Colors.red.shade300),
                  const SizedBox(height: 15),
                  const Text(
                    'Error loading receipts',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    errorMsg.length > 120
                        ? '${errorMsg.substring(0, 120)}...'
                        : errorMsg,
                    style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => setState(() {}),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.receipt_long_outlined,
                    size: 80, color: Colors.grey.shade300),
                const SizedBox(height: 15),
                Text(
                  'No pending payment verifications',
                  style: TextStyle(fontSize: 18, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 6),
                Text(
                  'Receipts will appear here when users upload them',
                  style: TextStyle(fontSize: 14, color: Colors.grey.shade500),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(15),
          itemCount: snapshot.data!.length,
          itemBuilder: (context, index) {
            return _buildReceiptCard(snapshot.data![index]);
          },
        );
      },
    );
  }

  Widget _buildReceiptCard(PaymentReceipt receipt) {
    final colorScheme = Theme.of(context).colorScheme;

    // Decrypt sensitive data
    final String accountNumber = receipt.getDecryptedAccountNumber(
        _encryption.decrypt);
    final String transactionId = receipt.getDecryptedTransactionId(
        _encryption.decrypt);
    final String senderName = receipt
        .getDecryptedSenderName(_encryption.decrypt);

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      elevation: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Receipt image header
          InkWell(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(15),
              topRight: Radius.circular(15),
            ),
            onTap: () => _showReceiptImage(receipt.receiptImageUrl),
            child: Container(
              width: double.infinity,
              height: 160,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(15),
                  topRight: Radius.circular(15),
                ),
                image: receipt.receiptImageUrl.isNotEmpty
                    ? DecorationImage(
                        image: NetworkImage(receipt.receiptImageUrl),
                        fit: BoxFit.contain,
                      )
                    : null,
              ),
              child: receipt.receiptImageUrl.isEmpty
                  ? const Center(
                      child: Icon(Icons.image_not_supported,
                          size: 48, color: Colors.grey),
                    )
                  : Container(
                      alignment: Alignment.bottomCenter,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.3),
                          ],
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.touch_app, size: 16, color: Colors.white),
                          SizedBox(width: 4),
                          Text(
                            'Tap to view full size',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),

          // Payment details
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Amount header
                Row(
                  children: [
                    Text(
                      'RM ${receipt.amount.toStringAsFixed(2)}',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange.shade200),
                      ),
                      child: Text(
                        receipt.paymentMethod,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.orange.shade700,
                        ),
                      ),
                    ),
                  ],
                ),

                const Divider(height: 20),

                // Payment info
                _buildDetailRow(
                    Icons.account_balance, 'Bank', receipt.bankName),
                const SizedBox(height: 6),
                _buildDetailRow(
                    Icons.credit_card, 'Account Number', accountNumber),
                const SizedBox(height: 6),
                _buildDetailRow(Icons.receipt, 'Transaction ID', transactionId),
                const SizedBox(height: 6),
                _buildDetailRow(Icons.person, 'Sender Name', senderName),

                const Divider(height: 20),

                // Upload info
                _buildDetailRow(Icons.person_outline, 'Uploaded by',
                    receipt.uploadedByName),
                const SizedBox(height: 6),
                _buildDetailRow(Icons.access_time, 'Uploaded at',
                    _formatDate(receipt.uploadedAt)),

                const Divider(height: 20),

                // Action buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _showRejectDialog(receipt),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          side: const BorderSide(color: Colors.red),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.close, size: 18),
                        label: const Text('Reject'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: () => _showVerifyDialog(receipt),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.verified, size: 18),
                        label: const Text('Verify & Approve'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              color: colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  /// Show full-screen receipt image
  void _showReceiptImage(String imageUrl) {
    if (imageUrl.isEmpty) return;
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(8),
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) {
                    return const Center(
                      child: Icon(Icons.broken_image,
                          color: Colors.white, size: 64),
                    );
                  },
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Show confirmation dialog before verifying + approving
  void _showVerifyDialog(PaymentReceipt receipt) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Verify & Approve'),
        content: Text(
          'Mark this receipt as verified and approve the booking for '
          'RM ${receipt.amount.toStringAsFixed(2)} via ${receipt.bankName}?\n\n'
          'This will:\n'
          '• Approve the booking request\n'
          '• Complete the booking\n'
          '• Send a confirmation receipt with unique ID to the guest',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _verifyReceipt(receipt);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            child: const Text('Verify & Approve'),
          ),
        ],
      ),
    );
  }

  /// Show reject dialog with reason
  void _showRejectDialog(PaymentReceipt receipt) {
    final TextEditingController reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject Receipt'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Reject payment receipt from ${receipt.uploadedByName} '
              'for RM ${receipt.amount.toStringAsFixed(2)}?',
            ),
            const SizedBox(height: 15),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason *',
                hintText: 'Please provide a reason for rejection',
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
            onPressed: () {
              final reason = reasonController.text.trim();
              if (reason.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please provide a reason')),
                );
                return;
              }
              Navigator.pop(context);
              _rejectReceipt(receipt, reason);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
  }

  Future<void> _verifyReceipt(PaymentReceipt receipt) async {
    if (_hostId == null || _hostName == null || receipt.receiptId == null) {
      _showError('Missing host data. Please try again.');
      return;
    }

    try {
      await _receiptService.verifyReceipt(
        receipt.receiptId!,
        _hostId!,
        _hostName!,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Booking completed! Confirmation sent to ${receipt.uploadedByName}',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      _showError(e.toString());
    }
  }

  Future<void> _rejectReceipt(PaymentReceipt receipt, String reason) async {
    if (_hostId == null || receipt.receiptId == null) return;

    try {
      await _receiptService.rejectReceipt(receipt.receiptId!, _hostId!, reason);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Receipt rejected'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      _showError(e.toString());
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
  }
}
