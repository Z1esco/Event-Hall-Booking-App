// ===========================================================================
// Become a host — multi-step flow (business → hall details → photos → docs)
// ===========================================================================

import 'dart:io';

import 'package:eventbookingapp/models/hall_listing_draft.dart';
import 'package:eventbookingapp/models/host_application.dart';
import 'package:eventbookingapp/services/host_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as p;

const int kMaxPdfBytes = 5 * 1024 * 1024;
const int kMaxHallTitleLength = 50;
const int kMaxHallPhotos = 8;
const double kMinPriceRm = 50;
const double kMaxPriceRm = 15000;

class ApplyHostScreen extends StatefulWidget {
  const ApplyHostScreen({Key? key}) : super(key: key);

  @override
  State<ApplyHostScreen> createState() => _ApplyHostScreenState();
}

class _ApplyHostScreenState extends State<ApplyHostScreen> {
  final _hostService = HostService();
  final _picker = ImagePicker();
  final _mapController = MapController();

  static const _accent = AppColors.primary;

  // —— Business (step 0) ——
  final _businessName = TextEditingController();
  final _businessType = TextEditingController();
  final _businessReg = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _businessDescription = TextEditingController();

  // —— Hall location (step 1) ——
  String _hallType = 'Wedding hall';
  final _placeAddress = TextEditingController();
  LatLng _pin = LatLng(3.1390, 101.6869);

  // —— Capacity & amenities (step 2) ——
  final _toiletCount = TextEditingController(text: '1');
  final _prayerRoomCount = TextEditingController(text: '0');
  final _maxGuests = TextEditingController(text: '50');
  final Set<String> _amenitiesSelected = {};

  // —— Photos (step 3) ——
  final List<File> _hallPhotos = [];

  // —— Listing copy & price (step 4) ——
  final _hallTitle = TextEditingController();
  final Set<String> _highlightsSelected = {};
  final _hallDescription = TextEditingController();
  double _weekdayPrice = 500;
  double _weekendPrice = 800;

  // —— Documents (step 5) ——
  File? _businessLicensePdf;
  File? _identificationPdf;

  String? _userId;
  String? _userName;
  String? _userEmail;

  int _step = 0;
  static const int _lastStep = 5;
  bool _submitting = false;

  static const _hallTypes = [
    'Wedding hall',
    'Conference hall',
    'Banquet / event hall',
    'Music / concert venue',
    'Multi-purpose hall',
    'Outdoor venue',
    'Other',
  ];

  static const _amenityOptions = [
    'Stage',
    'Sound system',
    'Air conditioning',
    'Free Wi‑Fi',
    'Utilities included',
    'Free parking',
    'Paid parking',
    'Kitchen / catering prep',
    'Dressing rooms',
  ];

