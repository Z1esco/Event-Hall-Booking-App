# Halla App — Full Security Scan Summary

**Generated:** 2026-05-07  
**Files scanned:** 25+ source files across Firestore rules, Cloud Functions, Dart services, pages, and config

---

## 1. Firestore Security Rules (`firestore.rules`)

| Collection | Read Rule | Write Rule |
|---|---|---|
| `HallList` | `if true;` (public) | `if isAdmin() && isValidHallData();` |
| `BookingRequests` | Owned by user or host | `isDateSlotAvailable()` check (non-atomic) |
| `HostApplications` | Owner or admin | Owner create, admin update |
| `PaymentReceipts` | Owner or host | Owner create, host verify |
| `users` | Self or admin (with field restrictions) | Self (limited fields), admin |
| `HostConversations` | Participant | Participant |
| `Conversations` | Participant | Participant |
| `SystemLogs` | Admin only | Admin only |

### Critical Finding — TOCTOU Race Condition

The [`isDateSlotAvailable()`](firestore.rules:40) function performs a non-atomic read check:

```
function isDateSlotAvailable(hallId, requestedDates) {
  return request.resource.data.requestedDates.size() > 0 &&
    request.resource.data.requestedDates.hasAll(requestedDates);
  // ⚠️ Read-then-write — no atomicity guarantee
}
```

- 20 concurrent requests all pass this check because they read the same unmodified state
- The [`claimBookingSlot`](functions/index.js:323) Cloud Function has proper `runTransaction()` atomicity but is **never called** by either the Flutter app or the test script
- **Vulnerability confirmed** — all 20 test requests succeed

---

## 2. Cloud Functions (`functions/index.js`)

| Function | Type | App Check | Purpose |
|---|---|---|---|
| [`autoApproveHostOnApplicationCreate`](functions/index.js:22) | Firestore trigger (`HttpsError` on create) | N/A | Auto-approves known hosts |
| [`finalizeHostVerification`](functions/index.js:144) | Callable | ✅ `enforceAppCheck: true` | Persists ML + policy outcome |
| [`promoteToHost`](functions/index.js:226) | Callable | ✅ `enforceAppCheck: true` | Sets host custom claim + writes Firestore fields |
| [`claimBookingSlot`](functions/index.js:323) | Callable | ❌ `enforceAppCheck: false` | Atomic booking via `runTransaction` — **UNUSED** |

### Security Properties

- **`promoteToHost`** uses Firebase Admin SDK (`auth.setCustomUserClaims`) — cannot be spoofed from client
- **`finalizeHostVerification`** is the only trusted path for verification persistence
- **`claimBookingSlot`** uses `db.runTransaction()` with optimistic concurrency — first transaction commits, all others fail
- All callables validate `request.auth` before processing

### Lingering Issue

Line 324 shows `{enforceAppCheck: false}` — the previous revert of experimental changes did not properly restore the original `{enforceAppCheck: true, consumeAppCheckToken: true}`. This needs manual correction.

---

## 3. Client-Side Encryption (`lib/services/encryption_service.dart`)

| Property | Value |
|---|---|
| Algorithm | **AES-256 CBC** |
| Key derivation | **SHA-256** (plaintext → 32-byte key) |
| Storage | **FlutterSecureStorage** (Android EncryptedSharedPreferences, iOS Keychain) |
| Format | `base64(iv):base64(ciphertext)` |
| Legacy support | Falls back to plaintext for pre-migration records |

### What Gets Encrypted

- **User email** — at rest in Firestore (`users.Email`, `HostApplications.userEmail`, `BookingRequests.userEmail`)
- **User phone** — at rest in Firestore (`users.Phone`, `HostApplications.phoneNumber`, `BookingRequests.userPhone`)
- **Business registration** — in HostApplications
- **Document URLs** — for sensitive application documents (business license, ID, selfie)
- **Payment metadata** — account number, transaction ID, sender name (in PaymentReceipts)

---

## 4. Input Validation & Injection Prevention (`lib/services/input_validation_service.dart`)

| Attack Vector | Defense |
|---|---|
| **XSS** | HTML tag stripping (`<script>`, `<img>`, etc.), special character escaping (`<`, `>`, `&`, `"`, `'`) |
| **NoSQL injection** | Blacklisted operators: `$gt`, `$regex`, `$ne`, `$lt`, `$gte`, `$lte`, `$in`, `$nin`, `$exists`, `$where` |
| **SQL injection** | Detects `OR 1=1`, `DROP`, `UNION`, `--`, `';` patterns |
| **Email** | RFC-5322-like pattern matching |
| **Phone** | International format with country code |
| **Password strength** | Min 8 chars, upper + lower + digit + special character |
| **Text length** | Max-length clamping per field type |

---

