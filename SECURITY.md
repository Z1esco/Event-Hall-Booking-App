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
  - android/app/google-services.json (Firebase Android config)
  - ios/Runner/GoogleService-Info.plist (Firebase iOS config)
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
- Commit `lib/firebase_options.dart` so teammates and CI can build reliably
- Store Google Services JSON files locally only
- Keep sensitive Firebase service-account files out of source control
- Use Firebase Security Rules for data protection

**DON'T:**
- Hardcode Firebase keys in source code
- Commit google-services.json or GoogleService-Info.plist
- Share Firebase config files in repositories or documentation

> Note: `lib/firebase_options.dart` contains Firebase client app configuration,
> not admin credentials. It may be safely version-controlled for app builds.

### Payment Keys

No Stripe publishable key is currently hardcoded in the Flutter codebase.
If payment gateway keys are introduced later, store them in environment
configuration (or Remote Config where appropriate), never in source files.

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
for file in "google-services.json" ".env" "local.properties"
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

- **AES-256 CBC**: Used for selected sensitive values with a key stored in secure storage or derived from the server-provided encryption seed after sign-in.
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

- **Scope**: AES-256 encryption is applied to selected sensitive fields before they are stored. Decryption happens client-side, so a compromised device with an active session could theoretically decrypt its own accessible data.
- **Mitigation**: Root/jailbreak detection (`exit(0)`) and App Check significantly reduce the likelihood of an attacker gaining access to a decryption-capable environment.

### Host Evidence Verification

- **Scope**: Host approval relies on uploaded business license, national ID PDF, and selfie evidence. Evidence collection happens on the client, so it must not be treated as privileged approval by itself.
- **Mitigation**: Role promotion is performed by Cloud Functions with Admin SDK privileges. Firestore rules block clients from writing `role`, `isHost`, and other privilege fields directly.

### Firebase-Managed Infrastructure

- **Scope**: Halla relies on Firebase-managed infrastructure (Auth, Firestore, Storage, Functions). Firebase handles physical security, server patching, and network-level DDoS protection.
- **Implication**: The security posture is bounded by Firebase's own [Compliance & Security certifications](https://firebase.google.com/support/privacy). Custom encryption (AES-256) provides defense-in-depth beyond Firebase's built-in protections.

---

## 🔍 MobSF Static Analysis Triage

Running MobSF (Mobile Security Framework) against a release APK produces ten findings. Each one is triaged below against the actual codebase. **Most are matches in transitive dependencies (Flutter engine, Firebase SDK, Google Play Services, OkHttp), not application code.** Findings that *do* concern app code have already been addressed.

### ✅ Addressed in code

| MobSF | OWASP / CWE | What MobSF saw | Status in this codebase |
| :--- | :--- | :--- | :--- |
| **#7 — AES/CBC/PKCS7 padding (HIGH)** | M5 / CWE-649 / MASVS-CRYPTO-3 | The legacy encryption mode used CBC, which lacks built-in integrity and is vulnerable to padding-oracle attacks. | **Fixed.** [`lib/services/encryption_service.dart`](lib/services/encryption_service.dart) now uses **AES-256-GCM** (authenticated encryption / AEAD) for all new ciphertexts, with a 96-bit IV per NIST SP 800-38D and a 128-bit GCM auth tag. New writes carry a `v2:` wire-format prefix; the service still decrypts older `v1` (CBC + IV) and `v0` (legacy CBC) records for backward compatibility, and tampered ciphertext is now rejected at decrypt time. Verified by [`test/encryption_service_test.dart`](test/encryption_service_test.dart). |
| **#1 — App logs information** | MASVS-STORAGE-3 / CWE-532 | Any `Log`/`debugPrint` call. | **Mitigated.** Flutter strips `debugPrint` from release/profile builds automatically. In addition, debug logs that previously echoed raw email, phone, or name values now log presence (`[loaded]` / `[empty]`) or the rejected field name only. |

