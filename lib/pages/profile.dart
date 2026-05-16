import 'dart:io';

import 'package:eventbookingapp/models/user_role.dart';
import 'package:eventbookingapp/pages/profile/profile_common.dart';
import 'package:eventbookingapp/pages/profile/profile_host.dart';
import 'package:eventbookingapp/pages/profile/profile_login_security.dart';
import 'package:eventbookingapp/pages/profile/profile_notifications.dart';
import 'package:eventbookingapp/pages/profile/profile_personal_info.dart';
import 'package:eventbookingapp/pages/profile/profile_privacy.dart';
import 'package:eventbookingapp/host/booking_requests.dart';
import 'package:eventbookingapp/host/host_availability_calendar.dart';
import 'package:eventbookingapp/host/host_inbox_page.dart';
import 'package:eventbookingapp/host/my_halls.dart';
import 'package:eventbookingapp/pages/role_switch_transition.dart';
import 'package:eventbookingapp/pages/signup.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/auth.dart';
import 'package:eventbookingapp/services/database.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/role_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/services/user_display.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:eventbookingapp/widgets/verification_badge.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:eventbookingapp/widgets/skeleton_loading.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

class Profile extends StatefulWidget {
  /// When set, overrides the Firestore role check so the correct profile
  /// layout is always shown for the active navigation shell.
  /// Pass [true] from [HostBottomNav] and [false] from [BottomNav].
  final bool? isHostMode;

  const Profile({super.key, this.isHostMode});

  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  String? _profileImageUrl, _profileName, _profileEmail, _profilePhone, _userId;
  int _verificationLevel = 0;
  bool _emailVerified = false;
  bool _phoneVerified = false;
  File? _selectedImageFile;
  final ImagePicker _picker = ImagePicker();
  final RoleService _roleService = RoleService();

  bool _isUploading = false;
  bool _isLoadingProfile = true;
  UserRoleData? _roleData;
  UserRole? _currentRole;
  bool _isSwitching = false;

