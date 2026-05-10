// ===========================================================================
// Become a host — multi-step flow (business → hall details → photos → docs)
// ===========================================================================

import 'dart:io';
import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:eventbookingapp/models/hall_listing_draft.dart';
import 'package:eventbookingapp/models/host_application.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/firebase_host_verification_service.dart'
    show FirebaseHostVerificationService, HostVerificationNotPassedException;
import 'package:eventbookingapp/services/host_ml_verification_service.dart';
import 'package:eventbookingapp/services/host_service.dart';
import 'package:eventbookingapp/services/role_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/pages/verify_account.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as p;

const int kMaxPdfBytes = 5 * 1024 * 1024;
const int kMinPhotoBytes = 50 * 1024;
const int kMaxPhotoBytes = 10 * 1024 * 1024;
const int kMaxHallTitleLength = 50;
const int kMaxHallPhotos = 8;
const int kMaxIdImages = 2;
const int kMaxHighlightWords = 4;
const int kMaxHighlightLength = 40;
const double kMinPriceRm = 50;
const double kMaxPriceRm = 15000;
const bool kRequirePhoneVerificationForHostApply = false;

class ApplyHostScreen extends StatefulWidget {
  const ApplyHostScreen({Key? key}) : super(key: key);

  @override
  State<ApplyHostScreen> createState() => _ApplyHostScreenState();
}

class _ApplyHostScreenState extends State<ApplyHostScreen> {
  final _hostService = HostService();
  final _roleService = RoleService();
  final _picker = ImagePicker();
  final _mapController = MapController();

  static const _accent = AppColors.primary;

  // —— Business (step 0) ——
  final _businessName = TextEditingController();
  final _businessType = TextEditingController();
  final _businessReg = TextEditingController();
  final _phone = TextEditingController();
  final _countryCode = TextEditingController(text: '+60');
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
  final _customHighlight = TextEditingController();
  final _hallDescription = TextEditingController();
  double _weekdayPrice = 500;
  double _weekendPrice = 800;

  // —— Documents (step 5) ——
  File? _businessLicensePdf;
  File? _idCardPdf;
  final List<File> _idCardImages = [];
  File? _selfieImage;

  String? _userId;
  String? _userName;
  String? _userEmail;

  int _step = 0;
  static const int _lastStep = 5;
  bool _submitting = false;
  Timer? _addressSearchDebounce;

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
    final firebaseUser = FirebaseAuth.instance.currentUser;

