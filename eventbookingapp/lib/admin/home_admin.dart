import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'admin_login.dart';
import 'hall_manage.dart';
import 'upload_hall.dart';

class HomeAdmin extends StatefulWidget {
  final Map<String, dynamic> adminDetails;
  final String adminDocId;

  const HomeAdmin({
    super.key,
    required this.adminDetails,
    required this.adminDocId,
  });

  @override
  State<HomeAdmin> createState() => _HomeAdminState();
}

class _HomeAdminState extends State<HomeAdmin> {
  Future<void> _logoutAdmin(BuildContext context) async {
    // TODO(Issue-16): Clear admin session data before logout.
    // Add a clearUserData() method to SharedpreferenceHelper and call it here.
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => const AdminLogin()),
      (Route<dynamic> route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    String displayUsername = widget.adminDetails['username'] ?? 'Admin';

    return Scaffold(
      appBar: AppBar(
        title: Text("Admin: $displayUsername"),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () {
              _logoutAdmin(context);
            },
          ),
        ],
      ),
      body: Container(
        width: MediaQuery.of(context).size.width,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.gradientTop,
              AppColors.surfaceMuted,
              AppColors.surface,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          children: [
            Expanded(
              child: Container(
                width: MediaQuery.of(context).size.width,
                decoration: const BoxDecoration(
                  color: Colors.white,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                      vertical: 20.0, horizontal: 16.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(height: 30.0),

                      // 1. UPLOAD HALL CARD (Replaced Image with Icon)
                      _buildAdminActionCard(
                        context: context,
                        icon: Icons.cloud_upload_outlined, // Changed to Icon
                        label: "Upload\nHall",
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => UploadHallScreen(
                                adminDocId: widget.adminDocId,
                                adminDetails: widget.adminDetails,
                              ),
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 30.0),

                      // 2. HALL MANAGE CARD (Replaced Image with Icon)
                      _buildAdminActionCard(
                        context: context,
                        icon: Icons
                            .confirmation_number_outlined, // Changed to Icon
                        label: "Hall\nManage",
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const AdminBookingsScreen(),
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 30.0),

                      // 3. VIEW PROFILE CARD (Replaced Image with Icon)
                      _buildAdminActionCard(
                        context: context,
                        icon: Icons.person_outline, // Changed to Icon
                        label: "View\nProfile",
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => ManageAdminProfilesScreen(
                                adminDetails: widget.adminDetails,
                                adminDocId: widget.adminDocId,
                              ),
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 30.0),
                      const Divider(),
                      const SizedBox(height: 10.0),
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: AdminProfileWidget(
                          initialAdminDetails: widget.adminDetails,
                          adminDocId: widget.adminDocId,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          ],
        ),
      ),
    );
  }

  // MODIFIED FUNCTION: Accepts IconData instead of String imagePath
  Widget _buildAdminActionCard({
    required BuildContext context,
    required IconData icon, // Changed from imagePath to icon
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 150,
        width: 300,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.black26, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withValues(alpha: 0.1),
              spreadRadius: 1,
              blurRadius: 5,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            const SizedBox(width: 20.0),
            // NEW ICON CONTAINER
            Container(
              height: 80,
              width: 80,
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 40,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 25.0),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: Colors.black87,
                  fontSize: 26.0,
                  fontWeight: FontWeight.bold,
                ),
              ),
            )
          ],
        ),
      ),
    );
  }
}

class ManageAdminProfilesScreen extends StatelessWidget {
  final Map<String, dynamic> adminDetails;
  final String adminDocId;

  const ManageAdminProfilesScreen({
    super.key,
    required this.adminDetails,
    required this.adminDocId,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Admin Profile Details")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: AdminProfileWidget(
          initialAdminDetails: adminDetails,
          adminDocId: adminDocId,
        ),
      ),
    );
  }
}

class AdminProfileWidget extends StatefulWidget {
  final Map<String, dynamic>? initialAdminDetails;
  final String? adminDocId;

  const AdminProfileWidget({
    super.key,
    this.initialAdminDetails,
    this.adminDocId,
  });

  @override
  State<AdminProfileWidget> createState() => _AdminProfileWidgetState();
}

class _AdminProfileWidgetState extends State<AdminProfileWidget> {
  Map<String, dynamic>? _adminDetails;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.initialAdminDetails != null) {
      _adminDetails = Map<String, dynamic>.from(widget.initialAdminDetails!);
      _isLoading = false;
    } else if (widget.adminDocId != null) {
      _fetchAdminDetails();
    } else {
      _adminDetails = null;
      _errorMessage = "Admin information not available.";
      _isLoading = false;
    }
  }

  Future<void> _fetchAdminDetails() async {
    if (widget.adminDocId == null) {
      if (mounted) {
        setState(() {
          _errorMessage =
              "Admin Document ID not provided for fetching details.";
          _isLoading = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      DocumentSnapshot adminDoc = await FirebaseFirestore.instance
          .collection("Admins")
          .doc(widget.adminDocId)
          .get();

      if (mounted) {
        if (adminDoc.exists) {
          setState(() {
            _adminDetails = adminDoc.data() as Map<String, dynamic>?;
          });
        } else {
          setState(() {
            _errorMessage =
                "Admin details not found in database for ID: ${widget.adminDocId}.";
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = "Error fetching admin details: ${e.toString()}";
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Padding(
        padding: const EdgeInsets.all(8.0),
        child: Center(
            child: Text(_errorMessage!,
                style: const TextStyle(color: Colors.red, fontSize: 16))),
      );
    }

    if (_adminDetails == null) {
      return const Padding(
        padding: EdgeInsets.all(8.0),
        child: Center(
            child: Text("Admin profile data not available.",
                style: TextStyle(fontSize: 16))),
      );
    }

    String id = _adminDetails!['id']?.toString() ?? 'N/A';
    String username = _adminDetails!['username'] ?? 'N/A';

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Admin Profile",
                style: Theme.of(context).textTheme.headlineSmall),
            const Divider(),
            const SizedBox(height: 12),
            const Text("Firestore Document ID: ",
                style: TextStyle(fontWeight: FontWeight.bold)),
            Text(widget.adminDocId ?? 'N/A'),
            const SizedBox(height: 8),
            const Text("Stored ID Field: ",
                style: TextStyle(fontWeight: FontWeight.bold)),
            Text(id),
            const SizedBox(height: 8),
            const Text("Username: ",
                style: TextStyle(fontWeight: FontWeight.bold)),
            Text(username),
            const SizedBox(height: 12),
            if (widget.adminDocId != null)
              ElevatedButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text("Refresh Details"),
                onPressed: _fetchAdminDetails,
              )
          ],
        ),
      ),
    );
  }
}