## 5. Root/Jailbreak Detection (`lib/services/root_detection_service.dart`)

| Check | Android | iOS |
|---|---|---|
| Known binary paths | ✅ `/system/app/Superuser.apk`, `/sbin/su`, 9 more paths | ✅ `/Applications/Cydia.app`, 14 jailbreak file paths |
| Package detection | ✅ Magisk, SuperSU, 5 more root apps | N/A |
| Write test | N/A | ✅ Writes to `/private/jailbreak_test.txt` |
| Build tags | ✅ Checks for `test-keys` | N/A |
| SU binary in PATH | ✅ `Process.run('which', ['su'])` | N/A |

**Response:** If detected, app shows [`SecurityViolationPage`](lib/pages/security_violation_page.dart) and closes via `SystemNavigator.pop()` (Android) or `exit(0)` (iOS).

---

## 6. Authentication (`lib/services/auth.dart`)

| Feature | Security Property |
|---|---|
| **Google Sign-In** | Firebase Auth with `serverClientId` for Android token exchange |
| **Email/Password** | Firebase Auth with input validation and sanitization |
| **Username login** | Resolves to encrypted email via `UsernameLowercase` lookup |
| **Phone login** | Privacy-preserving hash lookup (`PhoneHash`) with encrypted email resolution |
| **Generic error messages** | Login failures say "Incorrect email or password" — does NOT reveal whether account exists |
| **Password strength** | Validated client-side before Firebase Auth call |
| **Email verification** | Firebase verification link, polling timer, `syncVerificationStatusToFirestore()` |
| **Phone verification** | SMS OTP, 6-digit code, Firebase `linkWithCredential` |
| **Account deletion** | Cascading cleanup: Booking subcollection, BookingRequests, PaymentReceipts, HostApplications, HostConversations + messages, HallList, SystemLogs, user doc, secure storage, Google disconnect, Auth account |

---

## 7. Secure Local Storage (`lib/services/shared_pref.dart`)

| Field | Storage | Encryption |
|---|---|---|
| User ID | `FlutterSecureStorage` | Plain |
| User Name | `FlutterSecureStorage` | Plain |
| **User Email** | `FlutterSecureStorage` | ✅ AES-256 encrypted |
| User Image | `FlutterSecureStorage` | Plain |
| Phone Number | `FlutterSecureStorage` | Plain |
| Notification prefs | `SharedPreferences` | None |

**Platform specifics:**
- Android: `encryptedSharedPreferences: true`
- iOS: `accessibility: KeychainAccessibility.first_unlock_this_device`
- Legacy migration: Values auto-migrated from plain SharedPreferences to secure storage

---

## 8. Firebase App Check (`lib/main.dart`)

| Platform | Provider |
|---|---|
| **Android (release)** | `AndroidPlayIntegrityProvider` |
| **Android (debug)** | `AndroidDebugProvider` |
| **Apple (iOS/macOS)** | `AppleAppAttestWithDeviceCheckFallbackProvider` |

- Initialized before app runs
- Debug builds force-fetch a token for verification
- Two of three Cloud Functions enforce App Check (`consumeAppCheckToken: true`)

---

## 9. Storage Security Rules (`storage.rules`)

| Path | Read | Write |
|---|---|---|
| `/host_applications/{userId}/` | Owner only | Owner only |
| `/profile_images/{userId}/` | Any authenticated | Owner only |
| `/receipts/{userId}/` | Owner only | Owner only |
| `/halls/{userId}/` | Public | Owner only |
| `/hall_images/{userId}/` | Public | Owner only |
| Default catch-all | ❌ Deny | ❌ Deny |

---

## 10. ML-Based Host Verification

### On-Device ML (`lib/services/host_ml_verification_service.dart`)

- **OCR:** Google ML Kit `TextRecognizer` — extracts text from ID card photo
- **Face Detection:** Google ML Kit `FaceDetector` — counts faces in selfie + ID photo
- **Matching:** Business name fuzzy match (70%+ token overlap), registration number exact match

### Cloud Verification (`lib/services/firebase_host_verification_service.dart`)

- All verification results are persisted via the `finalizeHostVerification` callable
- **No client fallback** — the Cloud Function is the only trusted path
- Response must explicitly contain `{ passed: true }` for verification to succeed
- `HostVerificationNotPassedException` thrown on any failure

---

## 11. Role-Based Access Control

### Privileged Operations

| Operation | Trusted Path | Blocking Rule |
|---|---|---|
| **Host promotion** | `promoteToHost` callable (Admin SDK) | Firestore rules block `role`, `isHost`, `hostStatus` writes by non-admin clients |
| **Host verification finalization** | `finalizeHostVerification` callable | Firestore rules restrict `automatedVerification` writes |
| **Admin actions** | Direct Firestore writes (admin role in rules) | `isAdmin()` check on `SystemLogs`, `HostApplications` writes |