    // Prefer the currently signed-in Firebase user; shared prefs can be stale.
    _userId = firebaseUser?.uid ?? await SharedpreferenceHelper().getUserId();
    _userName = firebaseUser?.displayName ??
        await SharedpreferenceHelper().getUserName();
    _userEmail =
        firebaseUser?.email ?? await SharedpreferenceHelper().getUserEmail();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _addressSearchDebounce?.cancel();
    _mapController.dispose();
    _businessName.dispose();
    _businessType.dispose();
    _businessReg.dispose();
    _countryCode.dispose();
    _phone.dispose();
    _address.dispose();
    _city.dispose();
    _businessDescription.dispose();
    _placeAddress.dispose();
    _toiletCount.dispose();
    _prayerRoomCount.dispose();
    _maxGuests.dispose();
    _hallTitle.dispose();
    _customHighlight.dispose();
    _hallDescription.dispose();
    super.dispose();
  }

  String _normalizeHighlight(String input) {
    final trimmed = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (trimmed.isEmpty) return '';
    return trimmed[0].toUpperCase() + trimmed.substring(1);
  }

  int _wordCount(String text) {
    if (text.trim().isEmpty) return 0;
    return text.trim().split(RegExp(r'\s+')).length;
  }

  void _addCustomHighlight() {
    final normalized = _normalizeHighlight(_customHighlight.text);
    final words = _wordCount(normalized);

    if (normalized.isEmpty) return;
    if (words > kMaxHighlightWords) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          'Custom highlight can be at most $kMaxHighlightWords words.',
        ),
        backgroundColor: Colors.red,
      ));
      return;
    }
    if (normalized.length > kMaxHighlightLength) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          'Custom highlight can be at most $kMaxHighlightLength characters.',
        ),
        backgroundColor: Colors.red,
      ));
      return;
    }
    if (_highlightsSelected.length >= 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('You can only choose up to 2 highlights.'),
        backgroundColor: Colors.orange,
      ));
      return;
    }

    setState(() {
      _highlightsSelected.add(normalized);
      _customHighlight.clear();
    });
  }

  bool _validateStep(int s) {
    switch (s) {
      case 0:
        if (_businessName.text.trim().isEmpty ||
            _businessType.text.trim().isEmpty ||
            _countryCode.text.trim().isEmpty ||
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
        if (_businessLicensePdf == null) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Upload your business license PDF (max 5 MB).'),
            backgroundColor: Colors.red,
          ));
          return false;
        }
        final hasIdImages = _idCardImages.isNotEmpty;
        final hasIdPdf = _idCardPdf != null;

        if (!hasIdImages && !hasIdPdf) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Upload ID proof: either ID images or one ID PDF.'),
            backgroundColor: Colors.red,
          ));
          return false;
        }

        if (hasIdImages && _selfieImage == null) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Add a clear selfie for automated image checks.'),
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

  Future<void> _moveMapToTypedAddress() async {
    final query = _placeAddress.text.trim();
    if (query.isEmpty) return;

    try {
      final locations = await locationFromAddress(query);
      if (locations.isEmpty) return;

      final first = locations.first;
      final target = LatLng(first.latitude, first.longitude);
      if (!mounted) return;
      setState(() {
        _pin = target;
      });
      _mapController.move(target, 15);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not find that place. Try a fuller address.'),
        backgroundColor: Colors.orange,
      ));
    }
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

    final file = File(img.path);
    final size = await file.length();
    if (size < kMinPhotoBytes || size > kMaxPhotoBytes) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            'Photo size must be between ${kMinPhotoBytes ~/ 1024} KB and ${kMaxPhotoBytes ~/ (1024 * 1024)} MB.',
          ),
          backgroundColor: Colors.red,
        ));
      }
      return;
    }

    setState(() => _hallPhotos.add(file));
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
      } else if (which == 'id_pdf') {
        _idCardPdf = file;
      }
    });
  }

  Future<void> _pickVerificationImage({
    required String which,
    required ImageSource source,
  }) async {
    if (which == 'id' && _idCardImages.length >= kMaxIdImages) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('You can upload up to 2 ID images.'),
          backgroundColor: Colors.orange,
        ));
      }
      return;
    }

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

    final file = File(img.path);
    final size = await file.length();
    if (size < kMinPhotoBytes || size > kMaxPhotoBytes) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            'Photo size must be between ${kMinPhotoBytes ~/ 1024} KB and ${kMaxPhotoBytes ~/ (1024 * 1024)} MB.',
          ),
          backgroundColor: Colors.red,
        ));
      }
      return;
    }

    setState(() {
      if (which == 'id') {
        _idCardImages.add(file);
      } else {
        _selfieImage = file;
      }
    });
  }

  Future<String> _uploadBytes(File file, String namePrefix, String ext) async {
    final safeExt = ext.startsWith('.') ? ext : '.$ext';

    final firebaseUser = FirebaseAuth.instance.currentUser;
    if (firebaseUser == null || _userId == null) {
      throw Exception(
        'Please sign in again. Storage upload requires an authenticated Firebase user.',
      );
    }

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final bool sensitivePrefix = namePrefix.contains('license') ||
        namePrefix.contains('identification') ||
        namePrefix.contains('selfie');
    final objectName = sensitivePrefix
        ? EncryptionService().hash('$_userId:$namePrefix:$timestamp')
        : '${namePrefix}_$timestamp';
    final path = 'host_applications/$_userId/$objectName$safeExt';
    debugPrint('[StorageUpload] uid=$_userId path=$path');
    final ref = FirebaseStorage.instance.ref(path);
    try {
      await ref.putFile(file);
      return await ref.getDownloadURL();
    } catch (e) {
      final msg = e.toString();
      final msgLower = msg.toLowerCase();
      final isPermissionDenied = msgLower.contains('permission') ||
          msgLower.contains('unauthorized') ||
          msgLower.contains('storage/unauthorized') ||
          msgLower.contains('storage/permission-denied') ||
          msgLower.contains('unauthenticated');

      if (isPermissionDenied) {
        final uid = firebaseUser.uid;
        debugPrint(
            '[StorageUpload] PERMISSION DENIED uid=$uid path=$path error=$msg');
        throw Exception(
          "Can't upload files to Firebase Storage (auth uid: $uid). Path: `$path`. $msg\n\nUpdate Storage rules so `host_applications/**` allows `request.auth != null`.",
        );
      }

      debugPrint(
          '[StorageUpload] upload failed uid=$_userId path=$path error=$msg');
      throw Exception('Storage upload failed: $msg');
    }
  }

  String get _fullPhoneNumber {
    final cc = _countryCode.text.trim();
    final phone = _phone.text.trim();
    if (phone.startsWith('+')) return phone;
    if (cc.isEmpty) return phone;
    return '$cc$phone';
  }

  Future<void> _submit() async {
    final firebaseUser = FirebaseAuth.instance.currentUser;
    if (firebaseUser == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('Please sign in again to submit your host application.'),
          backgroundColor: Colors.red,
        ));
      }
      return;
    }

    // Ensure we use the authenticated user's uid for Storage paths.
    _userId = firebaseUser.uid;

    if (!_validateStep(5) || _userId == null) return;

    try {
      await firebaseUser.reload();
    } catch (_) {}
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null || !currentUser.emailVerified) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text(
          'Verify your email before becoming a host. Open the verification page to continue.',
        ),
        duration: const Duration(seconds: 1),
        backgroundColor: Colors.red,
        action: SnackBarAction(
          label: 'Verify',
          textColor: Colors.white,
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => VerifyAccountPage(
                  email: _userEmail ?? currentUser?.email ?? '',
                  phone: _fullPhoneNumber,
                ),
              ),
            );
          },
        ),
      ));
      return;
    }

    if (_idCardImages.isNotEmpty && !HostMlVerificationService.isSupported) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text(
          'Automated document checks require the Android or iOS app.',
        ),
        backgroundColor: Colors.red,
      ));
      return;
    }

    // Temporary safety toggle: set to true to re-enable phone verification.
    if (kRequirePhoneVerificationForHostApply &&
        (currentUser.phoneNumber == null || currentUser.phoneNumber!.isEmpty)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text(
          'Verify your phone number before becoming a host.',
        ),
        duration: const Duration(seconds: 1),
        backgroundColor: Colors.red,
        action: SnackBarAction(
          label: 'Verify',
          textColor: Colors.white,
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => VerifyAccountPage(
                  email: _userEmail ?? currentUser.email ?? '',
                  phone: _fullPhoneNumber,
                ),
              ),
            );
          },
        ),
      ));
      return;
    }

    setState(() => _submitting = true);
    try {
      final hasIdImages = _idCardImages.isNotEmpty;

      if (hasIdImages) {
        final ml = await HostMlVerificationService.verify(
          idCardImage: _idCardImages.first,
          selfieImage: _selfieImage!,
          businessName: _businessName.text.trim(),
          businessRegistration: _businessReg.text.trim().isEmpty
              ? null
              : _businessReg.text.trim(),
        );
        if (!ml.passed) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(ml.failureReasons.isNotEmpty
                  ? ml.failureReasons.first
                  : 'Verification checks did not pass.'),
              backgroundColor: Colors.red,
            ));
          }
          return;
        }

        try {
          await FirebaseHostVerificationService().finalizeVerification(
            selfieFaceCount: ml.selfieFaceCount,
            idFaceCount: ml.idFaceCount,
            ocrBusinessNameMatched: ml.businessNameMatched,
            ocrRegistrationMatched: ml.registrationMatched,
            requireRegistrationMatch: _businessReg.text.trim().isNotEmpty,
          );
        } on HostVerificationNotPassedException catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(e.message),
              backgroundColor: Colors.red,
            ));
          }
          return;
        } on FirebaseFunctionsException catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(AppErrorMessages.forUser(e)),
              backgroundColor: Colors.red,
            ));
          }
          return;
        }
      }

      final photoUrls = <String>[];
      for (var i = 0; i < _hallPhotos.length; i++) {
        final url = await _uploadBytes(_hallPhotos[i], 'hall_img_$i', '.jpg');
        photoUrls.add(url);
      }

      final licenseUrl =
          await _uploadBytes(_businessLicensePdf!, 'biz_license', '.pdf');
      String? idPhotoUrl;
      if (_idCardImages.isNotEmpty) {
        idPhotoUrl = await _uploadBytes(
            _idCardImages.first, 'identification_photo', '.jpg');
      }
      String? idPdfUrl;
      if (_idCardPdf != null) {
        idPdfUrl =
            await _uploadBytes(_idCardPdf!, 'identification_pdf', '.pdf');
      }
      String? selfieUrl;
      if (_selfieImage != null) {
        selfieUrl =
            await _uploadBytes(_selfieImage!, 'selfie_verification', '.jpg');
      }

      final documents = [
        ApplicationDocument(
          type: 'businessLicense',
          url: licenseUrl,
          uploadedAt: DateTime.now(),
        ),
        if (idPhotoUrl != null)
          ApplicationDocument(
            type: 'identificationPhoto',
            url: idPhotoUrl,
            uploadedAt: DateTime.now(),
          ),
        if (idPdfUrl != null)
          ApplicationDocument(
            type: 'identificationPdf',
            url: idPdfUrl,
            uploadedAt: DateTime.now(),
          ),
        if (selfieUrl != null)
          ApplicationDocument(
            type: 'selfie',
            url: selfieUrl,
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
        phoneNumber: (() {
          // If user already entered a full international number, keep it as-is.
          return _fullPhoneNumber;
        })(),
        businessName: _businessName.text.trim(),
        businessType: _businessType.text.trim(),
        businessRegistration:
            _businessReg.text.trim().isEmpty ? null : _businessReg.text.trim(),
        address: _address.text.trim(),
        city: _city.text.trim(),
        description: _businessDescription.text.trim(),
        hallListing: hallListing,
        documents: documents,
        status: 'pending',
        appliedAt: DateTime.now(),
      );

      final applicationId = await _hostService.createApplication(application);
      String? postSubmitNotice;
      try {
        await _roleService.assignHostRole(_userId!, applicationId);
      } catch (e) {
        debugPrint('[ApplyHost] Auto-approval pending: $e');
        postSubmitNotice =
            'Application submitted and pending auto-approval. Please refresh shortly.';
      }

      // ── Ensure the auth token carries the isHost custom claim ──────────
      // The auto-approve Cloud Function may have set {isHost: true} before
      // promoteToHost ran, causing assignHostRole to throw "already-exists"
      // before reaching its own getIdToken(true) refresh. We must refresh
      // here so Firestore rules see request.auth.token.isHost == true.
      try {
        final currentUser = FirebaseAuth.instance.currentUser;
        if (currentUser != null) {
          await currentUser.getIdToken(true);
          debugPrint('[ApplyHost] Token refreshed for ${currentUser.uid}');
        }
      } catch (tokenErr) {
        debugPrint('[ApplyHost] Token refresh failed: $tokenErr');
      }
      // ───────────────────────────────────────────────────────────────────

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            postSubmitNotice ??
                'Application submitted and auto-approved successfully.',
          ),
          backgroundColor:
              postSubmitNotice == null ? Colors.green : Colors.orange,
        ));
        Navigator.pop(context);
      }
    } catch (e) {
      final msg = e.toString().toLowerCase();
      final friendly = (msg.contains('auth uid:') || msg.contains('path:'))
          ? e.toString()
          : (msg.contains('storage permission denied') ||
                  msg.contains('permission denied') ||
                  msg.contains('unauthorized') ||
                  msg.contains('storage/unauthorized') ||
                  msg.contains('storage/permission-denied'))
              ? 'Can\'t upload files to Firebase Storage. Update your Storage rules to allow authenticated writes to `host_applications/`.'
              : 'Error: $e';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(friendly),
          backgroundColor: Colors.red,
        ));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    if (_userId == null) {
      return Scaffold(
        backgroundColor: colorScheme.surface,
        body: Center(
            child: CircularProgressIndicator(color: colorScheme.primary)),
      );
    }

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: colorScheme.onSurface,
        title: Text(
          _stepTitle,
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: colorScheme.onSurface),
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
                  backgroundColor: colorScheme.surfaceContainerHighest,
                  color: colorScheme.primary,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 6),
                Text(
                  'Step ${_step + 1} of ${_lastStep + 1}',
                  style: TextStyle(
                      fontSize: 12, color: colorScheme.onSurfaceVariant),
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
        Row(
          children: [
            Expanded(
              flex: 1,
              child: _tf(
                _countryCode,
                'Country code',
                Icons.language,
                hint: '+60',
                keyboard: TextInputType.phone,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: _tf(
                _phone,
                'Phone',
                Icons.phone,
                hint: 'e.g. 12345678',
                keyboard: TextInputType.phone,
              ),
            ),
          ],
        ),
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
          initialValue: _hallType,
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
                interactionOptions:
                    const InteractionOptions(flags: InteractiveFlag.all),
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
        TextFormField(
          controller: _placeAddress,
          textInputAction: TextInputAction.search,
          onChanged: (value) {
            _addressSearchDebounce?.cancel();
            if (value.trim().length < 4) return;
            _addressSearchDebounce =
                Timer(const Duration(milliseconds: 700), () {
              _moveMapToTypedAddress();
            });
          },
          onFieldSubmitted: (_) => _moveMapToTypedAddress(),
          decoration: _inputDec('Street / area (visible to guests)').copyWith(
            hintText: 'Type place and press search to move map pin',
            prefixIcon: const Icon(Icons.place, color: _accent),
            suffixIcon: IconButton(
              onPressed: _submitting ? null : _moveMapToTypedAddress,
              icon: const Icon(Icons.search, color: _accent),
              tooltip: 'Find on map',
            ),
          ),
        ),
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
                      onTap: () => setState(() => _hallPhotos.removeAt(i)),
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
        const SizedBox(height: 10),
        TextFormField(
          controller: _customHighlight,
          textInputAction: TextInputAction.done,
          maxLength: kMaxHighlightLength,
          onChanged: (value) {
            final normalized = _normalizeHighlight(value);
            if (normalized != value) {
              _customHighlight.value = TextEditingValue(
                text: normalized,
                selection: TextSelection.collapsed(offset: normalized.length),
              );
            }
          },
          onFieldSubmitted: (_) => _addCustomHighlight(),
          decoration: _inputDec('Add your own highlight').copyWith(
            hintText:
                'Example: Waterfront view (max $kMaxHighlightWords words)',
            prefixIcon: const Icon(Icons.edit_note, color: _accent),
            suffixIcon: IconButton(
              onPressed: _addCustomHighlight,
              icon: const Icon(Icons.add_circle_outline, color: _accent),
              tooltip: 'Add highlight',
            ),
          ),
        ),
        Text(
          'First letter is capitalized automatically. Limit: $kMaxHighlightWords words.',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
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
          'Business license: PDF (max 5 MB). ID and selfie: clear photos (JPG/PNG) for on-device checks and Firebase verification.',
          style: TextStyle(
              color: Colors.grey.shade800, fontSize: 15, height: 1.35),
        ),
        const SizedBox(height: 16),
        _pdfTile(
          title: 'Business license or permit',
          file: _businessLicensePdf,
          onTap: () => _pickPdf('license'),
        ),
        const SizedBox(height: 20),
        _section('Photo of your ID'),
        const SizedBox(height: 8),
        Text(
          'Upload up to 2 ID images (front/back). 50 KB to 10 MB each. Optional: ID PDF (max 5 MB).',
          style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
        ),
        const SizedBox(height: 8),
        _pdfTile(
          title: 'ID document PDF (optional)',
          file: _idCardPdf,
          onTap: () => _pickPdf('id_pdf'),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _submitting
                    ? null
                    : () => _pickVerificationImage(
                          which: 'id',
                          source: ImageSource.camera,
                        ),
                icon: const Icon(Icons.camera_alt),
                label: const Text('Camera'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _submitting
                    ? null
                    : () => _pickVerificationImage(
                          which: 'id',
                          source: ImageSource.gallery,
                        ),
                icon: const Icon(Icons.photo_library),
                label: const Text('Gallery'),
              ),
            ),
          ],
        ),
        if (_idCardImages.isNotEmpty) ...[
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.6,
            ),
            itemCount: _idCardImages.length,
            itemBuilder: (ctx, i) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(_idCardImages[i], fit: BoxFit.cover),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: InkWell(
                      onTap: () => setState(() => _idCardImages.removeAt(i)),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
        const SizedBox(height: 20),
        _section('Selfie'),
        const SizedBox(height: 8),
        Text(
          'Face the camera; no sunglasses or heavy filters.',
          style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _submitting
                    ? null
                    : () => _pickVerificationImage(
                          which: 'selfie',
                          source: ImageSource.camera,
                        ),
                icon: const Icon(Icons.face),
                label: const Text('Take selfie'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _submitting
                    ? null
                    : () => _pickVerificationImage(
                          which: 'selfie',
                          source: ImageSource.gallery,
                        ),
                icon: const Icon(Icons.photo_library),
                label: const Text('Gallery'),
              ),
            ),
          ],
        ),
        if (_selfieImage != null) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.file(_selfieImage!, height: 120, fit: BoxFit.cover),
          ),
        ],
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
    final colorScheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Row(
          children: [
            if (_step > 0)
              OutlinedButton(
                onPressed: _submitting ? null : () => setState(() => _step--),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colorScheme.onSurface,
                  side: BorderSide(color: colorScheme.outlineVariant),
                ),
                child: const Text('Back'),
              ),
            if (_step > 0) const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: _submitting ? null : _goNext,
                style: ElevatedButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _submitting
                    ? SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colorScheme.onPrimary,
                        ),
                      )
                    : Text(
                        _step == _lastStep ? 'Submit application' : 'Continue',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String t) {
    final colorScheme = Theme.of(context).colorScheme;
    return Text(
      t,
      style: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.bold,
        color: colorScheme.onSurface,
      ),
    );
  }

  InputDecoration _inputDec(String label) {
    final colorScheme = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      filled: true,
      fillColor: colorScheme.surfaceContainerLowest,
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
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        maxLines: maxLines,
        keyboardType: keyboard,
        decoration: _inputDec(label).copyWith(
          hintText: hint,
          prefixIcon: Icon(icon, color: colorScheme.primary),
        ),
      ),
    );
  }
}
