import 'dart:io';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/services/user_display.dart';
import 'package:eventbookingapp/services/input_validation_service.dart';
import 'package:eventbookingapp/services/system_log_service.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

class CreateHall extends StatefulWidget {
  final String? existingHallId;
  final Map<String, dynamic>? existingHallData;

  const CreateHall({super.key, this.existingHallId, this.existingHallData});

  @override
  State<CreateHall> createState() => _CreateHallState();
}

class _CreateHallState extends State<CreateHall> {
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _picker = ImagePicker();

  // Controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  final TextEditingController _customAmenityController =
      TextEditingController();
  final TextEditingController _detailController = TextEditingController();

  // Data
  String? _hostId;
  String? _hostName;
  String? _hostEmail;
  List<File> _hallImages = [];
  List<String> _existingImageUrls = [];
  bool _isEditing = false;
  String _selectedCategory = 'Wedding';
  double _capacity = 300;
  double _toiletCount = 1;
  double _prayerHallCount = 0;
  double _babyRoomCount = 0;
  double _restRoomCount = 0;
  double _pricePerDay = 1500;

  LatLng _mapCenter = const LatLng(3.1390, 101.6869);
  LatLng? _selectedLocation;
  bool _isResolvingLocation = false;
  Timer? _locationDebounce;

