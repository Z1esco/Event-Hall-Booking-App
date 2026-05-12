# Security Policy & Guidelines

## Security Philosophy

Halla follows a **zero-trust, defense-in-depth** security model. No component — client, network, or database — is inherently trusted. Every layer of the stack enforces its own security controls:

- **Client-side**: AES-256 encryption, OS-level Keystore/Keychain isolation, root/jailbreak detection, and input sanitization.
- **Network**: All traffic over HTTPS; Firebase App Check validates device integrity before allowing backend access.
- **Server-side**: Cloud Functions enforce Role-Based Access Control (RBAC); Firestore Security Rules restrict data access per authenticated user role.
- **Database**: Atomic transactions prevent race conditions; field-level security rules govern read/write access.

---

## Overview

This document outlines security best practices and guidelines for the Halla Event Hall Booking Platform project. It covers credential management, encryption, authentication, Firestore rules, and vulnerability disclosure.

---

## 🔐 Never Commit These Files

### Critical - API Keys & Credentials

```
❌ DO NOT COMMIT:
  - lib/firebase_options.dart (contains API keys)
  - android/app/google-services.json (Firebase Android config)
  - ios/GoogleService-Info.plist (Firebase iOS config)
  - *.key, *.pem, *.p12 (SSL/TLS certificates)
  - .env files with real credentials
```

### High Priority - Local Configuration

```
❌ DO NOT COMMIT:
  - android/local.properties (SDK paths)
  - functions/node_modules/ (bloats repository)
  - ios/Pods/ (bloats repository)
```

### Properly Ignored

```
✅ ALREADY IN .gitignore:
  - build/ directories
  - .dart_tool/
  - .pub-cache/
  - node_modules/
  - All specified in .gitignore files
```

---

## 🛡️ Credential Management

### Firebase Configuration

**DO:**
- Get `firebase_options.dart` from `flutterfire configure`
- Store Google Services JSON files locally only
- Never commit Firebase credentials
- Use Firebase Security Rules for data protection

**DON'T:**
- Hardcode Firebase keys in source code
- Commit google-services.json or GoogleService-Info.plist
- Share Firebase config files in repositories or documentation

### Stripe Payment Keys

**CURRENT ISSUE:** Stripe key is hardcoded in `lib/services/data.dart`

**Fix Required:**
```dart
// ❌ CURRENT (INSECURE)
const String stripePublishableKey = "pk_test_...";

// ✅ RECOMMENDED
// Use Flutter Secure Storage or Firebase Remote Config
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

final storage = FlutterSecureStorage();
String? stripeKey = await storage.read(key: 'stripe_publishable_key');
```

### Environment Variables

**Use `.env.example` template** (committed to repo)
```
Copy .env.example to .env (NOT committed)
Fill in real values in .env
Load at runtime: flutter_dotenv or similar
```

---

## 🔑 API Keys & Credentials Strategy

### Development

1. Create `.env` file (file is ignored by Git)
2. Copy sensitive values from `.env.example`
3. Fill in your actual keys
4. Use environment-specific loading at runtime

### Production

1. **Firebase**: Use service account files managed by CI/CD
2. **Stripe**: Use restricted API keys from dashboard
3. **GitHub Actions/CI-CD**: Store secrets in platform-specific vaults:
   - GitHub: Settings → Secrets and variables → Actions
   - GitLab: Settings → CI/CD → Variables (protected, masked)
   - Firebase Hosting: Environment variables in `firebase.json`

---

## 🎯 Security Checklist

Before committing:

- [ ] No `.env` file with real credentials
- [ ] No `firebase_options.dart` if it contains real keys
- [ ] No `google-services.json` or `GoogleService-Info.plist`
- [ ] No `local.properties` or machine-specific configs
- [ ] No private keys (`.pem`, `.p12`, `.key`)
- [ ] No `node_modules/` or `Pods/` directories
- [ ] No API keys hardcoded in source files
- [ ] All secrets are in .gitignore

### Pre-commit Hook (Recommended)

Create `.git/hooks/pre-commit`:
```bash
#!/bin/bash

# Prevent accidental commits of sensitive files
for file in "lib/firebase_options.dart" "google-services.json" ".env" "local.properties"
do
  if git diff --cached --name-only | grep -q "$file"; then
    echo "❌ ERROR: Attempting to commit sensitive file: $file"
    echo "File is in .gitignore - add it to staging with: git add -f"
    exit 1
  fi
done

exit 0
```

---

## 🔍 Data Protection

### Encryption

- **AES-256 CBC**: Used for encrypting sensitive payloads locally with a key derived from the user's passcode before any network transmission.
- **SHA-256 Hashing**: Applied for one-way masking of identifiable fields (e.g., partial email hashes).
- **HTTPS Only**: All network traffic between the app and Firebase is encrypted in transit via TLS 1.3.
- **Firebase Rules**: Restrict unauthorized access via Firestore and Storage security rules.

### Privacy

- User data: End-to-end encrypted where applicable
- Payment data: Never store sensitive card info (Stripe handles this)
- PII: Encrypted at rest in Firestore
- Audit logs: Retained for security analysis

### Advanced Mitigations

