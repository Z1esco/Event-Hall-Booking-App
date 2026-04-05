import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'home_admin.dart';
import 'package:eventbookingapp/pages/signup.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

class AdminLogin extends StatefulWidget {
  const AdminLogin({super.key});

  @override
  State<AdminLogin> createState() => _AdminLoginState();
}

class _AdminLoginState extends State<AdminLogin> {
  final TextEditingController usernameController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    usernameController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> _loginAdminWithFirestoreCheck() async {
    final String username = usernameController.text.trim();
    final String password = passwordController.text.trim();

    if (username.isEmpty || password.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        backgroundColor: Colors.redAccent,
        content: Text("Username and Password cannot be empty."),
      ));
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      QuerySnapshot adminQuery = await FirebaseFirestore.instance
          .collection("Admins")
          .where("username", isEqualTo: username)
          .limit(1)
          .get();

      if (adminQuery.docs.isNotEmpty) {
        DocumentSnapshot adminDoc = adminQuery.docs.first;
        Map<String, dynamic> adminData =
            adminDoc.data() as Map<String, dynamic>;
        final String adminDocumentId = adminDoc.id;

        // TODO(SECURITY-CRITICAL): Migrate admin authentication before production!
        // ──────────────────────────────────────────────────────────────────────
        // CURRENT STATE: Plaintext password comparison — NOT SECURE.
        //
        // MIGRATION OPTIONS (pick one):
        //   Option A (Recommended): Use Firebase Authentication for admin users
        //     - Create admin accounts via Firebase Auth
        //     - Use signInWithEmailAndPassword() instead of Firestore lookup
        //     - Set custom claims for admin role verification
        //
        //   Option B: Hash passwords before storing in Firestore
        //     - Add 'crypto' or 'bcrypt' package
        //     - Hash password on registration: hashPassword(password)
        //     - Compare hashes on login: verifyPassword(input, storedHash)
        //
        //   Option C: Use Firebase Admin SDK via Cloud Function
        //     - Create a Cloud Function that verifies credentials
        //     - Call the function from the client
        // ──────────────────────────────────────────────────────────────────────
        if (adminData['password'] == password) {
          debugPrint(
              "AdminLogin (Firestore): Login success for ${adminData['username']}.");

          if (!mounted) return;
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => HomeAdmin(
                adminDetails: adminData,
                adminDocId: adminDocumentId,
              ),
            ),
          );
        } else {
          debugPrint(
              "AdminLogin (Firestore): Password incorrect for username: $username");
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                backgroundColor: Colors.redAccent,
                content: Text("Invalid username or password.")),
          );
        }
      } else {
        debugPrint("AdminLogin (Firestore): Username not found: $username");
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              backgroundColor: Colors.redAccent,
              content: Text("Invalid username or password.")),
        );
      }
    } catch (e) {
      debugPrint("AdminLogin (Firestore): An error occurred: $e");
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            backgroundColor: Colors.redAccent,
            content: Text("An error occurred: ${e.toString()}")),
      );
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
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: AppColors.primary),
          onPressed: () {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const SignUp()),
            );
          },
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // FIX: Replaced missing Image.asset("images/onboarding.png")
              // with a safe Icon Container to prevent crash.
              Container(
                height: MediaQuery.of(context).size.height * 0.25,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Center(
                  child: Icon(
                    Icons.admin_panel_settings, // Relevant Icon for Admin
                    size: 80,
                    color: AppColors.primary,
                  ),
                ),
              ),

              const SizedBox(height: 20.0),
              const Center(
                child: Text(
                  "Admin Panel",
                  style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 30.0,
                      fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 30.0),
              const Text(
                "Admin Username",
                style: TextStyle(
                    color: Colors.black,
                    fontSize: 20.0,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10.0),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20.0),
                decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(10)),
                child: TextField(
                  controller: usernameController,
                  decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: "Enter Admin Username",
                      hintStyle: TextStyle(
                          color: Colors.black54,
                          fontSize: 18.0,
                          fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: 30.0),
              const Text(
                "Password",
                style: TextStyle(
                    color: Colors.black,
                    fontSize: 20.0,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10.0),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20.0),
                decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(10)),
                child: TextField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: "Enter Password",
                      hintStyle: TextStyle(
                          color: Colors.black54,
                          fontSize: 18.0,
                          fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: 40.0),
              GestureDetector(
                onTap: _isLoading ? null : _loginAdminWithFirestoreCheck,
                child: Center(
                  child: Container(
                    width: 200,
                    height: 50,
                    decoration: BoxDecoration(
                        color:
                            _isLoading ? Colors.grey : AppColors.primary,
                        borderRadius: BorderRadius.circular(10)),
                    child: Center(
                      child: _isLoading
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                              "LogIn",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 22.0,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
