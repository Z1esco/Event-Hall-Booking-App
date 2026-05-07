# Semgrep Finding: AI Detection Logic — Insecure Trust Boundary

## Severity: **High**
**Rule:** `ai.detection.logic`

## Vulnerability Description

The Cloud Function [`finalizeHostVerification`](functions/index.js:140) accepts AI/ML verification results (`ocrBusinessNameMatched`, `selfieFaceCount`, etc.) **directly from the client** and stamps them as verified by `"cloud_function"`. Since all ML processing runs client-side (Google ML Kit on device), a malicious client can:

1. Call the function with fabricated data (e.g., `ocrBusinessNameMatched: true`)
2. Get `automatedVerification: {status: "passed", source: "cloud_function"}` written to their user doc
3. Then call [`promoteToHost`](functions/index.js:202) which checks `source === "cloud_function"` — passing trivially
4. Become a verified host without any valid ID verification

---

## Fix: Server-Side ML Verification via Google Cloud Vision API

### Architecture Change

```mermaid
sequenceDiagram
    participant Client
    participant Storage as Cloud Storage
    participant CF as finalizeHostVerification
    participant Vision as Cloud Vision API
    participant Firestore

    Client->>Client: On-device ML Kit (for UX feedback)
    Client->>Storage: Upload raw ID card + selfie images
    Storage-->>Client: Return download URLs
    Client->>CF: Send image URLs + business name
    Note over CF: Server-side verification begins
    CF->>Vision: OCR on ID card image
    Vision-->>CF: Extracted text
    CF->>CF: Match business name in OCR text
    CF->>Vision: Face detection on ID card
    Vision-->>CF: Face count
    CF->>Vision: Face detection on selfie
    Vision-->>CF: Face count
    CF->>CF: Compute passed/failed
    CF->>Firestore: Write {status, source: "cloud_function", visionResults}
    Note over Client,Firestore: Client cannot fake Vision API results
```

### Changes Required

---

### 1. [`functions/package.json`](functions/package.json) — Add dependency

```json
"dependencies": {
    "firebase-admin": "^13.7.0",
    "firebase-functions": "^7.2.3",
    "@google-cloud/vision": "^4.0.0"
}
```

### 2. [`functions/index.js`](functions/index.js) — Rewrite `finalizeHostVerification`

**Current behavior (broken):**
- Receives client-computed ML results as parameters
- Does basic type validation only
- Stamps `source: "cloud_function"` on client-provided data

**New behavior (secure):**
- Receives **image download URLs** (from Cloud Storage) + business name
- Downloads images from Storage (trusted path, same userId)
- Calls Cloud Vision API for:
  - **`document_text_detection`** on ID card → extracts OCR text → matches business name
  - **Face detection** on ID card photo → counts faces
  - **Face detection** on selfie → counts faces
- Writes the server-verified results to Firestore

**New function signature:**

```javascript
// Client sends:
{
  idCardImageUrl: string,  // download URL from Firebase Storage
  selfieImageUrl: string,  // download URL from Firebase Storage
  businessName: string,
  businessRegistration: string | null
}
```

**Key implementation details:**

```javascript
const vision = require('@google-cloud/vision');
const client = new vision.ImageAnnotatorClient();

exports.finalizeHostVerification = onCall(
    {enforceAppCheck: true, consumeAppCheckToken: true},
    async (request) => {
        // 1. Auth gate
        if (!request.auth) throw new HttpsError("unauthenticated", "Sign in required.");
        const uid = request.auth.uid;
        
        // 2. Extract image URLs from request
        const data = request.data || {};
        const {idCardImageUrl, selfieImageUrl, businessName, businessRegistration} = data;
        
        // 3. Validate URLs belong to this user (path contains uid)
        if (!idCardImageUrl?.includes(`/host_applications/${uid}/`)) {
            throw new HttpsError("permission-denied", "ID image URL mismatch.");
        }
        if (!selfieImageUrl?.includes(`/host_applications/${uid}/`)) {
            throw new HttpsError("permission-denied", "Selfie URL mismatch.");
        }
        
        // 4. Download images from Cloud Storage (server-to-server, bypasses rules)
        const bucket = admin.storage().bucket();
        // Extract object paths from signed URLs
        const idCardPath = extractPathFromUrl(idCardImageUrl);
        const selfiePath = extractPathFromUrl(selfieImageUrl);
        
        const [idBuffer] = await bucket.file(idCardPath).download();
        const [selfieBuffer] = await bucket.file(selfiePath).download();
        
        // 5. Run Cloud Vision OCR on ID card
        const [textResult] = await client.documentTextDetection(idBuffer);
        const ocrText = textResult.fullTextAnnotation?.text || '';
        
        // 6. Run Cloud Vision face detection on ID card
        const [idFaces] = await client.faceDetection(idBuffer);
        const idFaceCount = idFaces.faceAnnotations?.length || 0;
        
        // 7. Run Cloud Vision face detection on selfie
        const [selfieFaces] = await client.faceDetection(selfieBuffer);
        const selfieFaceCount = selfieFaces.faceAnnotations?.length || 0;
        
        // 8. Server-side matching logic
        const ocrBusinessNameMatched = ocrText.toLowerCase().includes(businessName.toLowerCase());
        const ocrRegistrationMatched = !businessRegistration || 
            ocrText.toLowerCase().includes(businessRegistration.toLowerCase());
        const requireRegistrationMatch = !!businessRegistration;
        const regOk = !requireRegistrationMatch || ocrRegistrationMatched;
        const passed = ocrBusinessNameMatched && regOk && selfieFaceCount >= 1 && idFaceCount >= 1;
        
        // 9. Write server-verified result
        const automatedVerification = {
            status: passed ? "passed" : "failed",
            selfieFaceCount,
            idFaceCount,
            ocrBusinessNameMatched,
            ocrRegistrationMatched,
            requireRegistrationMatch,
            source: "cloud_function",
            checkedAt: admin.firestore.FieldValue.serverTimestamp(),
            visionOcrPreview: ocrText.substring(0, 200), // for audit
        };
        
        await admin.firestore().collection("users").doc(uid).set(
            {automatedVerification},
            {merge: true},
        );
        
        return {ok: true, passed};
    }
);
```