  bool get _isApprovedHostAccount {
    return _roleData?.isHost == true && _roleData?.hostStatus == 'approved';
  }

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
  }

  Future<void> _loadUserProfile() async {
    if (mounted) setState(() => _isLoadingProfile = true);

    final firebaseUser = FirebaseAuth.instance.currentUser;

    if (firebaseUser == null) {
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (context) => const SignUp()),
              (route) => false,
            );
          }
        });
      }
      if (mounted) setState(() => _isLoadingProfile = false);
      return;
    }

    _userId = firebaseUser.uid;
    debugPrint('[Profile] Loading profile for userId: $_userId');

    // Load email
    _profileEmail = await SharedpreferenceHelper().getUserEmail();
    // Log presence only — never log raw email/phone values, even in debug builds.
    debugPrint(
        '[Profile] Email from SharedPrefs: ${_profileEmail?.isNotEmpty == true ? "[loaded]" : "[empty]"}');

    // Load phone number
    _profilePhone = await SharedpreferenceHelper().getPhoneNumber();
    debugPrint(
        '[Profile] Phone from SharedPrefs: ${_profilePhone?.isNotEmpty == true ? "[loaded]" : "[empty]"}');

    // Prefer Firestore Username when available; fall back to local stored name.
    _profileName = await UserDisplay.preferredUsernameForCurrentUser() ??
        await SharedpreferenceHelper().getUserName();
    _profileImageUrl = await SharedpreferenceHelper().getUserImage();

    // Load verification status and data from Firestore
    bool firestoreEmailVerified = false;
    bool firestorePhoneVerified = false;
    try {
      final userDoc = await DatabaseMethods().getUserInfo(_userId!);
      if (userDoc != null && userDoc.exists) {
        final data = userDoc.data() as Map<String, dynamic>?;
        if (data != null) {
          // Check verification flags
          firestoreEmailVerified = data['emailVerified'] == true;
          firestorePhoneVerified = data['phoneVerified'] == true;
          debugPrint(
              '[Profile] Firestore verification - email: $firestoreEmailVerified, phone: $firestorePhoneVerified');

          // Fallback: load email from Firestore if not in SharedPrefs
          if ((_profileEmail == null || _profileEmail!.isEmpty) &&
              data['Email'] != null) {
            final encryptedEmail = data['Email'] as String;
            _profileEmail = EncryptionService().decrypt(encryptedEmail);
            debugPrint(
                '[Profile] Email decrypted from Firestore: $_profileEmail');

            // Fallback: if decryption failed but data looks like plain text email, use it as-is
            if ((_profileEmail == null || _profileEmail!.isEmpty) &&
                encryptedEmail.contains('@')) {
              debugPrint(
                  '[Profile] Decryption failed; using legacy plain-text email');
              _profileEmail = encryptedEmail;
            }
          }

          // Fallback: load phone from Firestore if not in SharedPrefs
          if ((_profilePhone == null || _profilePhone!.isEmpty) &&
              data['Phone'] != null) {
            final encryptedPhone = data['Phone'] as String;
            _profilePhone = EncryptionService().decrypt(encryptedPhone);
            debugPrint(
                '[Profile] Phone decrypted from Firestore: $_profilePhone');

            // If decryption failed but data looks like a phone number, use it as-is
            if ((_profilePhone == null || _profilePhone!.isEmpty) &&
                encryptedPhone.isNotEmpty &&
                encryptedPhone.length >= 7) {
              // Check if it looks like a phone number (contains digits)
              if (encryptedPhone.replaceAll(RegExp(r'[^0-9]'), '').length >=
                  7) {
                debugPrint(
                    '[Profile] Decryption failed; using plaintext phone fallback');
                _profilePhone = encryptedPhone;
              }
            }

            if (_profilePhone != null && _profilePhone!.isNotEmpty) {
              await SharedpreferenceHelper().savePhoneNumber(_profilePhone!);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Error loading user data from Firestore: $e');
    }

    // Final fallback to Firebase Auth
    if (_profileEmail == null || _profileEmail!.isEmpty) {
      _profileEmail = firebaseUser.email;
      debugPrint('[Profile] Email loaded from Firebase Auth');
    }

    if (_profilePhone == null || _profilePhone!.isEmpty) {
      _profilePhone = firebaseUser.phoneNumber;
      if (_profilePhone != null && _profilePhone!.isNotEmpty) {
        debugPrint('[Profile] Phone loaded from Firebase Auth');
      }
    }

    // Calculate verification level from actual verified data
    // Priority: Firestore flags > Firebase Auth flags
    _emailVerified = firestoreEmailVerified || firebaseUser.emailVerified;
    _phoneVerified = firestorePhoneVerified ||
        (firebaseUser.phoneNumber != null && _profilePhone != null);
    _verificationLevel = (_emailVerified ? 1 : 0) + (_phoneVerified ? 1 : 0);

    debugPrint(
        '[Profile] Final verification level: $_verificationLevel (email: $_emailVerified, phone: $_phoneVerified)');

    if ((_profileName == null || _profileName!.isEmpty) &&
        firebaseUser.displayName != null) {
      _profileName = firebaseUser.displayName;
    }

    // Always load role data so _isApprovedHostAccount is accurate.
    if (_userId != null) {
      try {
        final roleData = await _roleService.getUserRole(_userId!);
        if (mounted) setState(() => _roleData = roleData);
      } catch (e) {
        debugPrint('Error loading user role: $e');
      }
    }

    // Determine layout mode: trust the nav bar if provided, else use Firestore.
    if (widget.isHostMode != null) {
      if (mounted) {
        setState(() {
          _currentRole = widget.isHostMode! ? UserRole.host : UserRole.user;
        });
      }
    } else if (_roleData != null) {
      if (mounted) {
        setState(() => _currentRole = _roleData!.role);
      }
    }

    if (mounted) setState(() => _isLoadingProfile = false);
  }

  Future<void> _switchToHost() async {
    final uid = _userId ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please sign in again and retry.')),
        );
      }
      return;
    }

    setState(() => _isSwitching = true);
    try {
      await _roleService.switchToHostRole(uid);
      await FirebaseAuth.instance.currentUser?.getIdToken(true);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Switched to host mode.')),
        );

        // Show branded transition then enter host shell directly.
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => const RoleSwitchTransitionPage(
              target: RoleSwitchTarget.host,
              message: 'Switching to host',
            ),
          ),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppErrorMessages.forUser(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSwitching = false);
    }
  }

  Future<void> _afterSubPage() async {
    await _loadUserProfile();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final pickedFile = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 800,
      );
      if (pickedFile != null) {
        if (mounted) {
          setState(() => _selectedImageFile = File(pickedFile.path));
          _updateProfileImage();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppErrorMessages.forUser(e))),
        );
      }
    }
  }

  Future<void> _updateProfileImage() async {
    if (_selectedImageFile == null || _userId == null) return;
    if (mounted) setState(() => _isUploading = true);

    try {
      final fileName =
          'profile_$_userId${p.extension(_selectedImageFile!.path)}';
      final storageRef = FirebaseStorage.instance
          .ref()
          .child('profile_images')
          .child(_userId!)
          .child(fileName);
      final uploadTask = storageRef.putFile(_selectedImageFile!);
      final snapshot = await uploadTask;
      final downloadUrl = await snapshot.ref.getDownloadURL();

      await DatabaseMethods()
          .updateUserProfile(_userId!, {'Image': downloadUrl});
      await SharedpreferenceHelper().saveUserImage(downloadUrl);

      if (mounted) {
        setState(() {
          _profileImageUrl = downloadUrl;
          _selectedImageFile = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile image updated!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppErrorMessages.forUser(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  void _showImagePickerOptions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bc) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading:
                      const Icon(Icons.photo_library, color: AppColors.primary),
                  title: const Text('Choose from Gallery'),
                  onTap: () {
                    _pickImage(ImageSource.gallery);
                    Navigator.of(context).pop();
                  },
                ),
                ListTile(
                  leading:
                      const Icon(Icons.photo_camera, color: AppColors.primary),
                  title: const Text('Take a Photo'),
                  onTap: () {
                    _pickImage(ImageSource.camera);
                    Navigator.of(context).pop();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleLogout() async {
    if (mounted) setState(() => _isUploading = true);
    try {
      await AuthMethods().signOut(context);
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => const SignUp()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppErrorMessages.forUser(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _openPersonalInfo() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (context) => const ProfilePersonalInfoPage(),
      ),
    );
    if (mounted) await _afterSubPage();
  }

  Future<void> _pushSubpage(Widget page) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (context) => page),
    );
    if (mounted) await _afterSubPage();
  }

  Future<void> _openSettingsSheet() async {
    final colorScheme = Theme.of(context).colorScheme;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: DraggableScrollableSheet(
            initialChildSize: 0.78,
            minChildSize: 0.45,
            maxChildSize: 0.95,
            expand: false,
            builder: (context, controller) {
              return SingleChildScrollView(
                controller: controller,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Settings',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(sheetContext),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ),
                      ProfileSectionCard(
                        title: 'Account',
                        icon: Icons.person_outline_rounded,
                        children: [
                          _buildMenuTile(
                            'Personal information',
                            Icons.person_outline_rounded,
                            () async {
                              Navigator.pop(sheetContext);
                              await _openPersonalInfo();
                            },
                          ),
                          const ProfileListDivider(),
                          _buildMenuTile(
                            'Login & security',
                            Icons.shield_outlined,
                            () async {
                              Navigator.pop(sheetContext);
                              await _pushSubpage(
                                  const ProfileLoginSecurityPage());
                            },
                          ),
                          const ProfileListDivider(),
                          _buildMenuTile(
                            'Privacy & sharing',
                            Icons.lock_outline_rounded,
                            () async {
                              Navigator.pop(sheetContext);
                              await _pushSubpage(const ProfilePrivacyPage());
                            },
                          ),
                          const ProfileListDivider(),
                          _buildMenuTile(
                            'Notifications',
                            Icons.notifications_none_rounded,
                            () async {
                              Navigator.pop(sheetContext);
                              await _pushSubpage(
                                  const ProfileNotificationsPage());
                            },
                          ),
                          const ProfileListDivider(),
                          _buildMenuTile(
                            'Logout',
                            Icons.logout_rounded,
                            () async {
                              Navigator.pop(sheetContext);
                              await _handleLogout();
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildMenuTile(String title, IconData icon, VoidCallback onTap) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            children: [
              Icon(icon, size: 22, color: colorScheme.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAccountMenu() {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildMenuTile(
            'Personal information',
            Icons.person_outline_rounded,
            _openPersonalInfo,
          ),
          const ProfileListDivider(),
          _buildMenuTile(
            'Login & security',
            Icons.shield_outlined,
            () => _pushSubpage(const ProfileLoginSecurityPage()),
          ),
          const ProfileListDivider(),
          _buildMenuTile(
            'Privacy & sharing',
            Icons.lock_outline_rounded,
            () => _pushSubpage(const ProfilePrivacyPage()),
          ),
          const ProfileListDivider(),
          _buildMenuTile(
            'Notifications',
            Icons.notifications_none_rounded,
            () => _pushSubpage(const ProfileNotificationsPage()),
          ),
        ],
      ),
    );
  }

  /// Main profile strip: avatar, name, chevron — tap opens personal info.
  Widget _buildProfileHeader() {
    final colorScheme = Theme.of(context).colorScheme;
    final isHostAccount = _currentRole == UserRole.host;

    if (isHostAccount) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Column(
          children: [
            GestureDetector(
              onTap: () => _showImagePickerOptions(context),
              child: CircleAvatar(
                radius: 54,
                backgroundColor: colorScheme.surfaceContainerHigh,
                backgroundImage: _selectedImageFile != null
                    ? FileImage(_selectedImageFile!)
                    : (_profileImageUrl != null && _profileImageUrl!.isNotEmpty
                        ? NetworkImage(_profileImageUrl!)
                        : null) as ImageProvider?,
                child: (_selectedImageFile == null &&
                        (_profileImageUrl == null || _profileImageUrl!.isEmpty))
                    ? Icon(Icons.person,
                        size: 52, color: colorScheme.onSurfaceVariant)
                    : null,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Host',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurface,
                letterSpacing: -0.2,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _openPersonalInfo,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () => _showImagePickerOptions(context),
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 36,
                          backgroundColor: colorScheme.surfaceContainerHigh,
                          backgroundImage: _selectedImageFile != null
                              ? FileImage(_selectedImageFile!)
                              : (_profileImageUrl != null &&
                                      _profileImageUrl!.isNotEmpty
                                  ? NetworkImage(_profileImageUrl!)
                                  : null) as ImageProvider?,
                          child: (_selectedImageFile == null &&
                                  (_profileImageUrl == null ||
                                      _profileImageUrl!.isEmpty))
                              ? Icon(Icons.person,
                                  size: 40, color: colorScheme.onSurfaceVariant)
                              : null,
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: colorScheme.primary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: colorScheme.surface, width: 2),
                            ),
                            child: Icon(Icons.edit,
                                size: 14, color: colorScheme.onPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _profileName ?? 'Guest',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: colorScheme.onSurface,
                                  letterSpacing: -0.4,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (_verificationLevel > 0)
                              Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: VerificationBadge(
                                  level: _verificationLevel,
                                  size: 18,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _isApprovedHostAccount ? 'Host' : 'User',
                          style: TextStyle(
                            fontSize: 14,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildProfileStat('0', 'Trips'),
                  _buildProfileStat('0', 'Reviews'),
                  _buildProfileStat('0', 'Years on Halla'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileStat(String value, String label) {
    final colorScheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComingSoonCards() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: _buildComingSoonCard(
              title: 'Past bookings',
              icon: Icons.luggage_outlined,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildComingSoonCard(
              title: 'Connections',
              icon: Icons.people_outline_rounded,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHostQuickActions() {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Host account',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          _buildMenuTile(
            'My halls',
            Icons.home_work_outlined,
            () => _pushSubpage(const MyHalls(showBackButton: true)),
          ),
          const ProfileListDivider(),
          _buildMenuTile(
            'Booking requests',
            Icons.request_page_outlined,
            () => _pushSubpage(const HostBookingRequests(showBackButton: true)),
          ),
          const ProfileListDivider(),
          _buildMenuTile(
            'Availability calendar',
            Icons.calendar_today_rounded,
            () => _pushSubpage(
                const HostAvailabilityCalendar(showBackButton: true)),
          ),
          const ProfileListDivider(),
          _buildMenuTile(
            'Messages',
            Icons.chat_bubble_outline_rounded,
            () => _pushSubpage(const HostInboxPage(showBackButton: true)),
          ),
        ],
      ),
    );
  }

  Widget _buildComingSoonCard({
    required String title,
    required IconData icon,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: colorScheme.primary, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'Coming soon',
              style: TextStyle(
                color: colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBecomeHostCard() {
    // Host-mode profile never shows this card.
    if (_currentRole == UserRole.host) {
      return const SizedBox.shrink();
    }

    final colorScheme = Theme.of(context).colorScheme;

    // ── Active Host info card (no button — floating pill handles switching) ──
    if (_isApprovedHostAccount) {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: const Color(0xFF34A853).withValues(alpha: 0.35),
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF34A853).withValues(alpha: 0.08),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: const Color(0xFF34A853).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.verified_rounded,
                      color: Color(0xFF34A853),
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              'Active Host',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF34A853)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'Approved',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF34A853),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Your host account is active and verified.',
                          style: TextStyle(
                            fontSize: 13,
                            color: colorScheme.onSurfaceVariant,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                onPressed: _isSwitching ? null : _switchToHost,
                icon: const Icon(Icons.swap_horiz_rounded),
                color: const Color(0xFF34A853),
                tooltip: 'Switch to Host',
                style: IconButton.styleFrom(
                  backgroundColor:
                      const Color(0xFF34A853).withValues(alpha: 0.1),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // ── Become a Host card (not yet approved) ──
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(
                Icons.storefront_outlined,
                color: colorScheme.onPrimaryContainer,
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Become a host',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'It’s easy to start hosting halls and earn extra income.',
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton(
              onPressed: () => _pushSubpage(const ProfileHostPage()),
              style: ElevatedButton.styleFrom(
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: const Text(
                'Get started',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    if (_isLoadingProfile) {
      return Scaffold(
        backgroundColor: colorScheme.surface,
        body: const SafeArea(
          child: SingleChildScrollView(
            child: SkeletonProfilePage(),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverAppBar(
                backgroundColor: colorScheme.surface,
                elevation: 0,
                pinned: true,
                automaticallyImplyLeading: false,
                surfaceTintColor: Colors.transparent,
                actions: [
                  if (_currentRole == UserRole.host)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: IconButton(
                        onPressed: _openSettingsSheet,
                        icon: const Icon(Icons.settings_outlined),
                        tooltip: 'Settings',
                      ),
                    ),
                ],
                title: Text(
                  'Account',
                  style: TextStyle(
                    color: colorScheme.onSurface,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                centerTitle: false,
              ),
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    _buildProfileHeader(),
                    const SizedBox(height: 12),
                    if (_currentRole == UserRole.host)
                      _buildHostQuickActions()
                    else
                      _buildComingSoonCards(),
                    if (_currentRole != UserRole.host) ...[
                      const SizedBox(height: 12),
                      _buildBecomeHostCard(),
                      _buildAccountMenu(),
                    ] else ...[
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'Use the settings icon to manage your profile, login, and privacy.',
                          style: TextStyle(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: OutlinedButton.icon(
                          onPressed: _handleLogout,
                          icon: const Icon(Icons.logout_rounded, size: 20),
                          label: const Text(
                            'Log out',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colorScheme.onSurface,
                            side: BorderSide(color: colorScheme.outlineVariant),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Extra bottom clearance so the logout button scrolls
                    // fully above the CurvedNavigationBar and floating switcher.
                    SizedBox(
                      height: MediaQuery.of(context).padding.bottom + 65 + 56,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_isUploading)
            Container(
              color: Colors.black.withValues(alpha: 0.35),
              child: const Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