### Role Switching

- `switchToHostRole()` and `switchToUserRole()` in [`role_service.dart`](lib/services/role_service.dart:207) update the `role` field
- Firestore rules allow updating `role` only for users who are already `isHost == true` and `hostStatus == 'approved'`

---

## 12. Atomic Booking Completion

The [`completeBooking()`](lib/services/booking_request_service.dart:319) method in `BookingRequestService` is the model implementation of atomicity:

```dart
await withExponentialBackoff(
  () => _firestore.runTransaction((transaction) async {
    // Read request + hall doc inside transaction
    // Check for date conflicts
    // Atomically: update status + add bookedDates + remove unavailableDates
  }),
  maxAttempts: 3,
  initialDelay: Duration(milliseconds: 500),
);
```

- Wrapped in `withExponentialBackoff` (3 retries) from [`retry_service.dart`](lib/services/retry_service.dart:20)
- Only retries on transient Firestore errors: `aborted`, `unavailable`, `deadline-exceeded`
- Non-retryable errors rethrown immediately

---

## 13. PII Masking in Logs

System logs in [`booking_request_service.dart`](lib/services/booking_request_service.dart:464) use recursive PII masking:

```dart
Map<String, dynamic> _maskMapPii(Map<String, dynamic> map) {
  // Recursively masks fields with 'email' or 'phone' in key name
}
```

This ensures audit logs never contain raw personal data.

---

## 14. Obfuscation (`docs/OBFUSCATION.md`)

- Build flag: `--obfuscate --split-debug-info=debug-info/`
- `debug-info/` added to `.gitignore`
- CI pipeline generated with GitHub Actions workflow
- Manual verification step after obfuscated build
- Symbol files must NOT be committed to version control

---

## 15. Configuration Security

| Artifact | Security Practice |
|---|---|
| `.env.example` | Template only — real `.env` is gitignored |
| `firebase.json` | Contains app IDs only, no secrets |
| `google-services.json` | Android-specific, kept in repo (public app ID only) |
| `GoogleService-Info.plist` | iOS-specific |

---

## 16. Known Vulnerabilities & Gaps

| # | Severity | Issue | Location | Status |
|---|---|---|---|---|
| 1 | **🔴 Critical** | TOCTOU race condition — booking request creation is not atomic | [`createRequest()`](lib/services/booking_request_service.dart:45) + [`isDateSlotAvailable()`](firestore.rules:40) | Confirmed — all 20 concurrent requests succeed |
| 2 | **🟡 Medium** | App Check disabled on `claimBookingSlot` Cloud Function | [`functions/index.js:324`](functions/index.js:324) | Shows `{enforceAppCheck: false}` — revert did not properly apply |
| 3 | **🔴 Critical** | `claimBookingSlot` atomic function exists but is unused by both Flutter app and test script | [`functions/index.js:323`](functions/index.js:323) | Only direct Firestore writes are used |
| 4 | **🟡 Medium** | Phone number stored in secure storage without encryption | [`shared_pref.dart:154`](lib/services/shared_pref.dart:154) | `savePhoneNumber()` stores plaintext |
| 5 | **🟢 Low** | `print()` statements in production code | `verify_account.dart` | Uses `print()` instead of `debugPrint()` |
| 6 | **🟢 Low** | Fallback dummy values for user data | [`request_booking.dart:181-185`](lib/pages/request_booking.dart:181) | Falls back to `'0000000000'` and `'user@example.com'` |

---

## 17. Security Architecture Summary

```
┌─────────────────────────────────────────────────────────────┐
│                    Security Layers                           │
├─────────────────────────────────────────────────────────────┤
│ 1. Firebase App Check  ──── Device attestation              │
│ 2. Firebase Auth ────────── Email/Google/Phone verification  │
│ 3. Firestore Rules ──────── Collection-level access control  │
│ 4. Cloud Functions ──────── Trusted server-side logic        │
│ 5. AES-256 Encryption ───── Client-side field-level encryption│
│ 6. Input Validation ─────── XSS/NoSQL/SQL injection prevention│
│ 7. Root Detection ───────── Compromised device blocking      │
│ 8. Secure Storage ───────── Encrypted local data persistence │
│ 9. PII Masking ──────────── Recursive log sanitization       │
│10. Obfuscation ──────────── Release build protection         │
│11. Atomic Transactions ──── Firestore runTransaction (partial)│
│12. Exponential Backoff ──── Contention error resilience      │
└─────────────────────────────────────────────────────────────┘
```

**Key architectural issue:** The booking flow bypasses the atomic `claimBookingSlot` Cloud Function. The Flutter app and test script both write directly to Firestore, relying only on non-atomic security rules for availability checks. Fixing this requires routing booking creation through the Cloud Function.
