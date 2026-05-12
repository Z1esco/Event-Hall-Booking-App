import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:eventbookingapp/models/booking_request.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/receipt_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/services/user_display.dart';

class UploadReceiptPage extends StatefulWidget {
  final BookingRequest request;

  const UploadReceiptPage({super.key, required this.request});

  @override
  State<UploadReceiptPage> createState() => _UploadReceiptPageState();
}

class _UploadReceiptPageState extends State<UploadReceiptPage> {
  final _formKey = GlobalKey<FormState>();
  final ReceiptService _receiptService = ReceiptService();
  final ImagePicker _picker = ImagePicker();

  final TextEditingController _bankNameController = TextEditingController();
  final TextEditingController _accountNumberController =
      TextEditingController();
  final TextEditingController _transactionIdController =
      TextEditingController();
  final TextEditingController _senderNameController = TextEditingController();

  File? _receiptImage;
  String _paymentMethod = 'Bank Transfer';
  final List<String> _paymentMethods = [
    'Bank Transfer',
    'Cash',
    'Check',
    'Other'
  ];
  bool _isUploading = false;
  String? _userId;
  String? _userName;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    _userId = await SharedpreferenceHelper().getUserId();
    _userName = await UserDisplay.preferredUsernameForCurrentUser() ??
        await SharedpreferenceHelper().getUserName();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Upload Payment Receipt'),
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
      ),
      body: _userId == null
          ? Center(child: CircularProgressIndicator(color: colorScheme.primary))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildBookingInfo(),
                    const SizedBox(height: 25),
                    const Text(
                      'Payment Receipt',
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 15),
                    _buildImagePicker(),
                    const SizedBox(height: 25),
                    const Text(
                      'Payment Details',
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 15),
                    _buildPaymentMethodDropdown(),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _bankNameController,
                      label: 'Bank/Institution Name',
                      hint: 'Bank of America',
                      icon: Icons.account_balance,
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _accountNumberController,
                      label: 'Account Number',
                      hint: 'This will be encrypted',
                      icon: Icons.credit_card,
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                      obscureText: true,
                    ),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _transactionIdController,
                      label: 'Transaction ID',
                      hint: 'This will be encrypted',
                      icon: Icons.receipt_long,
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _senderNameController,
                      label: 'Sender Name',
                      hint: 'Name on account',
                      icon: Icons.person,
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 30),
                    _buildSecurityNote(),
                    const SizedBox(height: 25),
                    _buildSubmitButton(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildBookingInfo() {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: colorScheme.primaryContainer.withValues(alpha: 0.65),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.request.hallName,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Date: ${widget.request.requestedDateDisplay}',
              style: TextStyle(color: colorScheme.onPrimaryContainer),
            ),
            const SizedBox(height: 4),
            Text(
              'Amount: RM ${widget.request.totalAmount.toStringAsFixed(2)}',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: colorScheme.onPrimaryContainer,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePicker() {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: _pickImage,
      child: Container(
        height: 200,
        width: double.infinity,
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: colorScheme.outlineVariant, width: 1.5),
        ),
        child: _receiptImage != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Image.file(_receiptImage!, fit: BoxFit.cover),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.camera_alt,
                      size: 60, color: colorScheme.onSurfaceVariant),
                  const SizedBox(height: 10),
                  Text(
                    'Tap to upload receipt image',
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _pickImage() async {
    final XFile? image = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );

    if (image != null) {
      setState(() {
        _receiptImage = File(image.path);
      });
    }
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    String? Function(String?)? validator,
    bool obscureText = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: colorScheme.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
        filled: true,
        fillColor: colorScheme.surfaceContainerLowest,
      ),
      obscureText: obscureText,
      validator: validator,
    );
  }

  Widget _buildPaymentMethodDropdown() {
    final colorScheme = Theme.of(context).colorScheme;
    return DropdownButtonFormField<String>(
      initialValue: _paymentMethod,
      decoration: InputDecoration(
        labelText: 'Payment Method',
        prefixIcon: Icon(Icons.payment, color: colorScheme.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
        filled: true,
        fillColor: colorScheme.surfaceContainerLowest,
      ),
      items: _paymentMethods
          .map((method) => DropdownMenuItem(value: method, child: Text(method)))
          .toList(),
      onChanged: (value) => setState(() => _paymentMethod = value!),
    );
  }

  Widget _buildSecurityNote() {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.tertiaryContainer.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(Icons.security, color: colorScheme.onTertiaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Your sensitive information (account number, transaction ID, sender name) will be encrypted before storage.',
              style: TextStyle(
                color: colorScheme.onTertiaryContainer,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitButton() {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton(
        onPressed: _isUploading ? null : _uploadReceipt,
        style: ElevatedButton.styleFrom(
          backgroundColor: colorScheme.primary,
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        child: _isUploading
            ? const CircularProgressIndicator(color: Colors.white)
            : const Text(
                'Upload Receipt',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
      ),
    );
  }

  Future<void> _uploadReceipt() async {
    if (!_formKey.currentState!.validate()) return;

    if (_receiptImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please upload receipt image')),
      );
      return;
    }

    setState(() => _isUploading = true);

    try {
      await _receiptService.uploadReceipt(
        receiptImage: _receiptImage!,
        bookingRequestId: widget.request.requestId!,
        hostId: widget.request.hostId,
        uploadedBy: _userId!,
        uploadedByName: _userName ?? 'User',
        accountNumber: _accountNumberController.text.trim(),
        transactionId: _transactionIdController.text.trim(),
        senderName: _senderNameController.text.trim(),
        bankName: _bankNameController.text.trim(),
        amount: widget.request.totalAmount,
        paymentMethod: _paymentMethod,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Receipt uploaded successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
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
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  void dispose() {
    _bankNameController.dispose();
    _accountNumberController.dispose();
    _transactionIdController.dispose();
    _senderNameController.dispose();
    super.dispose();
  }
}