  static const _highlightOptions = [
    'Family friendly',
    'Pet friendly',
    'Wheelchair accessible',
    'Parking on site',
    'Outdoor space',
    'Great for weddings',
  ];

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    _userId = await SharedpreferenceHelper().getUserId();
    _userName = await SharedpreferenceHelper().getUserName();
    _userEmail = await SharedpreferenceHelper().getUserEmail();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _mapController.dispose();
    _businessName.dispose();
    _businessType.dispose();
    _businessReg.dispose();
    _phone.dispose();
    _address.dispose();
    _city.dispose();
    _businessDescription.dispose();
    _placeAddress.dispose();
    _toiletCount.dispose();
    _prayerRoomCount.dispose();
    _maxGuests.dispose();
    _hallTitle.dispose();
    _hallDescription.dispose();
    super.dispose();
  }

  bool _validateStep(int s) {
    switch (s) {
      case 0:
        if (_businessName.text.trim().isEmpty ||
            _businessType.text.trim().isEmpty ||
            _phone.text.trim().isEmpty ||
            _address.text.trim().isEmpty ||
            _city.text.trim().isEmpty ||
            _businessDescription.text.trim().length < 30) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Please complete business details (description at least 30 characters).'),
            backgroundColor: Colors.red,
          ));
          return false;
        }
        return true;
      case 1:
        if (_placeAddress.text.trim().isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Add the hall address or area for your pin.'),
            backgroundColor: Colors.red,
          ));
          return false;
        }
        return true;
      case 2:
        if (int.tryParse(_toiletCount.text.trim()) == null ||
            int.tryParse(_prayerRoomCount.text.trim()) == null ||
            int.tryParse(_maxGuests.text.trim()) == null) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Enter valid numbers for capacity fields.'),
            backgroundColor: Colors.red,
          ));
          return false;
        }
        if (_amenitiesSelected.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Select at least one amenity your place offers.'),
            backgroundColor: Colors.orange,
          ));
          return false;
        }
        return true;
      case 3:
        if (_hallPhotos.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Add at least one photo of your hall (images only).'),
            backgroundColor: Colors.red,
          ));
          return false;
        }
        return true;
      case 4:
        if (_hallTitle.text.trim().isEmpty ||
            _hallTitle.text.trim().length > kMaxHallTitleLength) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Hall title is required and max $kMaxHallTitleLength characters.'),
            backgroundColor: Colors.red,
          ));
          return false;
        }
        if (_highlightsSelected.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Choose 1–2 highlights.'),
            backgroundColor: Colors.red,
          ));
          return false;
        }
        if (_hallDescription.text.trim().length < 20) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Describe your hall (at least 20 characters).'),
            backgroundColor: Colors.red,
          ));
          return false;
        }
        return true;
      case 5:
        if (_businessLicensePdf == null || _identificationPdf == null) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Upload both PDF documents (max 5 MB each).'),
            backgroundColor: Colors.red,
          ));
          return false;
        }
        return true;
      default:
        return true;
    }
  }

  void _goNext() {
    if (!_validateStep(_step)) return;
    if (_step < _lastStep) {
      setState(() => _step++);
    } else {
      _submit();
    }
  }

  void _goBack() {
    if (_step > 0) {
      setState(() => _step--);
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _useMyLocation() async {
    final perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.deniedForever ||
        perm == LocationPermission.denied) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Location permission is required to move the pin.'),
        ));
      }
      return;
    }
    final pos = await Geolocator.getCurrentPosition();
    final ll = LatLng(pos.latitude, pos.longitude);
    setState(() {
      _pin = ll;
      _mapController.move(ll, 15);
    });
  }

  Future<void> _pickHallImage(ImageSource source) async {
    if (_hallPhotos.length >= kMaxHallPhotos) return;
    final XFile? img = await _picker.pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 2000,
    );
    if (img == null) return;
    final lower = img.path.toLowerCase();
    final ext = p.extension(lower);
    if (ext != '.jpg' &&
        ext != '.jpeg' &&
        ext != '.png' &&
        ext != '.webp' &&
        ext != '.heic') {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Only image files are allowed (e.g. JPG, PNG).'),
          backgroundColor: Colors.red,
        ));
      }
      return;
    }
    setState(() => _hallPhotos.add(File(img.path)));
  }

  Future<void> _pickPdf(String which) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (result == null || result.files.isEmpty) return;
    final f = result.files.single;
    final path = f.path;
    if (path == null) return;
    final file = File(path);
    final size = f.size > 0 ? f.size : await file.length();
    if (size > kMaxPdfBytes) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('PDF must be 5 MB or smaller.'),
          backgroundColor: Colors.red,
        ));
      }
      return;
    }
    if (!path.toLowerCase().endsWith('.pdf')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Only PDF files are allowed.'),
          backgroundColor: Colors.red,
        ));
      }
      return;
    }
    setState(() {
      if (which == 'license') {
        _businessLicensePdf = file;
      } else {
        _identificationPdf = file;
      }
    });
  }

  Future<String> _uploadBytes(File file, String namePrefix, String ext) async {
    final safeExt = ext.startsWith('.') ? ext : '.$ext';
    final path =
        'host_applications/${_userId}_${namePrefix}_${DateTime.now().millisecondsSinceEpoch}$safeExt';
    final ref = FirebaseStorage.instance.ref(path);
    await ref.putFile(file);
    return ref.getDownloadURL();
  }

  Future<void> _submit() async {
    if (!_validateStep(5) || _userId == null) return;
    setState(() => _submitting = true);
    try {
      final photoUrls = <String>[];
      for (var i = 0; i < _hallPhotos.length; i++) {
        final url = await _uploadBytes(_hallPhotos[i], 'hall_img_$i', '.jpg');
        photoUrls.add(url);
      }

      final licenseUrl =
          await _uploadBytes(_businessLicensePdf!, 'biz_license', '.pdf');
      final idUrl =
          await _uploadBytes(_identificationPdf!, 'identification', '.pdf');

      final documents = [
        ApplicationDocument(
          type: 'businessLicense',
          url: licenseUrl,
          uploadedAt: DateTime.now(),
        ),
        ApplicationDocument(
          type: 'identification',
          url: idUrl,
          uploadedAt: DateTime.now(),
        ),
      ];

      final hallListing = HallListingDraft(
        hallType: _hallType,
        latitude: _pin.latitude,
        longitude: _pin.longitude,
        placeAddress: _placeAddress.text.trim(),
        toiletCount: int.parse(_toiletCount.text.trim()),
        prayerRoomCount: int.parse(_prayerRoomCount.text.trim()),
        maxGuests: int.parse(_maxGuests.text.trim()),
        amenities: _amenitiesSelected.toList(),
        photoUrls: photoUrls,
        hallTitle: _hallTitle.text.trim(),
        highlights: _highlightsSelected.take(2).toList(),
        hallDescription: _hallDescription.text.trim(),
        weekdayPriceRm: _weekdayPrice,
        weekendPriceRm: _weekendPrice,
      );

      final application = HostApplication(
        userId: _userId!,
        userName: _userName ?? 'Unknown',
        userEmail: _userEmail ?? '',
        phoneNumber: _phone.text.trim(),
        businessName: _businessName.text.trim(),
        businessType: _businessType.text.trim(),
        businessRegistration: _businessReg.text.trim().isEmpty
            ? null
            : _businessReg.text.trim(),
        address: _address.text.trim(),
        city: _city.text.trim(),
        description: _businessDescription.text.trim(),
        hallListing: hallListing,
        documents: documents,
        appliedAt: DateTime.now(),
      );

      await _hostService.createApplication(application);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Application submitted successfully!'),
          backgroundColor: Colors.green,
        ));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.red,
        ));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_userId == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: _accent)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_stepTitle),
        backgroundColor: _accent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _goBack,
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: (_step + 1) / (_lastStep + 1),
                  backgroundColor: Colors.grey.shade200,
                  color: _accent,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 6),
                Text(
                  'Step ${_step + 1} of ${_lastStep + 1}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: _buildStepBody(),
            ),
          ),
          _buildBottomBar(),
        ],
      ),
    );
  }

  String get _stepTitle {
    const titles = [
      'Business profile',
      'Hall type & location',
      'Space & amenities',
      'Photos',
      'Title & pricing',
      'Documents',
    ];
    return titles[_step];
  }

  Widget _buildStepBody() {
    switch (_step) {
      case 0:
        return _stepBusiness();
      case 1:
        return _stepHallLocation();
      case 2:
        return _stepCapacityAmenities();
      case 3:
        return _stepPhotos();
      case 4:
        return _stepTitlePrice();
      case 5:
        return _stepDocuments();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _stepBusiness() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _section('Tell us about your business'),
        const SizedBox(height: 12),
        _tf(_businessName, 'Business name', Icons.business),
        _tf(_businessType, 'Business type', Icons.category,
            hint: 'e.g. Event venue operator'),
        _tf(_businessReg, 'Registration number (optional)', Icons.numbers,
            required: false),
        _tf(_phone, 'Phone', Icons.phone, keyboard: TextInputType.phone),
        _tf(_address, 'Business address', Icons.location_on),
        _tf(_city, 'City', Icons.location_city),
        _tf(
          _businessDescription,
          'About your business',
          Icons.description,
          maxLines: 4,
          hint: 'Min. 30 characters — what you offer as a host.',
        ),
      ],
    );
  }

  Widget _stepHallLocation() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _section('What kind of hall are you listing?'),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _hallType,
          decoration: _inputDec('Hall type'),
          items: _hallTypes
              .map((t) => DropdownMenuItem(value: t, child: Text(t)))
              .toList(),
          onChanged: (v) => setState(() => _hallType = v ?? _hallTypes.first),
        ),
        const SizedBox(height: 20),
        _section('Pin your hall on the map'),
        const SizedBox(height: 8),
        SizedBox(
          height: 240,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _pin,
                initialZoom: 13,
                onTap: (tap, point) => setState(() => _pin = point),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.eventbookingapp',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _pin,
                      width: 48,
                      height: 48,
                      child: const Icon(Icons.location_pin,
                          color: Colors.red, size: 48),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _useMyLocation,
            icon: const Icon(Icons.my_location, color: _accent),
            label: const Text('Use my current location'),
          ),
        ),
        _tf(_placeAddress, 'Street / area (visible to guests)', Icons.place,
            hint: 'Matches or describes the pin location'),
      ],
    );
  }

  Widget _stepCapacityAmenities() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _section('Capacity'),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: _tf(_toiletCount, 'Toilets', Icons.wc,
                  keyboard: TextInputType.number)),
          const SizedBox(width: 12),
          Expanded(
              child: _tf(_prayerRoomCount, 'Prayer rooms', Icons.mosque,
                  keyboard: TextInputType.number)),
        ]),
        _tf(_maxGuests, 'Max guests', Icons.people,
            keyboard: TextInputType.number),
        const SizedBox(height: 16),
        _section('What your place offers'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _amenityOptions.map((a) {
            final sel = _amenitiesSelected.contains(a);
            return FilterChip(
              label: Text(a),
              selected: sel,
              onSelected: (v) {
                setState(() {
                  if (v) {
                    _amenitiesSelected.add(a);
                  } else {
                    _amenitiesSelected.remove(a);
                  }
                });
              },
              selectedColor: _accent.withValues(alpha: 0.2),
              checkmarkColor: _accent,
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _stepPhotos() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Add photos (JPG/PNG only). Up to $kMaxHallPhotos images. You can take a photo or pick from gallery.',
          style: TextStyle(color: Colors.grey.shade700, height: 1.4),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _submitting
                    ? null
                    : () => _pickHallImage(ImageSource.camera),
                icon: const Icon(Icons.camera_alt),
                label: const Text('Camera'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _submitting
                    ? null
                    : () => _pickHallImage(ImageSource.gallery),
                icon: const Icon(Icons.photo_library),
                label: const Text('Gallery'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_hallPhotos.isNotEmpty)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: _hallPhotos.length,
            itemBuilder: (ctx, i) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(_hallPhotos[i], fit: BoxFit.cover),
                  ),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: InkWell(
                      onTap: () =>
                          setState(() => _hallPhotos.removeAt(i)),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close,
                            color: Colors.white, size: 18),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _stepTitlePrice() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _hallTitle,
          maxLength: kMaxHallTitleLength,
          decoration: _inputDec('Hall listing title').copyWith(
            counterText: '${_hallTitle.text.length}/$kMaxHallTitleLength',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        _section('Highlights (choose up to 2)'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _highlightOptions.map((h) {
            final sel = _highlightsSelected.contains(h);
            return FilterChip(
              label: Text(h),
              selected: sel,
              onSelected: (v) {
                setState(() {
                  if (v) {
                    if (_highlightsSelected.length < 2) {
                      _highlightsSelected.add(h);
                    }
                  } else {
                    _highlightsSelected.remove(h);
                  }
                });
              },
              selectedColor: _accent.withValues(alpha: 0.2),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _hallDescription,
          maxLines: 5,
          decoration: _inputDec('Describe your hall'),
        ),
        const SizedBox(height: 20),
        Text('Weekday price (RM ${_weekdayPrice.round()})',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        Slider(
          value: _weekdayPrice.clamp(kMinPriceRm, kMaxPriceRm),
          min: kMinPriceRm,
          max: kMaxPriceRm,
          divisions: 149,
          label: 'RM ${_weekdayPrice.round()}',
          activeColor: _accent,
          onChanged: (v) => setState(() => _weekdayPrice = v),
        ),
        Text('Weekend price (RM ${_weekendPrice.round()})',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        Slider(
          value: _weekendPrice.clamp(kMinPriceRm, kMaxPriceRm),
          min: kMinPriceRm,
          max: kMaxPriceRm,
          divisions: 149,
          label: 'RM ${_weekendPrice.round()}',
          activeColor: _accent,
          onChanged: (v) => setState(() => _weekendPrice = v),
        ),
      ],
    );
  }

  Widget _stepDocuments() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Required documents: PDF only, maximum 5 MB each.',
          style: TextStyle(color: Colors.grey.shade800, fontSize: 15),
        ),
        const SizedBox(height: 16),
        _pdfTile(
          title: 'Business license or permit',
          file: _businessLicensePdf,
          onTap: () => _pickPdf('license'),
        ),
        const SizedBox(height: 12),
        _pdfTile(
          title: 'Identification',
          subtitle: 'Government ID (PDF)',
          file: _identificationPdf,
          onTap: () => _pickPdf('id'),
        ),
      ],
    );
  }

  Widget _pdfTile({
    required String title,
    String? subtitle,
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
              file != null ? Icons.picture_as_pdf : Icons.upload_file,
              color: file != null ? Colors.green : _accent,
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15)),
                  if (subtitle != null)
                    Text(subtitle,
                        style: TextStyle(
                            fontSize: 13, color: Colors.grey.shade600)),
                  if (file != null)
                    Text(
                      p.basename(file.path),
                      style: const TextStyle(fontSize: 12, color: Colors.green),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Row(
          children: [
            if (_step > 0)
              OutlinedButton(
                onPressed: _submitting ? null : () => setState(() => _step--),
                child: const Text('Back'),
              ),
            if (_step > 0) const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: _submitting ? null : _goNext,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _submitting
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _step == _lastStep ? 'Submit application' : 'Continue',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String t) => Text(
        t,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.bold,
          color: _accent,
        ),
      );

  InputDecoration _inputDec(String label) {
    return InputDecoration(
      labelText: label,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      filled: true,
      fillColor: Colors.grey.shade50,
    );
  }

  Widget _tf(
    TextEditingController c,
    String label,
    IconData icon, {
    String? hint,
    int maxLines = 1,
    TextInputType? keyboard,
    bool required = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        maxLines: maxLines,
        keyboardType: keyboard,
        decoration: _inputDec(label).copyWith(
          hintText: hint,
          prefixIcon: Icon(icon, color: _accent),
        ),
      ),
    );
  }
}
