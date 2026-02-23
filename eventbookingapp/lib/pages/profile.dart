import 'dart:io';
import 'package:eventbookingapp/pages/signup.dart';
import 'package:eventbookingapp/services/auth.dart';
import 'package:eventbookingapp/services/database.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/pages/apply_host.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:firebase_auth/firebase_auth.dart';

class Profile extends StatefulWidget {
  const Profile({super.key});

  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  String? _profileImageUrl, _profileName, _profileEmail, _userId;
  File? _selectedImageFile;
  final ImagePicker _picker = ImagePicker();

  late TextEditingController _nameController;
  bool _isEditingName = false;
  bool _isUploading = false;
  bool _isLoadingProfile = true;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _loadUserProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadUserProfile() async {
    if (mounted) setState(() => _isLoadingProfile = true);

    User? firebaseUser = FirebaseAuth.instance.currentUser;

    if (firebaseUser == null) {
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (context) => const SignUp()),
                  (Route<dynamic> route) => false,
            );
          }
        });
      }
      if (mounted) setState(() => _isLoadingProfile = false);
      return;
    }

    _userId = firebaseUser.uid;
    
    // Get email from SharedPreferences (already decrypted)
    _profileEmail = await SharedpreferenceHelper().getUserEmail();
    _profileName = await SharedpreferenceHelper().getUserName();
    _profileImageUrl = await SharedpreferenceHelper().getUserImage();

    // If email not in SharedPreferences, try to get from Firestore and decrypt
    if (_profileEmail == null || _profileEmail!.isEmpty) {
      try {
        DocumentSnapshot? userDoc = await DatabaseMethods().getUserInfo(_userId!);
        if (userDoc != null && userDoc.exists) {
          var data = userDoc.data() as Map<String, dynamic>?;
          if (data != null && data['Email'] != null) {
            String encryptedEmail = data['Email'];
            _profileEmail = EncryptionService().decrypt(encryptedEmail);
          }
        }
      } catch (e) {
        debugPrint('Error decrypting email from Firestore: $e');
      }
    }
    
    // If email still not available, use Firebase Auth email as fallback
    if (_profileEmail == null || _profileEmail!.isEmpty) {
      _profileEmail = firebaseUser.email;
    }

    if ((_profileName == null || _profileName!.isEmpty) &&
        firebaseUser.displayName != null) {
      _profileName = firebaseUser.displayName;
    }

    if (_profileName != null) {
      _nameController.text = _profileName!;
    }

    if (mounted) {
      setState(() {
        _isLoadingProfile = false;
      });
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
          source: source, imageQuality: 80, maxWidth: 800);
      if (pickedFile != null) {
        if (mounted) {
          setState(() => _selectedImageFile = File(pickedFile.path));
          _updateProfileImage();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to pick image: $e')));
      }
    }
  }

  Future<void> _updateProfileImage() async {
    if (_selectedImageFile == null || _userId == null) return;
    if (mounted) setState(() => _isUploading = true);

    try {
      String fileName =
          'profile_${_userId}${p.extension(_selectedImageFile!.path)}';
      Reference storageRef =
      FirebaseStorage.instance.ref().child('profile_images').child(fileName);
      UploadTask uploadTask = storageRef.putFile(_selectedImageFile!);
      TaskSnapshot snapshot = await uploadTask;
      String downloadUrl = await snapshot.ref.getDownloadURL();

      await DatabaseMethods().updateUserProfile(_userId!, {'Image': downloadUrl});
      await SharedpreferenceHelper().saveUserImage(downloadUrl);

      if (mounted) {
        setState(() {
          _profileImageUrl = downloadUrl;
          _selectedImageFile = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Profile image updated!')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Image upload failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _updateProfileName() async {
    if (_userId == null || _nameController.text.trim().isEmpty) {
      if (mounted) setState(() => _isEditingName = false);
      return;
    }
    if (_nameController.text.trim() == _profileName) {
      if (mounted) setState(() => _isEditingName = false);
      return;
    }

    if (mounted) setState(() => _isUploading = true);
    String newName = _nameController.text.trim();

    try {
      await DatabaseMethods().updateUserProfile(_userId!, {'Name': newName});
      await SharedpreferenceHelper().saveUserName(newName);
      await FirebaseAuth.instance.currentUser?.updateDisplayName(newName);

      if (mounted) {
        setState(() {
          _profileName = newName;
          _isEditingName = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Name updated successfully!')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to update name: $e')));
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  void _showImagePickerOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (BuildContext bc) {
        return SafeArea(
          child: Wrap(
            children: <Widget>[
              ListTile(
                  leading: const Icon(Icons.photo_library),
                  title: const Text('Gallery'),
                  onTap: () {
                    _pickImage(ImageSource.gallery);
                    Navigator.of(context).pop();
                  }),
              ListTile(
                leading: const Icon(Icons.photo_camera),
                title: const Text('Camera'),
                onTap: () {
                  _pickImage(ImageSource.camera);
                  Navigator.of(context).pop();
                },
              ),
            ],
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
              (Route<dynamic> route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error logging out: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _handleDeleteAccount() async {
    bool? confirmDelete = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          title: const Text('Delete Account'),
          content: const Text(
              'Are you sure you want to delete your account? This action cannot be undone and all your data will be lost.'),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel'),
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            TextButton(
              child: const Text('Delete', style: TextStyle(color: Colors.red)),
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        );
      },
    );

    if (confirmDelete == true) {
      if (mounted) setState(() => _isUploading = true);
      try {
        await AuthMethods().deleteuser(context);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Account deleted successfully.')),
          );
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => const SignUp()),
                (route) => false,
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text(
                    'Failed to delete account: $e. Please re-authenticate if prompted.')),
          );
        }
      } finally {
        if (mounted) setState(() => _isUploading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingProfile) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xfff1f3ff),
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text("Profile",
            style: TextStyle(
                color: Colors.black,
                fontSize: 24.0,
                fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          Container(
            width: MediaQuery.of(context).size.width,
            height: MediaQuery.of(context).size.height,
            decoration: const BoxDecoration(
                gradient: LinearGradient(
                    colors: [Color(0xfff1f3ff), Colors.white],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.0, 0.4])),
            child: SingleChildScrollView(
              padding:
              const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
              child: Column(
                children: [
                  const SizedBox(height: 20.0),
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      CircleAvatar(
                        radius: 65,
                        backgroundColor: Colors.grey.shade300,
                        backgroundImage: _selectedImageFile != null
                            ? FileImage(_selectedImageFile!)
                            : (_profileImageUrl != null &&
                            _profileImageUrl!.isNotEmpty
                            ? NetworkImage(_profileImageUrl!)
                            : null) as ImageProvider?,
                        child: (_selectedImageFile == null &&
                            (_profileImageUrl == null ||
                                _profileImageUrl!.isEmpty))
                            ? const Icon(Icons.person,
                            size: 70, color: Colors.white70)
                            : null,
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: MaterialButton(
                          onPressed: () => _showImagePickerOptions(context),
                          color: Theme.of(context).primaryColor,
                          textColor: Colors.white,
                          shape: const CircleBorder(),
                          padding: const EdgeInsets.all(10),
                          child: const Icon(Icons.edit, size: 22),
                        ),
                      )
                    ],
                  ),
                  const SizedBox(height: 20.0),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Expanded(
                          child: _isEditingName
                              ? TextFormField(
                            controller: _nameController,
                            autofocus: true,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 24.0,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87),
                            decoration: const InputDecoration(
                              hintText: "Enter your name",
                              border: InputBorder.none,
                              isDense: true,
                            ),
                            onFieldSubmitted: (_) => _updateProfileName(),
                          )
                              : Text(
                            _profileName ?? "User Name",
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 24.0,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                              _isEditingName
                                  ? Icons.check_circle_outline
                                  : Icons.edit_outlined,
                              color: Theme.of(context).primaryColor,
                              size: 28),
                          onPressed: () {
                            if (_isEditingName) {
                              _updateProfileName();
                            } else {
                              if (mounted) setState(() => _isEditingName = true);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8.0),
                  Text(
                    _profileEmail ?? "email_not_available@example.com",
                    style:
                    TextStyle(fontSize: 16.0, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 35.0),
                  Divider(
                      height: 1,
                      color: Colors.grey.shade300,
                      indent: 20,
                      endIndent: 20),
                  const SizedBox(height: 15.0),
                  // Become a Host option
                  FutureBuilder<Map<String, dynamic>?>(
                    future: _userId != null
                        ? FirebaseFirestore.instance
                            .collection('users')
                            .doc(_userId)
                            .get()
                            .then((doc) => doc.data())
                        : Future.value(null),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) return const SizedBox.shrink();
                      
                      Map<String, dynamic> userData = snapshot.data!;
                      bool isHost = userData['isHost'] ?? false;
                      String? hostStatus = userData['hostStatus'];
                      
                      // Don't show if already a host
                      if (isHost && hostStatus == 'approved') {
                        return const SizedBox.shrink();
                      }
                      
                      // Show status if application pending/rejected
                      if (hostStatus != null && hostStatus != 'approved') {
                        Color statusColor = hostStatus == 'pending' ? Colors.orange : Colors.red;
                        return Column(
                          children: [
                            Container(
                              margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: statusColor.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: statusColor.withOpacity(0.3)),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.info_outline, color: statusColor),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      hostStatus == 'pending'
                                          ? 'Host application pending review'
                                          : 'Host application was rejected',
                                      style: TextStyle(
                                        color: statusColor,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 15.0),
                          ],
                        );
                      }
                      
                      // Show "Become a Host" button
                      return Column(
                        children: [
                          _buildProfileOption(
                            context,
                            icon: Icons.business_center,
                            text: "Become a Host",
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const ApplyHostScreen(),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 15.0),
                        ],
                      );
                    },
                  ),
                  _buildProfileOption(
                    context,
                    icon: Icons.contact_mail_outlined,
                    text: "Contact Us",
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text("Contact Us tapped!")),
                      );
                    },
                  ),
                  const SizedBox(height: 15.0),
                  _buildProfileOption(
                    context,
                    icon: Icons.logout,
                    text: "Log Out",
                    onTap: _handleLogout,
                  ),
                  const SizedBox(height: 15.0),
                  _buildProfileOption(
                    context,
                    icon: Icons.delete_forever_outlined,
                    text: "Delete Account",
                    isDestructive: true,
                    onTap: _handleDeleteAccount,
                  ),
                  const SizedBox(height: 30.0),
                ],
              ),
            ),
          ),
          if (_isUploading)
            Container(
              color: Colors.black.withOpacity(0.5),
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

  Widget _buildProfileOption(BuildContext context,
      {required IconData icon,
        required String text,
        required VoidCallback onTap,
        bool isDestructive = false}) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 15.0),
        margin: const EdgeInsets.symmetric(horizontal: 10.0),
        child: Row(
          children: [
            Icon(icon,
                color: isDestructive
                    ? Colors.red.shade700
                    : Theme.of(context).primaryColor,
                size: 26.0),
            const SizedBox(width: 20.0),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                    color:
                    isDestructive ? Colors.red.shade700 : Colors.black87,
                    fontSize: 18,
                    fontWeight: FontWeight.w500),
              ),
            ),
            if (!isDestructive)
              Icon(
                Icons.arrow_forward_ios_rounded,
                color: Colors.grey.shade500,
                size: 18,
              ),
          ],
        ),
      ),
    );
  }
}