### 3. [`lib/services/firebase_host_verification_service.dart`](lib/services/firebase_host_verification_service.dart) — Update client

**Change the client to send image URLs instead of ML results:**

```dart
class FirebaseHostVerificationService {
  Future<void> finalizeVerification({
    required String idCardImageUrl,
    required String selfieImageUrl,
    required String businessName,
    String? businessRegistration,
  }) async {
    final payload = <String, dynamic>{
      'idCardImageUrl': idCardImageUrl,
      'selfieImageUrl': selfieImageUrl,
      'businessName': businessName,
      if (businessRegistration != null && businessRegistration.isNotEmpty)
        'businessRegistration': businessRegistration,
    };
    
    // ... callable call with same error handling ...
  }
}
```

### 4. [`lib/pages/apply_host.dart`](lib/pages/apply_host.dart) — Restructure submission flow

**Reorder the submission steps:**

1. Upload images to Cloud Storage FIRST (get download URLs)
2. Call `finalizeVerification` with **image URLs** (not ML results)
3. Keep on-device ML Kit for **early user feedback only** (show errors before upload)
4. Remove the old `finalizeVerification` call that sent ML numbers

```dart
// NEW ORDER in _submitApplication():

// 1. Upload images first (so URLs are ready for server verification)
final idPhotoUrl = await _uploadBytes(_idCardImages.first, 'identification_photo', '.jpg');
final selfieUrl = await _uploadBytes(_selfieImage!, 'selfie_verification', '.jpg');

// 2. Run on-device ML for early feedback (non-blocking advice only)
if (hasIdImages) {
  final ml = await HostMlVerificationService.verify(...);
  if (!ml.passed) {
    // Show warning but DON'T block — server will verify
    showWarningSnackbar(ml.failureReasons.first);
    // Still allow proceeding — server is the authority
  }
}

// 3. Call server-side verification with image URLs
await FirebaseHostVerificationService().finalizeVerification(
  idCardImageUrl: idPhotoUrl,
  selfieImageUrl: selfieUrl,
  businessName: _businessName.text.trim(),
  businessRegistration: _businessReg.text.trim(),
);
```

### 5. [`storage.rules`](storage.rules) — Ensure Storage rules allow the Cloud Function to read

The Cloud Function uses the Admin SDK which bypasses security rules, so no Firestore/Storage rule changes are needed. However, verify the client upload rules are correct.

---

## Implementation Order

| # | Step | File(s) | Description |
|---|------|---------|-------------|
| 1 | Add `@google-cloud/vision` dependency | [`functions/package.json`](functions/package.json) | Add to dependencies |
| 2 | Install & deploy updated functions | `functions/` | `npm install && firebase deploy --only functions` |
| 3 | Rewrite `finalizeHostVerification` | [`functions/index.js`](functions/index.js) | Server-side Vision API logic |
| 4 | Update `FirebaseHostVerificationService` | [`lib/services/firebase_host_verification_service.dart`](lib/services/firebase_host_verification_service.dart) | Send URLs instead of ML results |
| 5 | Restructure `apply_host.dart` submission | [`lib/pages/apply_host.dart`](lib/pages/apply_host.dart) | Upload before verify, keep on-device ML for UX only |

## Enable Cloud Vision API

After deploying, the Cloud Vision API must be enabled in the Google Cloud Console:

```bash
gcloud services enable vision.googleapis.com
```

This is a one-time setup. Pricing: Cloud Vision API costs ~$1.50 per 1000 OCR calls (free tier: 1000/month).

---

## Verification

After implementation:
1. User uploads ID + selfie → stored in Cloud Storage
2. Cloud Function downloads images via Admin SDK
3. Cloud Vision OCR extracts text from ID card
4. Server matches business name against OCR text
5. Face detection confirms ≥1 face in both images
6. Result written to Firestore with `source: "cloud_function"` (now genuinely server-verified)
7. A tampered client sending `ocrBusinessNameMatched: true` would be rejected because the server computes its own results from the actual images
