import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:eventbookingapp/models/booking_request.dart';
import 'package:eventbookingapp/services/receipt_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

class UploadReceiptPage extends StatefulWidget {
  final BookingRequest request;

  const UploadReceiptPage({Key? key, required this.request}) : super(key: key);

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
    _userName = await SharedpreferenceHelper().getUserName();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Upload Payment Receipt'),
        backgroundColor: AppColors.primary,
      ),
      body: _userId == null
          ? const Center(child: CircularProgressIndicator())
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
                      label: 'Account Number (Encrypted)',
                      hint: 'This will be encrypted',
                      icon: Icons.credit_card,
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                      obscureText: true,
                    ),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _transactionIdController,
                      label: 'Transaction ID (Encrypted)',
                      hint: 'This will be encrypted',
                      icon: Icons.receipt_long,
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _senderNameController,
                      label: 'Sender Name (Encrypted)',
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
    return Card(
      color: AppColors.primary.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.request.hallName,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text('Date: ${widget.request.requestedDateDisplay}'),
            const SizedBox(height: 4),
            Text(
              'Amount: \$${widget.request.totalAmount.toStringAsFixed(2)}',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePicker() {
    return InkWell(
      onTap: _pickImage,
      child: Container(
        height: 200,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.grey.shade300, width: 2),
        ),
        child: _receiptImage != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Image.file(_receiptImage!, fit: BoxFit.cover),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.camera_alt, size: 60, color: Colors.grey.shade400),
                  const SizedBox(height: 10),
                  Text(
                    'Tap to upload receipt image',
                    style: TextStyle(color: Colors.grey.shade600),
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
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: AppColors.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
      obscureText: obscureText,
      validator: validator,
    );
  }

  Widget _buildPaymentMethodDropdown() {
    return DropdownButtonFormField<String>(
      initialValue: _paymentMethod,
      decoration: InputDecoration(
        labelText: 'Payment Method',
        prefixIcon: const Icon(Icons.payment, color: AppColors.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
      items: _paymentMethods
          .map((method) => DropdownMenuItem(value: method, child: Text(method)))
          .toList(),
      onChanged: (value) => setState(() => _paymentMethod = value!),
    );
  }

  Widget _buildSecurityNote() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.security, color: Colors.green.shade700),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Your sensitive information (account number, transaction ID, sender name) will be encrypted before storage.',
              style: TextStyle(
                color: Colors.green.shade700,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton(
        onPressed: _isUploading ? null : _uploadReceipt,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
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
