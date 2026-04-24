<div align="center">
  <h1>🏛️ Halla: Event Hall Booking System</h1>
  <p>A highly secure, fully automated Flutter application for booking event halls, featuring ML Kit verification and AES-256 encryption.</p>
  
  [![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](#)
  [![Firebase](https://img.shields.io/badge/firebase-%23039BE5.svg?style=for-the-badge&logo=firebase)](#)
  [![Dart](https://img.shields.io/badge/dart-%230175C2.svg?style=for-the-badge&logo=dart&logoColor=white)](#)
  [![Security](https://img.shields.io/badge/Security-OWASP_Top_10-red.svg?style=for-the-badge)](#)
</div>

<hr />

## 📖 Overview

Halla is a modern event hall booking platform built for my Final Year Project (FYP). It connects users looking for venues with approved hosts who manage hall inventory. The system completely removes manual administration overhead by implementing a fully automated, AI-driven backend for host verification and security governance.

## ✨ Key Features

### 👤 For Customers (Users)
* **Smart Search:** Browse available venues with real-time location and availability checks.
* **Secure Bookings:** Request bookings seamlessly. The system uses Atomic Transactions to lock dates and prevent double-booking.
* **Encrypted Communication:** Message hosts and share PII securely.

### 🏢 For Hosts
* **Hall Management:** Upload hall details, manage availability, and set specifications.
* **Booking Governance:** Review booking requests and manually verify uploaded payment receipts (Proof-of-Payment workflow).
* **Automated Onboarding:** Become a host in seconds without waiting for a human administrator.

### 🤖 System Automation (Backend)
* **No Manual Admin Portal:** The system relies completely on Firebase Cloud Functions to automate governance.
* **ML Kit Verification:** Host applications (National ID & Selfie) are automatically processed using Google ML Kit's Facial and Text Recognition. If the confidence score meets the threshold, the user is instantly promoted.
* **Automated Audit Logs:** Every critical decision (host promotion, rejection, role suspension) is permanently written to the `SystemLogs` database.

## 🛡️ Enterprise-Grade Security Architecture

This application was built with **OWASP Mobile Top 10** standards in mind to ensure maximum data privacy and integrity.

| Feature | Mitigation For | How it Works |
| :--- | :--- | :--- |
| **Hardware-Backed AES-256** | Data Theft (M9) | Personally Identifiable Information (PII) like emails and phones are encrypted using AES-256 before hitting the database. The decryption key is securely locked in the device's native Keystore/Keychain. |
| **Firebase RBAC & Custom Tokens** | Session Hijacking (M3) | Strict Firestore rules check Custom Auth Tokens instantly. A user cannot write to host collections unless their token cryptographically proves they are an approved host. |
| **Root/Jailbreak Detection** | Reverse Engineering (M7) | The app actively scans the device file system for root binaries (Magisk, Cydia). If compromised, the app halts execution to protect memory from tools like Frida. |
| **Atomic Transactions & Smart Waiting** | Race Conditions (M4) | Concurrent booking requests utilize Firestore `runTransaction` wrapped in an Exponential Backoff retry mechanism to prevent double-booking under heavy load. |

## 🛠️ Technology Stack

* **Frontend:** Flutter & Dart
* **Backend:** Firebase (Cloud Firestore, Storage, Authentication)
* **Automation:** Node.js (Firebase Cloud Functions v2)
* **AI/ML:** Google ML Kit (Face Detection, Text Recognition)
* **Maps:** Google Geolocation API

## 🚀 Getting Started

*Note: Since this app uses Firebase, you must provide your own `google-services.json` and `.env` files to run it.*

### Prerequisites
- Flutter SDK (latest stable)
- Node.js (for deploying Cloud Functions)
- A Firebase Project with Firestore, Auth, and Storage enabled.

### Installation

1. Clone the repository:
   ```bash
   git clone https://github.com/yourusername/Event-Hall-Booking-App.git
   cd Event-Hall-Booking-App
   ```
2. Copy the environment variables:
   ```bash
   cp .env.example .env
   ```
   *(Fill in your Google Maps API Keys inside `.env`)*
3. Add your Firebase credentials:
   - Place your `google-services.json` in `android/app/`
   - Place your `GoogleService-Info.plist` in `ios/Runner/`
4. Install dependencies:
   ```bash
   flutter pub get
   ```
5. Run the application:
   ```bash
   flutter run
   ```

## 📜 Academic Integrity
This repository is submitted as part of a Final Year Project at UNIKL MIIT. 
