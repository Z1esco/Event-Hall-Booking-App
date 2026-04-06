// ===========================================================================
// Account verification page
// - Shown after registration
// - User chooses to verify via Email or Phone
// - Email: sends Firebase verification link
// - Phone: sends SMS OTP, 6-digit code entry
// ===========================================================================

import 'dart:async';
import 'package:eventbookingapp/pages/bottomnav.dart';
import 'package:eventbookingapp/services/auth.dart';
import 'package:eventbookingapp/services/masking_service.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class VerifyAccountPage extends StatefulWidget {
  final String email;
  final String phone;
  final bool allowEmailMethod;
  final bool allowPhoneMethod;
  final String? initialMethod;
  final bool returnAfterSuccess;
  final bool showSkip;

  const VerifyAccountPage({
    Key? key,
    required this.email,
    required this.phone,
    this.allowEmailMethod = true,
    this.allowPhoneMethod = true,
    this.initialMethod,
    this.returnAfterSuccess = false,
    this.showSkip = true,
  }) : super(key: key);

  @override
  State<VerifyAccountPage> createState() => _VerifyAccountPageState();
}

class _VerifyAccountPageState extends State<VerifyAccountPage> {
  static const Color _accent = AppColors.primary;

  // ── State ──
  // null = chooser, 'email' = email flow, 'phone' = phone flow
  String? _selectedMethod;
  bool _isLoading = false;
  String? _errorMessage;

  // Email verification
  bool _emailSent = false;
  Timer? _emailCheckTimer;

  // Phone verification
  String? _verificationId;
  bool _codeSent = false;
  final List<TextEditingController> _otpControllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes = List.generate(6, (_) => FocusNode());

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      String? method = widget.initialMethod;
      if (method == null) {
        if (widget.allowEmailMethod && !widget.allowPhoneMethod) {
          method = 'email';
        } else if (!widget.allowEmailMethod && widget.allowPhoneMethod) {
          method = 'phone';
        }
      }

      if (method == null) return;

      setState(() {
        _selectedMethod = method;
      });