### ℹ️ Expected and documented (no code change needed)

| MobSF | OWASP / CWE | What it actually is here |
| :--- | :--- | :--- |
| **#4 — Hardcoded sensitive information** | M9 / CWE-312 / MASVS-STORAGE-14 | The Firebase configuration in [`lib/firebase_options.dart`](lib/firebase_options.dart) — these are **public client identifiers**, not secrets. They are expected to ship inside the APK. Authentication and authorisation are enforced by Firebase App Check, Firestore Security Rules, and Cloud Functions. See the **Firebase Configuration** section above. |
| **#5 — Clipboard usage** | MASVS-STORAGE-10 | Inherited from Flutter's `TextField` widget (`io/flutter/plugin/editing/d.java`), which exposes copy/paste as a standard OS feature. Password fields use `obscureText: true`, which the platform uses to disable clipboard preview on supported OS versions. |
| **#9 — External storage read/write** | M2 / MASVS-STORAGE-2 / CWE-276 | Required by `image_picker` and `file_picker` for selfie / national-ID / receipt / hall-image uploads. Selected files are streamed directly to Firebase Storage; the application does **not** persist sensitive data on external storage. |
| **#10 — Temp file creation** | M2 / MASVS-STORAGE-2 / CWE-276 | `image_picker` writes a compressed copy of the chosen image to the app's temp directory before upload. The OS reclaims temp storage; the app does not place secrets there. |

### 🛡️ False positives — third-party / Flutter engine code

The following findings come from compiled, obfuscated Java classes inside the APK (`k1/Q1.java`, `S1/g.java`, etc.), **not from anything in `lib/`.** They originate from the Flutter engine, Firebase SDK, Google Play Services, OkHttp, and other transitive dependencies that this project does not author.

| MobSF | What MobSF saw | Why it does not affect application code |
| :--- | :--- | :--- |
| **#2 — Insecure RNG (`java.util.Random`)** | Found in third-party Java classes. | Application crypto uses `Key.fromSecureRandom(32)` and `IV.fromSecureRandom(12)`, which are backed by Dart's `Random.secure()` (cryptographically strong). |
| **#3 — Raw SQL queries** | `shared_preferences` plugin uses SQLite under the hood on Android. | The application never constructs SQL strings or accepts user input into a query. All persistence goes through Firestore (parameterised) or `shared_preferences` (key/value). |
| **#6 — MD5 hash** | Used by Google Play Services and Firebase SDK for ETags / cache keys. | Application hashing uses **SHA-256** exclusively (`crypto` package). |
| **#8 — SHA-1 hash** | Used by Android signing certificate handling and Google API libraries. | Application hashing uses SHA-256. |

### Re-running MobSF

If you re-run MobSF against a fresh release build, expect findings #2, #3, #5, #6, #8, #9, and #10 to remain. They are inherent to the chosen Flutter + Firebase stack and accepting them is consistent with the OWASP MASVS guidance to evaluate findings in context rather than scrub them blindly.

---

## 🚨 Incident Response

If credentials are accidentally committed:

1. **Immediately rotate** the exposed credentials
2. **Rewrite history** with modern tooling (`git filter-repo` or BFG), then
  force-push only after coordinating with collaborators.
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

**Last Updated**: May 16, 2026  
**Last Deep Scan**: 2026-05-16 — All automated checks passed; no code changes were made during this scan.  
**Status**: Active

## Production Verification

- **2026-05-16**: Deployed Firestore rules, Hosting, and Cloud Functions. Live hosting responses include `Strict-Transport-Security`, `Content-Security-Policy`, `X-Frame-Options`, `X-Content-Type-Options`, and `Referrer-Policy`. App Check enforcement is active on key callable Cloud Functions (code-level verification).

- **2026-05-16**: Deployed Cloud Storage security rules (`storage.rules`) and verified compilation and release.
