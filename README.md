<div align="center">

# 🏛️ Halla: Secure Event Hall Booking System
### Final Year Project Technical & Security Architecture Report

![Flutter](https://img.shields.io/badge/Framework-Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Language-Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Firebase](https://img.shields.io/badge/Backend-Firebase-FFCA28?style=for-the-badge&logo=firebase&logoColor=black)
![Security](https://img.shields.io/badge/Security-AES--256-4CAF50?style=for-the-badge&logo=letsencrypt&logoColor=white)

*A comprehensive breakdown of the languages, integrations, packages, and security mitigations designed to solve critical problem statements in peer-to-peer booking platforms.*

</div>

---

## 💻 1. Core Languages & Technology Stack

The application utilizes a modern, cross-platform, serverless architecture to ensure high performance and robust security.

| Technology Layer | Primary Languages & Platforms | Purpose |
| :--- | :--- | :--- |
| **Frontend UI/UX** | ![Dart](https://img.shields.io/badge/Dart-%230175C2.svg?style=flat-square&logo=dart&logoColor=white) | Used exclusively for building the reactive Flutter UI, client-side encryption, and business logic. |
| **Native Compilation** | ![Kotlin](https://img.shields.io/badge/kotlin-%237F52FF.svg?style=flat-square&logo=kotlin&logoColor=white) ![Swift](https://img.shields.io/badge/swift-F54A2A?style=flat-square&logo=swift&logoColor=white) | Flutter compiles the Dart code Down-to-Machine-Code (AOT) using Kotlin (Android) and Swift (iOS), making the app highly resistant to reverse-engineering. |
| **Backend / DB** | ![Firebase](https://img.shields.io/badge/firebase-%23039BE5.svg?style=flat-square&logo=firebase) | **Cloud Firestore** (NoSQL) serves as the primary database, utilizing strictly typed Firebase Security Rules. |
| **Serverless Logic** | ![NodeJS](https://img.shields.io/badge/node.js-6DA55F?style=flat-square&logo=node.js&logoColor=white) ![TypeScript](https://img.shields.io/badge/typescript-%23007ACC.svg?style=flat-square&logo=typescript&logoColor=white) | Firebase Cloud Functions execute secure, admin-level logic (like Host Promotion) entirely server-side, preventing client manipulation. |

---

## 🔌 2. System Integrations & External Packages

To fulfill the complex requirements of the Architecture Diagrams and Problem Statement, the system integrates several advanced external packages.

### 🔐 Security & Cryptography
*   `encrypt (^5.0.3)`: The core **AES-256 CBC** encryption engine. Secures sensitive payloads locally before transit.
*   `flutter_secure_storage (^9.0.0)`: Interfaces directly with the OS's native **Android Keystore** and **Apple Keychain** to lock cryptographic keys away from app memory.
*   `crypto (^3.0.3)`: Provides **SHA-256** hashing for one-way data masking.
*   `firebase_app_check`: Integrates **Google Play Integrity API** and **Apple DeviceCheck** to block requests from emulators, bots, or tampered APKs.

### 🧠 Machine Learning & Automated Governance
These integrations power the automated "Verification Gateway" to ensure Hosts are legitimate entities.
*   `google_mlkit_face_detection (^0.13.1)`: Scans identity documents and live selfies to match facial geometry, preventing identity fraud.
*   `google_mlkit_text_recognition (^0.15.0)`: Performs local OCR (Optical Character Recognition) to extract and verify text from National IDs.

### ☁️ Backend & Database Ecosystem
*   `firebase_core` & `cloud_firestore`: The foundational NoSQL database for syncing Users, Inventory, and Bookings in real-time.
*   `firebase_storage`: Secure bucket storage for payment receipts and high-res hall imagery.
*   `cloud_functions`: Triggers automated server-side code without exposing admin privileges to the mobile client.

### 📍 Geolocation & Interactive Mapping
*   `geolocator` & `geocoding`: Interfaces with native GPS hardware to fetch physical coordinates and reverse-geocode physical addresses.
*   `flutter_map (^7.0.2)` & `latlong2`: Provides a robust, open-source mapping interface to display hall locations natively.

### 📱 User Identity & Interfaces
*   `firebase_auth` & `google_sign_in`: Manages user sessions, OAuth 2.0 Google logins, and SMS-based Multi-Factor Authentication (MFA).
*   `table_calendar (^3.0.9)`: Manages complex booking dates, seamlessly tying into Firestore Atomic Transactions.
*   `image_picker` & `file_picker`: Securely interfaces with the device camera and gallery for document uploads.
*   **Custom Skeleton UI Engine**: A zero-dependency, highly performant `AnimationController` based shimmer effect used across the app to improve perceived loading speeds without bloating the application bundle size.

---

## 🛡️ 3. FYP Security Architecture Mapping

The following table synthesizes the **Misuse Case Diagram** and proves exactly how the chosen technology stack mitigates the identified **OWASP Mobile Top 10** problem statements.

| 🔴 FYP Problem Statement (Identified Threat) | 🔵 Architectural Mitigation Strategy | 🛠️ Packages & Technologies Used | 🟢 Protection Status |
| :--- | :--- | :--- | :--- |
| **OWASP M9: Insecure Data Storage / Data Theft**<br><sub>*Threat:* Unauthorized extraction of sensitive PII from databases or local device storage.</sub> | **Client-Side Encryption Engine & OS Keystore** | `encrypt`<br>`flutter_secure_storage` | **✅ Fully Protected**<br>Data is encrypted locally using **AES-256** before transit. Keys are locked in the hardware Keystore/Keychain, making data unreadable even if Firestore is breached. |
| **OWASP M7: Reverse Engineering / Tampering**<br><sub>*Threat:* Attackers decompiling the app or using rooted devices to bypass security logic.</sub> | **AOT Compilation, App Check & Root Detection** | `firebase_app_check`<br>*Custom Root Service* | **✅ Fully Protected**<br>**Play Integrity API** drops requests from tampered apps. The custom `root_detection_service.dart` strictly kills the app (`exit(0)`) if `su` binaries or jailbreaks are detected. |
| **OWASP M3: Broken Access Control / Hijacking**<br><sub>*Threat:* Users exploiting the client code to manually elevate their role to 'Host'.</sub> | **Server-Side RBAC & Automated Governance** | `cloud_functions`<br>`google_mlkit_*` | **✅ Fully Protected**<br>The client app *cannot* change user roles. **ML Kit** verifies ID documents locally, and a secure server-side **Cloud Function** executes the actual role promotion. |
| **OWASP M4: Double-Booking Fraud / Race Conditions**<br><sub>*Threat:* Multiple users attempting to book the exact same hall simultaneously.</sub> | **Atomic Database Transactions & Smart Logic** | `cloud_firestore`<br>`table_calendar` | **✅ Fully Protected**<br>Approvals trigger **Firestore Atomic Transactions**. If two users write to the same date block at the exact same millisecond, the transaction aborts automatically. |
| **OWASP M8: Code Injection / XSS**<br><sub>*Threat:* Malicious actors injecting scripts into booking notes or hall descriptions.</sub> | **Strict Input Validation Middleware** | *Custom Dart Logic*<br>(`input_validation_service.dart`) | **✅ Fully Protected**<br>A middleware gateway sanitizes all inputs via strict Regex. It strips HTML tags (stopping XSS) and removes NoSQL operators (e.g., `$gt`, `$where`) to stop injection attacks. |

<br>

> **💡 Final Year Project Note:** *By isolating privileges using Cloud Functions, implementing AES-256 encryption at rest, and utilizing ML Kit for automated governance, this application moves beyond a standard CRUD app and establishes an enterprise-grade, zero-trust security posture.*