      if (method == 'email') {
        _sendEmailVerification();
      } else if (method == 'phone') {
        _sendPhoneVerification();
      }
    });
  }

  @override
  void dispose() {
    _emailCheckTimer?.cancel();
    for (var c in _otpControllers) {
      c.dispose();
    }
    for (var f in _otpFocusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  // ════════════════════════════════════════════════════════════════════════════
  // Email verification flow
  // ════════════════════════════════════════════════════════════════════════════

  Future<void> _sendEmailVerification() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;
      // ignore: avoid_print
      print('[Verify] currentUser: ${user?.uid}, email: ${user?.email}, emailVerified: ${user?.emailVerified}');
      await AuthMethods().sendEmailVerification();
      // ignore: avoid_print
      print('[Verify] sendEmailVerification completed without error');
      if (mounted) {
        setState(() {
          _emailSent = true;
          _isLoading = false;
        });
      }
      _startEmailCheckTimer();
    } catch (e) {
      // ignore: avoid_print
      print('[Verify] sendEmailVerification FAILED: $e');
      if (mounted) {
        setState(() {
          _errorMessage = 'Failed to send verification email: $e';
          _isLoading = false;
        });
      }
    }
  }

  void _startEmailCheckTimer() {
    _emailCheckTimer?.cancel();
    _emailCheckTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      bool verified = await AuthMethods().isEmailVerified();
      if (verified && mounted) {
        _emailCheckTimer?.cancel();
        _navigateToHome();
      }
    });
  }

  Future<void> _checkEmailManually() async {
    setState(() => _isLoading = true);
    bool verified = await AuthMethods().isEmailVerified();
    if (verified && mounted) {
      _emailCheckTimer?.cancel();
      _navigateToHome();
    } else if (mounted) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Email not verified yet. Please check your inbox.';
      });
    }
  }

  // ════════════════════════════════════════════════════════════════════════════
  // Phone verification flow
  // ════════════════════════════════════════════════════════════════════════════

  Future<void> _sendPhoneVerification() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await AuthMethods().verifyPhoneNumber(
        phoneNumber: widget.phone,
        verificationCompleted: (PhoneAuthCredential credential) async {
          // Auto-verification (Android only)
          bool success =
              await AuthMethods().linkPhoneCredential(credential.verificationId ?? '', credential.smsCode ?? '');
          if (success && mounted) {
            _navigateToHome();
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          if (mounted) {
            setState(() {
              _isLoading = false;
              _errorMessage = e.message ?? 'Phone verification failed';
            });
          }
        },
        codeSent: (String verificationId, int? resendToken) {
          if (mounted) {
            setState(() {
              _verificationId = verificationId;
              _codeSent = true;
              _isLoading = false;
            });
          }
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to send verification code: $e';
        });
      }
    }
  }

  Future<void> _verifyOtp() async {
    String otp = _otpControllers.map((c) => c.text).join();
    if (otp.length != 6) {
      setState(() => _errorMessage = 'Please enter the full 6-digit code');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      bool success =
          await AuthMethods().linkPhoneCredential(_verificationId!, otp);
      if (success && mounted) {
        _navigateToHome();
      } else if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Invalid verification code. Please try again.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Verification failed: $e';
        });
      }
    }
  }

  // ════════════════════════════════════════════════════════════════════════════
  // Navigation
  // ════════════════════════════════════════════════════════════════════════════

  void _navigateToHome() {
    if (widget.returnAfterSuccess) {
      Navigator.pop(context, true);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Account verified successfully!'),
      backgroundColor: Colors.green,
    ));
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const BottomNav()),
      (route) => false,
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // BUILD
  // ════════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black),
          onPressed: () {
            if (_selectedMethod != null) {
              // Go back to method chooser, not out of the page
              _emailCheckTimer?.cancel();
              setState(() {
                _selectedMethod = null;
                _emailSent = false;
                _codeSent = false;
                _verificationId = null;
                _errorMessage = null;
                for (var c in _otpControllers) {
                  c.clear();
                }
              });
            } else {
              Navigator.pop(context);
            }
          },
        ),
        title: const Text('Verify Account',
            style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
                fontSize: 20)),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            // Icon
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _accent.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _selectedMethod == null
                    ? Icons.verified_user_outlined
                    : _selectedMethod == 'email'
                        ? Icons.email_outlined
                        : Icons.phone_android_rounded,
                size: 48,
                color: _accent,
              ),
            ),
            const SizedBox(height: 24),

            // Title
            Text(
              _selectedMethod == null
                  ? 'Choose Verification Method'
                  : _selectedMethod == 'email'
                      ? 'Verify Your Email'
                      : 'Verify Your Phone',
              style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87),
            ),
            const SizedBox(height: 8),

            // Subtitle
            Text(
              _selectedMethod == null
                  ? 'How would you like to verify your account?'
                  : _selectedMethod == 'email'
                      ? 'We\'ll send a verification link to\n${MaskingService.maskEmail(widget.email)}'
                      : _codeSent
                          ? 'Enter the 6-digit code sent to\n${MaskingService.maskPhone(widget.phone)}'
                          : 'We\'ll send a verification code to\n${MaskingService.maskPhone(widget.phone)}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 32),

            // Error message
            if (_errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: Colors.red.shade600, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(_errorMessage!,
                          style: TextStyle(
                              color: Colors.red.shade700, fontSize: 13)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Content based on state
            if (_selectedMethod == null) _buildMethodChooser(),
            if (_selectedMethod == 'email') _buildEmailVerification(),
            if (_selectedMethod == 'phone') _buildPhoneVerification(),

            // Skip button
            if (widget.showSkip) ...[
              const SizedBox(height: 24),
              TextButton(
                onPressed: _navigateToHome,
                child: Text(
                  'Skip for now',
                  style: TextStyle(
                      color: Colors.grey.shade500,
                      fontSize: 14,
                      decoration: TextDecoration.underline),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // Sub-widgets
  // ════════════════════════════════════════════════════════════════════════════

  Widget _buildMethodChooser() {
    final canShowEmail = widget.allowEmailMethod && widget.email.isNotEmpty;
    final canShowPhone = widget.allowPhoneMethod && widget.phone.isNotEmpty;

    if (!canShowEmail && !canShowPhone) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.green.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.green.shade200),
        ),
        child: Row(
          children: [
            Icon(Icons.verified_user, color: Colors.green.shade700),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Your available methods are already verified.',
                style: TextStyle(color: Colors.green.shade800),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (canShowEmail)
          _buildMethodCard(
            icon: Icons.email_outlined,
            title: 'Verify via Email',
            subtitle: MaskingService.maskEmail(widget.email),
            onTap: () {
              setState(() => _selectedMethod = 'email');
              _sendEmailVerification();
            },
          ),
        if (canShowEmail && canShowPhone) const SizedBox(height: 16),
        if (canShowPhone)
          _buildMethodCard(
            icon: Icons.phone_android_rounded,
            title: 'Verify via Phone',
            subtitle: MaskingService.maskPhone(widget.phone),
            onTap: () {
              setState(() => _selectedMethod = 'phone');
              _sendPhoneVerification();
            },
          ),
      ],
    );
  }

  Widget _buildMethodCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: _accent, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87)),
                  const SizedBox(height: 4),
                  Text(subtitle,
                      style: TextStyle(
                          fontSize: 13, color: Colors.grey.shade500)),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios_rounded,
                size: 16, color: Colors.grey.shade400),
          ],
        ),
      ),
    );
  }

  Widget _buildEmailVerification() {
    if (_isLoading && !_emailSent) {
      return const Center(child: CircularProgressIndicator(color: _accent));
    }

    return Column(
      children: [
        // Success indicator
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.green.shade200),
          ),
          child: Row(
            children: [
              Icon(Icons.check_circle_outline,
                  color: Colors.green.shade600, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Verification email sent! Check your inbox.',
                  style: TextStyle(
                      color: Colors.green.shade700, fontSize: 14),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Check verification button
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _checkEmailManually,
            style: ElevatedButton.styleFrom(
              backgroundColor: _accent,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: _isLoading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2))
                : const Text("I've Verified My Email",
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
          ),
        ),

        const SizedBox(height: 12),

        // Resend
        TextButton(
          onPressed: _isLoading ? null : _sendEmailVerification,
          child: const Text('Resend verification email',
              style: TextStyle(color: _accent, fontWeight: FontWeight.w500)),
        ),

        // Change method
        TextButton(
          onPressed: () {
            _emailCheckTimer?.cancel();
            setState(() {
              _selectedMethod = null;
              _emailSent = false;
              _errorMessage = null;
            });
          },
          child: Text('Use a different method',
              style: TextStyle(color: Colors.grey.shade600)),
        ),
      ],
    );
  }

  Widget _buildPhoneVerification() {
    if (_isLoading && !_codeSent) {
      return const Center(child: CircularProgressIndicator(color: _accent));
    }

    if (!_codeSent) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        // OTP input
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(6, (index) {
            return Container(
              width: 48,
              height: 56,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              child: TextField(
                controller: _otpControllers[index],
                focusNode: _otpFocusNodes[index],
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                maxLength: 1,
                style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87),
                decoration: InputDecoration(
                  counterText: '',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _accent, width: 2),
                  ),
                  filled: true,
                  fillColor: Colors.grey.shade50,
                ),
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (value) {
                  if (value.isNotEmpty && index < 5) {
                    _otpFocusNodes[index + 1].requestFocus();
                  } else if (value.isEmpty && index > 0) {
                    _otpFocusNodes[index - 1].requestFocus();
                  }
                  // Auto-submit when all filled
                  if (index == 5 && value.isNotEmpty) {
                    String otp =
                        _otpControllers.map((c) => c.text).join();
                    if (otp.length == 6) {
                      _verifyOtp();
                    }
                  }
                },
              ),
            );
          }),
        ),
        const SizedBox(height: 24),

        // Verify button
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _verifyOtp,
            style: ElevatedButton.styleFrom(
              backgroundColor: _accent,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: _isLoading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2))
                : const Text('Verify Code',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
          ),
        ),

        const SizedBox(height: 12),

        // Resend
        TextButton(
          onPressed: _isLoading ? null : _sendPhoneVerification,
          child: const Text('Resend code',
              style: TextStyle(color: _accent, fontWeight: FontWeight.w500)),
        ),

        // Change method
        TextButton(
          onPressed: () {
            setState(() {
              _selectedMethod = null;
              _codeSent = false;
              _verificationId = null;
              _errorMessage = null;
              for (var c in _otpControllers) {
                c.clear();
              }
            });
          },
          child: Text('Use a different method',
              style: TextStyle(color: Colors.grey.shade600)),
        ),
      ],
    );
  }
}