- **Root/Jailbreak Detection** ([`lib/services/root_detection_service.dart`](lib/services/root_detection_service.dart)): The app performs runtime checks for `su` binaries, busybox, and other indicators of compromised OS environments. If detected, the app terminates immediately (`exit(0)`) to prevent memory hooking and dynamic analysis (e.g., using Frida).
- **Firebase App Check** ([`firebase_app_check`](https://firebase.flutter.dev/docs/app-check/overview/)): Validates the application's Play Integrity (Android) / DeviceCheck (iOS) attestation before allowing any backend interaction. Blocks requests from bots, emulators, or tampered APKs at the Firebase ingress level.
- **Custom Claims (RBAC)**: Role assignment (e.g., granting Host status) is restricted to server-side Cloud Functions. The client application code cannot artificially elevate its own privileges; any such attempt is rejected by Firestore rules and Cloud Function validators.

---

## 🔐 Authentication Security

Halla uses **Firebase Authentication** with multiple sign-in providers:

| Provider | Security Mechanism |
| :--- | :--- |
| **Google OAuth 2.0** | Token-based authentication using Google-issued ID tokens. The `google_sign_in` package handles token exchange; `firebase_auth` validates the credential server-side. |
| **Email / Password** | Passwords are hashed and salted by Firebase Identity Platform using bcrypt-class algorithms. The app never sees or stores the raw password. |
| **Phone (SMS)** | One-time passcodes sent via SMS. Firebase handles OTP verification; the app only receives an ID token upon successful verification. |

**Session Management**: Firebase Auth tokens are automatically refreshed by the SDK. The app uses `authStateChanges()` listener to react to session changes. On sign-out, the local `flutter_secure_storage` session cache is cleared.

---

## 📋 Firestore Security Rules

Located in [`firestore.rules`](firestore.rules). The rules enforce:

- ✅ **Authentication required**: All reads/writes require `request.auth != null`.
- ✅ **Role-based access**: Users can only read/write their own data unless explicitly granted Host or Admin access via custom claims.
- ✅ **Field-level control**: Sensitive fields (e.g., `paymentDetails`) are restricted to Admin only.
- ✅ **Data validation**: Incoming writes are validated for required fields, data types, and size limits.
- ✅ **Atomic transaction enforcement**: Booking confirmations require atomic batch writes to prevent race conditions.

**Never disable security rules in production.** Test rules in the Firebase Console Simulator before deploying.

---

## ⚠️ Known Limitations

### Device-Local Encryption

- **Scope**: AES-256 encryption is applied at the application layer *before* data is written to Firestore. While this protects data at rest in the database and in transit, decryption happens client-side. This means a compromised device with an active session could theoretically decrypt its own data.
- **Mitigation**: Root/jailbreak detection (`exit(0)`) and App Check significantly reduce the likelihood of an attacker gaining access to a decryption-capable environment.

### Client-Side ML Verification

- **Scope**: Face detection and text recognition (ML Kit) run entirely on-device for privacy and latency. This means verification logic is technically inspectable.
- **Mitigation**: The verification *result* is sent to a Cloud Function for server-side validation and role promotion. The client cannot self-approve. ML model integrity is verified via Play Integrity / DeviceCheck attestation.

### Firebase-Managed Infrastructure

- **Scope**: Halla relies on Firebase-managed infrastructure (Auth, Firestore, Storage, Functions). Firebase handles physical security, server patching, and network-level DDoS protection.
- **Implication**: The security posture is bounded by Firebase's own [Compliance & Security certifications](https://firebase.google.com/support/privacy). Custom encryption (AES-256) provides defense-in-depth beyond Firebase's built-in protections.

---

## 🚨 Incident Response

If credentials are accidentally committed:

1. **Immediately rotate** the exposed credentials
2. **Force push** to remove from history (only if not public):
   ```bash
   git filter-branch --tree-filter 'rm -f <file>' HEAD
   git push -f origin main
   ```
3. **Regenerate** Firebase/Stripe credentials in their dashboards
4. **Review** commit history for other exposure

---

## 📢 Responsible Disclosure

If you discover a security vulnerability in Halla, we appreciate your help in disclosing it responsibly.

### Reporting Process

1. **Do NOT** open a public GitHub issue for security vulnerabilities.
2. Send details to the project maintainer via a **private security advisory** on GitHub:
   - Navigate to the repository → **Security** tab → **Advisories** → **New advisory**.
   - Alternatively, email the project maintainer directly (see repository profile).
3. Include the following in your report:
   - Type of vulnerability
   - Steps to reproduce
   - Affected versions / components
   - Potential impact
   - Any suggested mitigation (if applicable)

### What to Expect

- **Acknowledgment** within 48 hours
- **Initial assessment** within 5 business days
- **Fix timeline** communicated based on severity (critical: 7 days, high: 14 days, medium: 30 days)
- **Credit** in the release notes / security advisory upon request

---

## 📚 References

- [Firebase Security Best Practices](https://firebase.google.com/docs/rules)
- [OWASP Mobile Top 10](https://owasp.org/www-project-mobile-top-10/)
- [Dart Security Best Practices](https://dart.dev/guides/security)
- [Stripe Security](https://stripe.com/docs/security)
- [Google Play Integrity API](https://developer.android.com/google/play/integrity)
- [Apple DeviceCheck](https://developer.apple.com/documentation/devicecheck)

---

**Last Updated**: May 2026  
**Status**: Active
