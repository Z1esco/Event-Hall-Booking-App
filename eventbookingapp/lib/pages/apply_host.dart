import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:eventbookingapp/models/host_application.dart';
import 'package:eventbookingapp/services/host_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';

class ApplyHostScreen extends StatefulWidget {
  const ApplyHostScreen({Key? key}) : super(key: key);

  @override
  State<ApplyHostScreen> createState() => _ApplyHostScreenState();
}

class _ApplyHostScreenState extends State<ApplyHostScreen> {
  final _formKey = GlobalKey<FormState>();
  final HostService _hostService = HostService();
  final ImagePicker _picker = ImagePicker();

  // Form controllers
  final TextEditingController _businessNameController = TextEditingController();
  final TextEditingController _businessTypeController = TextEditingController();
  final TextEditingController _businessRegController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _cityController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  // User data
  String? _userId;
  String? _userName;
  String? _userEmail;

  // Document uploads
  File? _businessLicenseFile;
  File? _identificationFile;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    _userId = await SharedpreferenceHelper().getUserId();
    _userName = await SharedpreferenceHelper().getUserName();
    _userEmail = await SharedpreferenceHelper().getUserEmail();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Become a Host'),
        backgroundColor: const Color(0xff6351ec),
        elevation: 0,
      ),
      body: _userId == null
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20.0),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSectionHeader('Business Information'),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _businessNameController,
                      label: 'Business Name',
                      hint: 'e.g., Grand Events LLC',
                      icon: Icons.business,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Business name is required';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _businessTypeController,
                      label: 'Business Type',
                      hint: 'e.g., Event Venue, Catering',
                      icon: Icons.category,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Business type is required';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _businessRegController,
                      label: 'Business Registration Number (Optional)',
                      hint: 'Tax ID or Registration Number',
                      icon: Icons.numbers,
                    ),
                    const SizedBox(height: 25),
                    _buildSectionHeader('Contact Information'),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _phoneController,
                      label: 'Phone Number',
                      hint: '+1 234 567 8900',
                      icon: Icons.phone,
                      keyboardType: TextInputType.phone,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Phone number is required';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _addressController,
                      label: 'Business Address',
                      hint: '123 Main Street',
                      icon: Icons.location_on,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Address is required';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _cityController,
                      label: 'City',
                      hint: 'New York',
                      icon: Icons.location_city,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'City is required';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 25),
                    _buildSectionHeader('Description'),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _descriptionController,
                      label: 'Tell us about your business',
                      hint: 'We specialize in luxury event venues...',
                      icon: Icons.description,
                      maxLines: 4,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Description is required';
                        }
                        if (value.trim().length < 50) {
                          return 'Please provide at least 50 characters';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 25),
                    _buildSectionHeader('Required Documents'),
                    const SizedBox(height: 15),
                    _buildDocumentUpload(
                      title: 'Business License',
                      subtitle: 'Upload your business license or permit',
                      file: _businessLicenseFile,
                      onTap: () => _pickDocument('businessLicense'),
                    ),
                    const SizedBox(height: 15),
                    _buildDocumentUpload(
                      title: 'Identification',
                      subtitle: 'Driver\'s license or passport (Encrypted)',
                      file: _identificationFile,
                      onTap: () => _pickDocument('identification'),
                    ),
                    const SizedBox(height: 30),
                    _buildSubmitButton(),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: Color(0xff6351ec),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: const Color(0xff6351ec)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.grey),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xff6351ec), width: 2),
        ),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
      keyboardType: keyboardType,
      maxLines: maxLines,
      validator: validator,
    );
  }

  Widget _buildDocumentUpload({
    required String title,
    required String subtitle,
    required File? file,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(12),
          color: file != null ? Colors.green.shade50 : Colors.grey.shade50,
        ),
        child: Row(
          children: [
            Icon(
              file != null ? Icons.check_circle : Icons.upload_file,
              color: file != null ? Colors.green : const Color(0xff6351ec),
              size: 40,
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
                    file != null ? 'Document uploaded ✓' : subtitle,
                    style: TextStyle(
                      fontSize: 14,
                      color: file != null ? Colors.green : Colors.grey.shade600,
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

  Future<void> _pickDocument(String type) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );

      if (image != null) {
        File file = File(image.path);
        setState(() {
          if (type == 'businessLicense') {
            _businessLicenseFile = file;
          } else if (type == 'identification') {
            _identificationFile = file;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error picking image: $e')),
        );
      }
    }
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton(
        onPressed: _isSubmitting ? null : _submitApplication,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xff6351ec),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 2,
        ),
        child: _isSubmitting
            ? const CircularProgressIndicator(color: Colors.white)
            : const Text(
                'Submit Application',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
      ),
    );
  }

  Future<void> _submitApplication() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_businessLicenseFile == null || _identificationFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please upload all required documents'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      // Upload documents to Firebase Storage
      List<ApplicationDocument> documents = [];

      // Upload business license
      String bizLicenseUrl = await _uploadDocument(
        _businessLicenseFile!,
        'businessLicense',
      );
      documents.add(ApplicationDocument(
        type: 'businessLicense',
        url: bizLicenseUrl,
        uploadedAt: DateTime.now(),
      ));

      // Upload identification
      String idUrl = await _uploadDocument(
        _identificationFile!,
        'identification',
      );
      documents.add(ApplicationDocument(
        type: 'identification',
        url: idUrl,
        uploadedAt: DateTime.now(),
      ));

      // Create application
      HostApplication application = HostApplication(
        userId: _userId!,
        userName: _userName ?? 'Unknown',
        userEmail: _userEmail ?? '',
        phoneNumber: _phoneController.text.trim(),
        businessName: _businessNameController.text.trim(),
        businessType: _businessTypeController.text.trim(),
        businessRegistration: _businessRegController.text.trim().isNotEmpty
            ? _businessRegController.text.trim()
            : null,
        address: _addressController.text.trim(),
        city: _cityController.text.trim(),
        description: _descriptionController.text.trim(),
        documents: documents,
        appliedAt: DateTime.now(),
      );

      // Submit to Firestore
      await _hostService.createApplication(application);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Application submitted successfully!'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );

        // Navigate back
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error submitting application: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  Future<String> _uploadDocument(File file, String type) async {
    try {
      String fileName =
          'host_applications/${_userId}_${type}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      Reference ref = FirebaseStorage.instance.ref(fileName);
      await ref.putFile(file);
      return await ref.getDownloadURL();
    } catch (e) {
      throw Exception('Failed to upload document: $e');
    }
  }

  @override
  void dispose() {
    _businessNameController.dispose();
    _businessTypeController.dispose();
    _businessRegController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }
}
