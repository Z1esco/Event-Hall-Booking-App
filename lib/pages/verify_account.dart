// ===========================================================================
// Account verification page
// - Shown after registration
// - User chooses to verify via Email or Phone
// - Email: sends Firebase verification link
// - Phone: sends SMS OTP, 6-digit code entry
// ===========================================================================

import 'dart:async';
import 'package:eventbookingapp/services/input_validation_service.dart';
import 'package:eventbookingapp/pages/bottomnav.dart';
import 'package:eventbookingapp/services/auth.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/masking_service.dart';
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
  // ── State ──
  // null = chooser, 'email' = email flow, 'phone' = phone flow
  String? _selectedMethod;
  bool _isLoading = false;
  String? _errorMessage;
  bool _emailAlreadyVerified = false;
  bool _phoneAlreadyVerified = false;

  // Email verification
  bool _emailSent = false;
  Timer? _emailCheckTimer;

  // Phone verification
  String? _verificationId;
  bool _codeSent = false;
  String? _phoneToVerify;
  late final TextEditingController _phoneController;
  final List<TextEditingController> _otpControllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes = List.generate(6, (_) => FocusNode());

  @override
  void initState() {
    super.initState();
    _phoneController = TextEditingController(text: widget.phone);
    _loadCurrentVerificationState();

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
        _phoneToVerify = widget.phone.isNotEmpty ? widget.phone : null;
        if (widget.phone.isNotEmpty) {
          _phoneController.text = widget.phone;
        }
        _sendPhoneVerification();
      }
    });
  }

  Future<void> _loadCurrentVerificationState() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await user.reload();
    final refreshed = FirebaseAuth.instance.currentUser;
    if (!mounted || refreshed == null) return;

    final emailVerified = refreshed.emailVerified;
    final phoneVerified =
        refreshed.phoneNumber != null && refreshed.phoneNumber!.isNotEmpty;

    setState(() {
      _emailAlreadyVerified = emailVerified;
      _phoneAlreadyVerified = phoneVerified;
    });

    final needsEmail = widget.allowEmailMethod && widget.email.isNotEmpty;
    final needsPhone = widget.allowPhoneMethod;
    final hasPendingVerification =
        (needsEmail && !emailVerified) || (needsPhone && !phoneVerified);

    if (!hasPendingVerification) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _navigateToHome();
      });
    }
  }

  @override
  void dispose() {
    _emailCheckTimer?.cancel();
    _phoneController.dispose();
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
    if (_emailAlreadyVerified) {
      _navigateToHome();
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;
      // ignore: avoid_print
      print(
          '[Verify] currentUser: ${user?.uid}, email: ${user?.email}, emailVerified: ${user?.emailVerified}');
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
          _errorMessage = AppErrorMessages.forUser(e);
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
      setState(() => _emailAlreadyVerified = true);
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

  // Initiates SMS-based phone verification using Firebase Auth.
  // It triggers a 6-digit OTP to be sent to the user's phone number.
  // On Android, if the SIM card is present, it may auto-verify without manual entry.
  Future<void> _sendPhoneVerification() async {
    if (_phoneAlreadyVerified) {
      _navigateToHome();
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final String inputPhone =
        widget.phone.isNotEmpty ? widget.phone : _phoneController.text.trim();
    final String normalizedPhone =
        inputPhone.replaceAll(RegExp(r'[^+0-9]'), '');

    if (!InputValidationService().isValidPhone(inputPhone)) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage =
              'Please enter a valid phone number including the country code.';
        });
      }
      return;
    }

    _phoneToVerify = normalizedPhone;

    try {
      await AuthMethods().verifyPhoneNumber(
        phoneNumber: normalizedPhone,
        verificationCompleted: (PhoneAuthCredential credential) async {
          // Auto-verification (Android only)
          bool success = await AuthMethods().linkPhoneCredential(
            credential.verificationId ?? '',
            credential.smsCode ?? '',
            phoneNumber: _phoneToVerify,
          );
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
          _errorMessage = AppErrorMessages.forUser(e);
        });
      }
    }
  }

  // Validates the 6-digit OTP entered by the user against the Firebase Auth backend.
  // Upon success, it permanently links the phone credential to the current user's account.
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
      bool success = await AuthMethods().linkPhoneCredential(
        _verificationId!,
        otp,
        phoneNumber: _phoneToVerify,
      );
      if (success && mounted) {
        setState(() => _phoneAlreadyVerified = true);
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
          _errorMessage = AppErrorMessages.forUser(e);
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
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, color: colorScheme.onSurface),
          onPressed: () {
            if (_selectedMethod != null) {
              _emailCheckTimer?.cancel();
              setState(() {
                _selectedMethod = null;
                _emailSent = false;
                _codeSent = false;
                _verificationId = null;
                _errorMessage = null;
                for (var controller in _otpControllers) {
                  controller.clear();
                }
              });
            } else {
              Navigator.pop(context);
            }
          },
        ),
        title: Text(
          'Verify Account',
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer.withValues(alpha: 0.8),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _selectedMethod == null
                        ? Icons.verified_user_outlined
                        : _selectedMethod == 'email'
                            ? Icons.email_outlined
                            : Icons.phone_android_rounded,
                    size: 48,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  _selectedMethod == null
                      ? 'Choose Verification Method'
                      : _selectedMethod == 'email'
                          ? 'Verify Your Email'
                          : 'Verify Your Phone',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _selectedMethod == null
                      ? 'How would you like to verify your account?'
                      : _selectedMethod == 'email'
                          ? 'We\'ll send a verification link to\n${MaskingService.maskEmail(widget.email)}'
                          : _codeSent
                              ? 'Enter the 6-digit code sent to\n${MaskingService.maskPhone(_phoneToVerify ?? widget.phone)}'
                              : widget.phone.isNotEmpty
                                  ? 'We\'ll send a verification code to\n${MaskingService.maskPhone(widget.phone)}'
                                  : 'Enter your phone number to receive a verification code.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 32),
                if (_errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: colorScheme.error.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          color: colorScheme.error,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(
                              color: colorScheme.onErrorContainer,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                if (_selectedMethod == null) _buildMethodChooser(),
                if (_selectedMethod == 'email') _buildEmailVerification(),
                if (_selectedMethod == 'phone') _buildPhoneVerification(),
                if (widget.showSkip) ...[
                  const SizedBox(height: 24),
                  TextButton(
                    onPressed: _navigateToHome,
                    child: Text(
                      'Skip for now',
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 14,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // Sub-widgets
  // ════════════════════════════════════════════════════════════════════════════

  Widget _buildMethodChooser() {
    final colorScheme = Theme.of(context).colorScheme;
    final canShowEmail = widget.allowEmailMethod &&
        widget.email.isNotEmpty &&
        !_emailAlreadyVerified;
    final canShowPhone = widget.allowPhoneMethod && !_phoneAlreadyVerified;

    if (!canShowEmail && !canShowPhone) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colorScheme.tertiaryContainer.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Row(
          children: [
            Icon(Icons.verified_user, color: colorScheme.onTertiaryContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Your available methods are already verified.',
                style: TextStyle(color: colorScheme.onTertiaryContainer),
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
            subtitle: widget.phone.isNotEmpty
                ? MaskingService.maskPhone(widget.phone)
                : 'Enter and verify your phone number',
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
    final colorScheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colorScheme.outlineVariant),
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
                color: colorScheme.primaryContainer.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(14),
              ),
              child:
                  Icon(icon, color: colorScheme.onPrimaryContainer, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface)),
                  const SizedBox(height: 4),
                  Text(subtitle,
                      style: TextStyle(
                          fontSize: 13, color: colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios_rounded,
                size: 16, color: colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  Widget _buildEmailVerification() {
    final colorScheme = Theme.of(context).colorScheme;
    if (_isLoading && !_emailSent) {
      return Center(
          child: CircularProgressIndicator(color: colorScheme.primary));
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colorScheme.secondaryContainer.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Row(
            children: [
              Icon(Icons.check_circle_outline,
                  color: colorScheme.onSecondaryContainer, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Verification email sent! Check your inbox.',
                  style: TextStyle(
                      color: colorScheme.onSecondaryContainer, fontSize: 14),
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
              backgroundColor: colorScheme.primary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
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
          child: Text('Resend verification email',
              style: TextStyle(
                  color: colorScheme.primary, fontWeight: FontWeight.w500)),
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
              style: TextStyle(color: colorScheme.onSurfaceVariant)),
        ),
      ],
    );
  }

  Widget _buildPhoneVerification() {
    final colorScheme = Theme.of(context).colorScheme;
    if (_isLoading && !_codeSent) {
      return Center(
          child: CircularProgressIndicator(color: colorScheme.primary));
    }

    if (!_codeSent) {
      return Column(
        children: [
          TextField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Phone number',
              hintText: '+60 123 456 789',
              filled: true,
              fillColor: colorScheme.surfaceContainerLowest,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: colorScheme.outlineVariant),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: colorScheme.primary, width: 2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _sendPhoneVerification,
              style: ElevatedButton.styleFrom(
                backgroundColor: colorScheme.primary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text(
                      'Send verification code',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        // OTP input
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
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
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface),
                  decoration: InputDecoration(
                    counterText: '',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          BorderSide(color: colorScheme.primary, width: 2),
                    ),
                    filled: true,
                    fillColor: colorScheme.surfaceContainerLowest,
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
                      String otp = _otpControllers.map((c) => c.text).join();
                      if (otp.length == 6) {
                        _verifyOtp();
                      }
                    }
                  },
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 24),

        // Verify button
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _verifyOtp,
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.primary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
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
          child: Text('Resend code',
              style: TextStyle(
                  color: colorScheme.primary, fontWeight: FontWeight.w500)),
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
              style: TextStyle(color: colorScheme.onSurfaceVariant)),
        ),
      ],
    );
  }
}
