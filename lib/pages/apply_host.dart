// ===========================================================================
// Become a host — simplified business registration flow
// ===========================================================================

import 'dart:io';
import 'dart:async';

import 'package:eventbookingapp/models/host_application.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/host_service.dart';
import 'package:eventbookingapp/services/role_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/services/user_display.dart';
import 'package:eventbookingapp/pages/verify_account.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

const int kMaxPdfBytes = 5 * 1024 * 1024;
const int kMinPhotoBytes = 50 * 1024;
const int kMaxPhotoBytes = 10 * 1024 * 1024;
const bool kRequirePhoneVerificationForHostApply = false;

class ApplyHostScreen extends StatefulWidget {
  const ApplyHostScreen({super.key});

  @override
  State<ApplyHostScreen> createState() => _ApplyHostScreenState();
}

class _ApplyHostScreenState extends State<ApplyHostScreen> {
  final _hostService = HostService();
  final _roleService = RoleService();
  final _picker = ImagePicker();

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

  // —— Documents (step 1) ——
  File? _businessLicensePdf;
  File? _nationalIdPdf;
  File? _selfieImage;

  String? _userId;
  String? _userName;
  String? _userEmail;

  int _step = 0;
  static const int _lastStep = 1;
  bool _submitting = false;
  Timer? _addressSearchDebounce;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    final firebaseUser = FirebaseAuth.instance.currentUser;

    // Prefer the currently signed-in Firebase user; shared prefs can be stale.
    _userId = firebaseUser?.uid ?? await SharedpreferenceHelper().getUserId();
    _userName = await UserDisplay.preferredUsernameForCurrentUser() ??
        firebaseUser?.displayName ??
        await SharedpreferenceHelper().getUserName();
    _userEmail =
        firebaseUser?.email ?? await SharedpreferenceHelper().getUserEmail();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _addressSearchDebounce?.cancel();
    _businessName.dispose();
    _businessType.dispose();
    _businessReg.dispose();
    _countryCode.dispose();
    _phone.dispose();
    _address.dispose();
    _city.dispose();
    _businessDescription.dispose();
    super.dispose();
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
        if (_businessLicensePdf == null) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Upload your business license PDF (max 5 MB).'),
            backgroundColor: Colors.red,
          ));
          return false;
        }
        if (_nationalIdPdf == null) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Upload your national ID PDF (max 5 MB).'),
            backgroundColor: Colors.red,
          ));
          return false;
        }
        if (_selfieImage == null) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Add a clear selfie photo for verification.'),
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
      } else if (which == 'national_id') {
        _nationalIdPdf = file;
      }
    });
  }

  Future<void> _pickVerificationImage({
    required String which,
    required ImageSource source,
  }) async {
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
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
            'Photo size must be between ${kMinPhotoBytes ~/ 1024} KB and ${kMaxPhotoBytes ~/ (1024 * 1024)} MB.',
          ),
          backgroundColor: Colors.red,
        ));
      }
      return;
    }

    setState(() {
      _selfieImage = file;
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

    if (!_validateStep(1) || _userId == null) return;

    try {
      await firebaseUser.reload();
    } catch (_) {}
    final currentUser = FirebaseAuth.instance.currentUser;

    // Google and Apple verify emails server-side, so treat them as verified.
    final isOAuthProvider = currentUser?.providerData.any(
          (info) =>
              info.providerId == 'google.com' || info.providerId == 'apple.com',
        ) ??
        false;

    if (currentUser == null ||
        (!currentUser.emailVerified && !isOAuthProvider)) {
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
      final licenseUrl =
          await _uploadBytes(_businessLicensePdf!, 'biz_license', '.pdf');
      final nationalIdUrl =
          await _uploadBytes(_nationalIdPdf!, 'identification_pdf', '.pdf');
      final selfieUrl =
          await _uploadBytes(_selfieImage!, 'selfie_verification', '.jpg');

      final documents = [
        ApplicationDocument(
          type: 'businessLicense',
          url: licenseUrl,
          uploadedAt: DateTime.now(),
        ),
        ApplicationDocument(
          type: 'identificationPdf',
          url: nationalIdUrl,
          uploadedAt: DateTime.now(),
        ),
        ApplicationDocument(
          type: 'selfie',
          url: selfieUrl,
          uploadedAt: DateTime.now(),
        ),
      ];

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
      'Documents',
    ];
    return titles[_step];
  }

  Widget _buildStepBody() {
    switch (_step) {
      case 0:
        return _stepBusiness();
      case 1:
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

  Widget _stepDocuments() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Upload your business license (PDF), national ID (PDF), and a selfie photo (JPG/PNG).',
          style: TextStyle(
              color: Colors.grey.shade800, fontSize: 15, height: 1.35),
        ),
        const SizedBox(height: 16),
        _pdfTile(
          title: 'Business license or permit',
          subtitle: 'PDF, max 5 MB',
          file: _businessLicensePdf,
          onTap: () => _pickPdf('license'),
        ),
        const SizedBox(height: 12),
        _pdfTile(
          title: 'National ID',
          subtitle: 'PDF, max 5 MB',
          file: _nationalIdPdf,
          onTap: () => _pickPdf('national_id'),
        ),
        const SizedBox(height: 20),
        _section('Selfie'),
        const SizedBox(height: 8),
        Text(
          'Face the camera; no sunglasses or heavy filters.',
          style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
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
