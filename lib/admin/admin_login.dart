import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'home_admin.dart';
import 'package:eventbookingapp/pages/signup.dart';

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

        // ⚠️ SECURITY WARNING: Plain-text password comparison
        // This is NOT secure for production use.
        // RECOMMENDED SOLUTIONS:
        // 1. Migrate to Firebase Authentication for admin users
        // 2. Or implement password hashing (bcrypt/scrypt) before storing
        // 3. Never store passwords in plain text in Firestore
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
          icon: const Icon(Icons.arrow_back_ios_new, color: Color(0xff6351ec)),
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
                  color: const Color(0xfff1f3ff), // Light theme color
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Center(
                  child: Icon(
                    Icons.admin_panel_settings, // Relevant Icon for Admin
                    size: 80,
                    color: Color(0xff6351ec),
                  ),
                ),
              ),

              const SizedBox(height: 20.0),
              const Center(
                child: Text(
                  "Admin Panel",
                  style: TextStyle(
                      color: Color(0xff6351ec),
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
                    color: const Color(0xFFececf8),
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
                    color: const Color(0xFFececf8),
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
                        _isLoading ? Colors.grey : const Color(0xff6351ec),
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