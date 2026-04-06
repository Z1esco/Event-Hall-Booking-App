# Halla

[![Flutter](https://img.shields.io/badge/Flutter-3.41.6-blue.svg)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.0.2-blue.svg)](https://dart.dev)
[![Firebase](https://img.shields.io/badge/Firebase-Integrated-orange.svg)](https://firebase.google.com/)
[![License](https://img.shields.io/badge/License-Private-lightgrey.svg)](#)

Halla is a cross-platform event hall booking platform built with Flutter and Firebase. It supports customers, hosts, and administrators in a single codebase with secure authentication, booking workflows, messaging, host verification, and release-ready mobile builds.

## Highlights

- Cross-platform Flutter client for Android, iOS, Web, Windows, macOS, and Linux
- Firebase-backed authentication, Firestore data storage, and Cloud Functions
- Host onboarding and verification workflow with document upload and approval flow
- Booking request lifecycle with approvals, rejections, and status tracking
- Secure local storage and encryption for sensitive profile data
- Root and jailbreak detection for stronger device integrity checks
- Responsive UI for hall discovery, profile management, and in-app messaging

## Why Halla

Halla is designed to keep the full hall booking flow in one place: discover venues, submit booking requests, verify hosts, manage approvals, and communicate in-app without bouncing between tools.

## Key Capabilities

- Hall discovery and booking requests
- Host onboarding, verification, and approval
- Customer, host, and admin role-based navigation
- Secure local storage and encrypted sensitive data
- Firebase-backed realtime sync and cloud logic

## Preview

Add screenshots here to give the repository a stronger first impression.

```text
[Screenshot 1]
[Screenshot 2]
[Screenshot 3]
```

## Screens and Roles

- Customer: browse halls, submit booking requests, manage profile, and chat
- Host: create halls, review booking requests, manage inbox, and track listings
- Admin: review host applications, manage halls, and oversee platform activity

## Tech Stack

- Flutter
- Dart
- Firebase Authentication
- Cloud Firestore
- Firebase Storage
- Cloud Functions
- Firebase App Check
- Flutter Secure Storage
- ML Kit text and face detection
- Geolocator and geocoding

## Repository Layout

```text
eventbookingapp/
├── lib/
│   ├── admin/          # Admin screens and review tools
│   ├── host/           # Host dashboard, inbox, and hall management
│   ├── pages/          # Customer screens and shared flows
│   ├── models/         # App data models
│   ├── services/       # Firebase, encryption, validation, and role logic
│   ├── theme/          # Theme and styling helpers
│   ├── font/           # Custom fonts
│   └── icon/           # App icon assets
├── android/            # Android project files and signing config
├── ios/                # iOS project files
├── web/                # Web entry and assets
├── windows/            # Windows desktop runner
├── macos/              # macOS desktop runner
├── linux/              # Linux desktop runner
├── functions/          # Firebase Cloud Functions
├── firestore.rules     # Firestore security rules
├── storage.rules       # Storage security rules
└── pubspec.yaml        # Flutter dependencies and assets
```

## Getting Started

### Prerequisites

- Flutter 3.41.6 or later
- Dart 3.0.2 or later
- Firebase project access
- Android Studio for Android builds
- Xcode for iOS builds

### Setup

1. Install dependencies.

```bash
flutter pub get
```

2. Verify Firebase configuration.

- [lib/firebase_options.dart](lib/firebase_options.dart) contains generated Firebase options
- [android/app/google-services.json](android/app/google-services.json) is already configured

3. If you need a fresh Firebase config, run:

```bash
flutterfire configure
```

4. Install iOS pods when building on macOS:

```bash
cd ios
pod install
cd ..
```

## Run

```bash
flutter devices
flutter run
flutter run -d <device-id>
```

## Quality Checks

```bash
flutter analyze
flutter test
```

Expected result: no analyzer issues and tests passing.

## Production Builds

```bash
flutter build apk --release
flutter build appbundle --release
flutter build ios --release
flutter build web --release
```

## Security Notes

- Release builds require a local Android signing configuration in [android/key.properties](android/key.properties)
- Sensitive values should never be committed to source control
- App Check, encryption, and root detection are enabled to improve client safety

## Contributing

1. Create a feature branch.
2. Make focused changes.
3. Run `flutter analyze` and `flutter test`.
4. Open a pull request with a short description of the change.

## Support

If you are onboarding to the project, start with:

- [lib/main.dart](lib/main.dart)
- [lib/pages/role_based_entry.dart](lib/pages/role_based_entry.dart)
- [lib/services/auth.dart](lib/services/auth.dart)
- [functions/index.js](functions/index.js)
