import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/services/input_validation_service.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

class CreateHall extends StatefulWidget {
  const CreateHall({Key? key}) : super(key: key);

  @override
  State<CreateHall> createState() => _CreateHallState();
}

class _CreateHallState extends State<CreateHall> {
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _picker = ImagePicker();

  // Controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _capacityController = TextEditingController();
  final TextEditingController _detailController = TextEditingController();

  // Data
  String? _hostId;
  String? _hostName;
  String? _hostEmail;
  File? _hallImage;
  String _selectedCategory = 'Wedding';
  final List<String> _categories = [
    'Wedding',
    'Birthday',
    'Corporate',
    'Concert',
    'Conference',
    'Other'
  ];
  final List<String> _selectedAmenities = [];
  final List<String> _availableAmen = [
    'WiFi',
    'AC',
    'Parking',
    'Catering',
    'Sound System',
    'Projector',
    'Stage'
  ];
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadHostData();
  }

  Future<void> _loadHostData() async {
    _hostId = await SharedpreferenceHelper().getUserId();
    _hostName = await SharedpreferenceHelper().getUserName();
    _hostEmail = await SharedpreferenceHelper().getUserEmail();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create New Hall'),
        backgroundColor: AppColors.primary,
      ),
      body: _hostId == null
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildImagePicker(),
                    const SizedBox(height: 25),
                    _buildTextField(
                      controller: _nameController,
                      label: 'Hall Name',
                      hint: 'Grand Ballroom',
                      icon: Icons.business,
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _locationController,
                      label: 'Location',
                      hint: 'Downtown, New York',
                      icon: Icons.location_on,
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _priceController,
                      label: 'Price (per day)',
                      hint: '5000',
                      icon: Icons.attach_money,
                      keyboardType: TextInputType.number,
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _capacityController,
                      label: 'Capacity',
                      hint: '500',
                      icon: Icons.people,
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 15),
                    _buildCategoryDropdown(),
                    const SizedBox(height: 15),
                    _buildAmenitiesSection(),
                    const SizedBox(height: 15),
                    _buildTextField(
                      controller: _detailController,
                      label: 'Description',
                      hint: 'Describe your hall...',
                      icon: Icons.description,
                      maxLines: 4,
                      validator: (v) =>
                          v!.length < 30 ? 'Min 30 characters' : null,
                    ),
                    const SizedBox(height: 30),
                    _buildSubmitButton(),
                  ],
                ),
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
        child: _hallImage != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Image.file(_hallImage!, fit: BoxFit.cover),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_photo_alternate,
                      size: 60, color: Colors.grey.shade400),
                  const SizedBox(height: 10),
                  Text('Tap to add hall photo',
                      style: TextStyle(color: Colors.grey.shade600)),
                ],
              ),
      ),
    );
  }

  Future<void> _pickImage() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      // Issue 13: Validate image file size (max 5MB)
      final file = File(image.path);
      final fileSize = await file.length();
      if (fileSize > 5 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Image is too large. Maximum size is 5MB.'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }
      setState(() {
        _hallImage = file;
      });
    }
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
        prefixIcon: Icon(icon, color: AppColors.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
      keyboardType: keyboardType,
      maxLines: maxLines,
      validator: validator,
    );
  }

  Widget _buildCategoryDropdown() {
    return DropdownButtonFormField<String>(
      initialValue: _selectedCategory,
      decoration: InputDecoration(
        labelText: 'Category',
        prefixIcon: const Icon(Icons.category, color: AppColors.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
      items: _categories
          .map((cat) => DropdownMenuItem(value: cat, child: Text(cat)))
          .toList(),
      onChanged: (value) => setState(() => _selectedCategory = value!),
    );
  }

  Widget _buildAmenitiesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Amenities',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          children: _availableAmen.map((amenity) {
            bool isSelected = _selectedAmenities.contains(amenity);
            return FilterChip(
              label: Text(amenity),
              selected: isSelected,
              onSelected: (selected) {
                setState(() {
                  if (selected) {
                    _selectedAmenities.add(amenity);
                  } else {
                    _selectedAmenities.remove(amenity);
                  }
                });
              },
              selectedColor: AppColors.primary.withValues(alpha: 0.3),
              checkmarkColor: AppColors.primary,
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton(
        onPressed: _isSubmitting ? null : _submitHall,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: _isSubmitting
            ? const CircularProgressIndicator(color: Colors.white)
            : const Text('Create Hall',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white)),
      ),
    );
  }

  Future<void> _submitHall() async {
    if (!_formKey.currentState!.validate()) return;
    if (_hallImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add a hall image')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      // Upload image
      String fileName =
          'halls/$_hostId/${DateTime.now().millisecondsSinceEpoch}.jpg';
      Reference ref = FirebaseStorage.instance.ref(fileName);
      await ref.putFile(_hallImage!);
      String imageUrl = await ref.getDownloadURL();

      // Issue 12: Sanitize inputs before storing
      final validator = InputValidationService();
      String sanitizedName = validator.sanitizeText(_nameController.text, maxLength: 200);
      String sanitizedLocation = validator.sanitizeText(_locationController.text, maxLength: 200);
      String sanitizedDetail = validator.sanitizeText(_detailController.text, maxLength: 2000);

      // Create hall document
      Map<String, dynamic> hallData = {
        'ownerId': _hostId,
        'ownerName': _hostName,
        'ownerEmail': _hostEmail,
        'name': sanitizedName,
        'Name': sanitizedName,
        'location': sanitizedLocation,
        'Location': sanitizedLocation,
        'price': _priceController.text.trim(),
        'Price': _priceController.text.trim(),
        'capacity': int.tryParse(_capacityController.text) ?? 0,
        'category': _selectedCategory,
        'Category': _selectedCategory,
        'detail': sanitizedDetail,
        'Detail': sanitizedDetail,
        'image': imageUrl,
        'Image': imageUrl,
        'amenities': _selectedAmenities,
        'bookedDates': [],
        'unavailableDates': [],
        'isActive': true,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'SearchKey': sanitizedName.isNotEmpty ? sanitizedName.substring(0, 1).toUpperCase() : '',
        'UpdatedName': sanitizedName.toUpperCase(),
        'ListingDate': DateFormat('yyyy-MM-dd').format(DateTime.now()),
      };

      await FirebaseFirestore.instance.collection('HallList').add(hallData);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Hall created successfully!'),
              backgroundColor: Colors.green),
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
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _locationController.dispose();
    _priceController.dispose();
    _capacityController.dispose();
    _detailController.dispose();
    super.dispose();
  }
}
