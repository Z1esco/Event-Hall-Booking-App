# Security Policy & Guidelines

## Overview

This document outlines security best practices and guidelines for the Halla Event Hall Booking Platform project.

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

## 🔍 Data Protection

### Encryption

- **AES-256**: Used for sensitive data in app
- **HTTPS Only**: All network traffic encrypted
- **Firebase Rules**: Restrict unauthorized access via security rules

### Privacy

- User data: End-to-end encrypted where applicable
- Payment data: Never store sensitive card info (Stripe handles this)
- PII: Encrypted at rest in Firestore
- Audit logs: Retained for security analysis

### Advanced Mitigations

- **Root/Jailbreak Detection**: The app refuses to boot on compromised OS environments to prevent memory hooking and dynamic analysis (e.g., using Frida).
- **Firebase App Check**: Validates the application’s Play Integrity / DeviceCheck attestation before allowing backend interaction, dropping requests from bots or tampered APKs.
- **Custom Claims (RBAC)**: Role assignment (e.g., granting Host status) is restricted to server-side Cloud Functions. Clients cannot artificially elevate their own privileges.

## 📋 Firestore Security Rules

Located in `firestore.rules`:

- ✅ User authentication required
- ✅ Role-based data access restrictions
- ✅ Field-level access control
- ✅ Read/Write rules validated

**Never disable security rules in production.**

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

## 📚 References

- [Firebase Security Best Practices](https://firebase.google.com/docs/rules)
- [OWASP Mobile Security](https://owasp.org/www-project-mobile-top-10/)
- [Dart Security Best Practices](https://dart.dev/guides/security)
- [Stripe Security](https://stripe.com/docs/security)

## Questions?

Contact the security team or create a private security issue.

---

**Last Updated**: April 2026  
**Status**: Active