  final List<String> _categories = [
    'Wedding',
    'Conference',
    'Music',
    'Party',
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
  final SystemLogService _logService = SystemLogService();

  @override
  void initState() {
    super.initState();
    _isEditing =
        widget.existingHallId != null && widget.existingHallData != null;
    if (_isEditing) {
      _loadExistingData();
    }
    _loadHostData();
  }

  void _loadExistingData() {
    final data = widget.existingHallData!;
    _nameController.text = data['name'] ?? '';
    _locationController.text = data['location'] ?? '';
    _detailController.text = data['detail'] ?? '';

    _pricePerDay = double.tryParse(
            (data['pricePerDay'] ?? data['price'] ?? '1500')
                .toString()
                .replaceAll(RegExp(r'[^0-9.]'), '')) ??
        1500.0;
    _capacity = double.tryParse((data['capacity'] ?? '300')
            .toString()
            .replaceAll(RegExp(r'[^0-9.]'), '')) ??
        300.0;

    if (data['category'] != null && _categories.contains(data['category'])) {
      _selectedCategory = data['category'];
    }

    if (data['amenities'] is List) {
      for (var amenity in data['amenities']) {
        if (!_availableAmen.contains(amenity)) {
          _availableAmen.add(amenity);
        }
        _selectedAmenities.add(amenity);
      }
    }

    if (data['latitude'] != null && data['longitude'] != null) {
      _selectedLocation = LatLng(data['latitude'], data['longitude']);
      _mapCenter = _selectedLocation!;
    }

    _toiletCount =
        double.tryParse((data['toiletCount'] ?? '1').toString()) ?? 1;
    _prayerHallCount = double.tryParse(
            (data['prayerHallCount'] ?? data['prayerRoomCount'] ?? '0')
                .toString()) ??
        0;
    _babyRoomCount =
        double.tryParse((data['babyRoomCount'] ?? '0').toString()) ?? 0;
    _restRoomCount = double.tryParse(
            (data['restRoomCount'] ?? data['restroomCount'] ?? '0')
                .toString()) ??
        0;

    if (data['images'] is List) {
      _existingImageUrls = List<String>.from(data['images']);
    } else if (data['image'] != null) {
      _existingImageUrls = [data['image']];
    }
  }

  Future<void> _loadHostData() async {
    _hostId = await SharedpreferenceHelper().getUserId();
    _hostName = await UserDisplay.preferredUsernameForCurrentUser() ??
        await SharedpreferenceHelper().getUserName();
    _hostEmail = await SharedpreferenceHelper().getUserEmail();
    if (mounted) setState(() {});
  }

  Future<void> _pickImages() async {
    final List<XFile> pickedFiles = await _picker.pickMultiImage(
      imageQuality: 82,
      maxWidth: 1600,
    );

    if (pickedFiles.isEmpty) return;

    final List<File> validImages = [];
    for (final image in pickedFiles) {
      final file = File(image.path);
      final fileSize = await file.length();
      if (fileSize <= 5 * 1024 * 1024) {
        validImages.add(file);
      }
    }

    if (validImages.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Selected images are too large. Max size is 5MB each.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    if (mounted) {
      setState(() {
        _hallImages = [..._hallImages, ...validImages];
      });
    }
  }

  void _removeImageAt(int index) {
    setState(() {
      _hallImages.removeAt(index);
    });
  }

  void _addCustomAmenity() {
    final validator = InputValidationService();
    final raw = _customAmenityController.text.trim();
    if (raw.isEmpty) return;

    final amenity = validator.sanitizeText(raw, maxLength: 40);
    if (amenity.isEmpty) return;

    setState(() {
      if (!_availableAmen.contains(amenity)) {
        _availableAmen.add(amenity);
      }
      if (!_selectedAmenities.contains(amenity)) {
        _selectedAmenities.add(amenity);
      }
      _customAmenityController.clear();
    });
  }

  void _scheduleLocationLookup(String input) {
    _locationDebounce?.cancel();
    if (input.trim().length < 3) return;
    _locationDebounce = Timer(const Duration(milliseconds: 650), () {
      _updateMapFromAddress(input.trim());
    });
  }

  Future<void> _updateMapFromAddress(String address) async {
    if (address.isEmpty) return;
    if (mounted) setState(() => _isResolvingLocation = true);
    try {
      final results = await locationFromAddress(address);
      if (results.isNotEmpty && mounted) {
        final first = results.first;
        setState(() {
          _selectedLocation = LatLng(first.latitude, first.longitude);
          _mapCenter = _selectedLocation!;
        });
      }
    } catch (_) {
      // Keep current map state if geocoding fails.
    } finally {
      if (mounted) setState(() => _isResolvingLocation = false);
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
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
              child: Row(
                children: [
                  IconButton(
                    iconSize: 22,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(
                      Icons.arrow_back,
                      color: colorScheme.onSurfaceVariant,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _isEditing ? 'Edit Hall' : 'Create New Hall',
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
                      child:
                          CircularProgressIndicator(color: colorScheme.primary),
                    )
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
                              onChanged: _scheduleLocationLookup,
                              validator: (v) => v!.isEmpty ? 'Required' : null,
                            ),
                            const SizedBox(height: 10),
                            _buildMapPreview(context),
                            const SizedBox(height: 15),
                            _buildSliderCard(
                              context,
                              icon: Icons.attach_money,
                              title: 'Price per day',
                              valueLabel: 'RM ${_pricePerDay.round()}',
                              min: 100,
                              max: 20000,
                              value: _pricePerDay,
                              divisions: 199,
                              onChanged: (value) {
                                setState(() => _pricePerDay = value);
                              },
                            ),
                            const SizedBox(height: 15),
                            _buildSliderCard(
                              context,
                              icon: Icons.people,
                              title: 'Capacity',
                              valueLabel: '${_capacity.round()} guests',
                              min: 10,
                              max: 3000,
                              value: _capacity,
                              divisions: 299,
                              onChanged: (value) {
                                setState(() => _capacity = value);
                              },
                            ),
                            const SizedBox(height: 15),
                            _buildSliderCard(
                              context,
                              icon: Icons.wc_outlined,
                              title: 'Toilets',
                              valueLabel: '${_toiletCount.round()} rooms',
                              min: 0,
                              max: 20,
                              value: _toiletCount,
                              divisions: 20,
                              onChanged: (value) {
                                setState(() => _toiletCount = value);
                              },
                            ),
                            const SizedBox(height: 15),
                            _buildSliderCard(
                              context,
                              icon: Icons.mosque_outlined,
                              title: 'Prayer halls',
                              valueLabel: '${_prayerHallCount.round()} rooms',
                              min: 0,
                              max: 20,
                              value: _prayerHallCount,
                              divisions: 20,
                              onChanged: (value) {
                                setState(() => _prayerHallCount = value);
                              },
                            ),
                            const SizedBox(height: 15),
                            _buildSliderCard(
                              context,
                              icon: Icons.child_care_outlined,
                              title: 'Baby rooms',
                              valueLabel: '${_babyRoomCount.round()} rooms',
                              min: 0,
                              max: 20,
                              value: _babyRoomCount,
                              divisions: 20,
                              onChanged: (value) {
                                setState(() => _babyRoomCount = value);
                              },
                            ),
                            const SizedBox(height: 15),
                            _buildSliderCard(
                              context,
                              icon: Icons.meeting_room_outlined,
                              title: 'Rest rooms',
                              valueLabel: '${_restRoomCount.round()} rooms',
                              min: 0,
                              max: 20,
                              value: _restRoomCount,
                              divisions: 20,
                              onChanged: (value) {
                                setState(() => _restRoomCount = value);
                              },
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Hall Photos (${_existingImageUrls.length + _hallImages.length}/3 minimum)',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 130,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _existingImageUrls.length + _hallImages.length + 1,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              if (index == _existingImageUrls.length + _hallImages.length) {
                return InkWell(
                  onTap: _pickImages,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: 120,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(14),
                      border:
                          Border.all(color: Colors.grey.shade300, width: 1.6),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_photo_alternate,
                            size: 34, color: Colors.grey.shade500),
                        const SizedBox(height: 6),
                        Text(
                          'Add photos',
                          style: TextStyle(
                              color: Colors.grey.shade700, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final isExisting = index < _existingImageUrls.length;
              final imageWidget = isExisting
                  ? Image.network(_existingImageUrls[index],
                      width: 120, height: 130, fit: BoxFit.cover)
                  : Image.file(_hallImages[index - _existingImageUrls.length],
                      width: 120, height: 130, fit: BoxFit.cover);

              return Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: imageWidget,
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          if (isExisting) {
                            _existingImageUrls.removeAt(index);
                          } else {
                            _removeImageAt(index - _existingImageUrls.length);
                          }
                        });
                      },
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close,
                            color: Colors.white, size: 16),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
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
    ValueChanged<String>? onChanged,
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
      onChanged: onChanged,
    );
  }

  Widget _buildSliderCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String valueLabel,
    required double min,
    required double max,
    required double value,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                valueLabel,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          Slider(
            min: min,
            max: max,
            value: value.clamp(min, max),
            divisions: divisions,
            label: valueLabel,
            activeColor: AppColors.primary,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildMapPreview(BuildContext context) {
    return Container(
      height: 220,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCenter: _mapCenter,
              initialZoom: 13,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.eventbookingapp',
              ),
              if (_selectedLocation != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _selectedLocation!,
                      width: 45,
                      height: 45,
                      child: const Icon(
                        Icons.location_on,
                        color: Colors.red,
                        size: 36,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (_isResolvingLocation)
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    ),
                    SizedBox(width: 8),
                    Text('Finding place...',
                        style: TextStyle(color: Colors.white, fontSize: 12)),
                  ],
                ),
              ),
            ),
        ],
      ),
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
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _customAmenityController,
                decoration: InputDecoration(
                  hintText: 'Add your own amenity',
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onSubmitted: (_) => _addCustomAmenity(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _addCustomAmenity,
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              child: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 8,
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
            : Text(_isEditing ? 'Save Changes' : 'Create Hall',
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white)),
      ),
    );
  }

  Future<void> _submitHall() async {
    if (!_formKey.currentState!.validate()) return;
    if (_existingImageUrls.length + _hallImages.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please upload at least 3 hall photos')),
      );
      return;
    }

    if (_locationController.text.trim().length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid location')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final List<String> imageUrls = List.from(_existingImageUrls);
      for (int i = 0; i < _hallImages.length; i++) {
        final fileName =
            'halls/$_hostId/${DateTime.now().millisecondsSinceEpoch}_$i.jpg';
        final ref = FirebaseStorage.instance.ref(fileName);
        await ref.putFile(_hallImages[i]);
        imageUrls.add(await ref.getDownloadURL());
      }

      // Issue 12: Sanitize inputs before storing
      final validator = InputValidationService();
      String sanitizedName =
          validator.sanitizeText(_nameController.text, maxLength: 200);
      String sanitizedLocation =
          validator.sanitizeText(_locationController.text, maxLength: 200);
      String sanitizedDetail =
          validator.sanitizeText(_detailController.text, maxLength: 2000);
      final selectedAmenities = _selectedAmenities
          .map((a) => validator.sanitizeText(a, maxLength: 40))
          .where((a) => a.isNotEmpty)
          .toSet()
          .toList();

      final priceValue = _pricePerDay.round();
      final capacityValue = _capacity.round();
      final toiletValue = _toiletCount.round();
      final prayerHallValue = _prayerHallCount.round();
      final babyRoomValue = _babyRoomCount.round();
      final restRoomValue = _restRoomCount.round();

      // Create hall document
      Map<String, dynamic> hallData = {
        'ownerId': _hostId,
        'ownerName': _hostName,
        'ownerEmail': _hostEmail,
        'name': sanitizedName,
        'location': sanitizedLocation,
        'price': '$priceValue',
        'pricePerDay': priceValue,
        'capacity': capacityValue,
        'toiletCount': toiletValue,
        'prayerRoomCount': prayerHallValue,
        'babyRoomCount': babyRoomValue,
        'restroomCount': restRoomValue,
        'category': _selectedCategory,
        'detail': sanitizedDetail,
        'image': imageUrls.first,
        'images': imageUrls,
        'amenities': selectedAmenities,
        if (_selectedLocation != null) 'latitude': _selectedLocation!.latitude,
        if (_selectedLocation != null)
          'longitude': _selectedLocation!.longitude,
        'bookedDates': [],
        'unavailableDates': [],
        'isActive': true,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'keywords': sanitizedName.isNotEmpty
            ? sanitizedName
                .toLowerCase()
                .split(RegExp(r'\s+'))
                .where((w) => w.isNotEmpty)
                .toList()
            : [],
        'ListingDate': DateFormat('yyyy-MM-dd').format(DateTime.now()),
      };

      if (_isEditing) {
        hallData.remove('createdAt');
        hallData.remove('ownerId');
        hallData.remove('ownerName');
        hallData.remove('ownerEmail');
        hallData.remove('bookedDates');
        hallData.remove('unavailableDates');
        hallData.remove('isActive');

        await FirebaseFirestore.instance
            .collection('HallList')
            .doc(widget.existingHallId)
            .update(hallData);

        await _logService.logAction(
          category: LogCategory.hall,
          action: 'hall_updated',
          performedBy: (_hostId ?? 'unknown'),
          details: {
            'hallId': widget.existingHallId,
            'hallName': sanitizedName,
          },
        );
      } else {
        final createdHallRef = await FirebaseFirestore.instance
            .collection('HallList')
            .add(hallData);

        await _logService.logAction(
          category: LogCategory.hall,
          action: 'hall_added',
          performedBy: (_hostId ?? 'unknown'),
          details: {
            'hallId': createdHallRef.id,
            'hallName': sanitizedName,
          },
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(_isEditing
                  ? 'Hall updated successfully!'
                  : 'Hall created successfully!'),
              backgroundColor: Colors.green),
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
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _locationController.dispose();
    _customAmenityController.dispose();
    _detailController.dispose();
    _locationDebounce?.cancel();
    super.dispose();
  }
}
