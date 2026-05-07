# CI/CD Secrets Injection Plan

## Problem

After removing sensitive files from git tracking in Phase 1.4 (via `.gitignore`), the CI/CD workflows fail because:

1. **`lib/firebase_options.dart`** — Imported by `lib/main.dart:17` (`import 'firebase_options.dart'`). The Dart compiler (`kernel_snapshot`) cannot find it → `Target kernel_snapshot_program failed: Exception`
2. **`android/app/google-services.json`** — Required by the Android Gradle plugin at build time. The existing workflow has a fallback to the committed file path that no longer exists.
3. **`ios/Runner/GoogleService-Info.plist`** — Required for iOS/macOS builds.

## Solution: CI Secrets Injection (Approach A)

Generate all three files from GitHub Secrets at build time using base64 encoding.

---

## Files to Modify

### 1. `.github/workflows/build.yml` — Build & Distribute APK

**Current state:** Has partial `google-services.json` handling but:
- Falls back to committed file path (`android/app/src/main/google-services.json`) that no longer exists in CI
- Does NOT handle `lib/firebase_options.dart`
- Does NOT handle `ios/Runner/GoogleService-Info.plist`

**Changes required:**

#### a. Add step: Generate `lib/firebase_options.dart` (insert before "Install Dependencies")

```yaml
      - name: Generate lib/firebase_options.dart
        env:
          FIREBASE_OPTIONS_DART: ${{ secrets.FIREBASE_OPTIONS_DART }}
        run: |
          if [ -z "$FIREBASE_OPTIONS_DART" ]; then
            echo "ERROR: FIREBASE_OPTIONS_DART secret is not set"
            exit 1
          fi
          mkdir -p lib
          printf '%s' "$FIREBASE_OPTIONS_DART" | base64 -d > lib/firebase_options.dart
          echo "Generated lib/firebase_options.dart ($(wc -c < lib/firebase_options.dart) bytes)"
```

#### b. Fix "Create google-services.json" step — Remove committed file fallback

```yaml
      - name: Create google-services.json
        env:
          GOOGLE_SERVICES_JSON: ${{ secrets.GOOGLE_SERVICES_JSON }}
        run: |
          if [ -z "$GOOGLE_SERVICES_JSON" ]; then
            echo "ERROR: GOOGLE_SERVICES_JSON secret is not set"
            exit 1
          fi
          mkdir -p android/app/src/main
          mkdir -p android/app/src/release
          printf '%s' "$GOOGLE_SERVICES_JSON" > android/app/google-services.json
          cp android/app/google-services.json android/app/src/google-services.json
          cp android/app/google-services.json android/app/src/main/google-services.json
          cp android/app/google-services.json android/app/src/release/google-services.json
          echo "google-services.json written to all required paths"
          python3 -c "import json; json.load(open('android/app/google-services.json','r',encoding='utf-8')); print('google-services.json validation passed')"
```

#### c. Add step: Generate `ios/Runner/GoogleService-Info.plist` (for iOS builds, insert after google-services.json step)

```yaml
      - name: Generate GoogleService-Info.plist
        env:
          GOOGLE_SERVICE_INFO_PLIST: ${{ secrets.GOOGLE_SERVICE_INFO_PLIST }}
        run: |
          if [ -n "$GOOGLE_SERVICE_INFO_PLIST" ]; then
            mkdir -p ios/Runner
            printf '%s' "$GOOGLE_SERVICE_INFO_PLIST" | base64 -d > ios/Runner/GoogleService-Info.plist
            echo "Generated ios/Runner/GoogleService-Info.plist ($(wc -c < ios/Runner/GoogleService-Info.plist) bytes)"
          else
            echo "WARNING: GOOGLE_SERVICE_INFO_PLIST secret not set — iOS builds will fail"
          fi
```

---

### 2. `.github/workflows/obfuscate-build.yml` — Obfuscate & Build Release (Android)

**Current state:** Has NO secret handling whatsoever. Simply checks out and builds.

**Changes required — Add all three generation steps before "Install dependencies":**

```yaml
      - name: Generate lib/firebase_options.dart
        env:
          FIREBASE_OPTIONS_DART: ${{ secrets.FIREBASE_OPTIONS_DART }}
        run: |
          if [ -z "$FIREBASE_OPTIONS_DART" ]; then
            echo "ERROR: FIREBASE_OPTIONS_DART secret is not set"
            exit 1
          fi
          mkdir -p lib
          printf '%s' "$FIREBASE_OPTIONS_DART" | base64 -d > lib/firebase_options.dart
          echo "Generated lib/firebase_options.dart ($(wc -c < lib/firebase_options.dart) bytes)"

      - name: Create google-services.json
        env:
          GOOGLE_SERVICES_JSON: ${{ secrets.GOOGLE_SERVICES_JSON }}
        run: |
          if [ -z "$GOOGLE_SERVICES_JSON" ]; then
            echo "ERROR: GOOGLE_SERVICES_JSON secret is not set"
            exit 1
          fi
          mkdir -p android/app/src/main
          mkdir -p android/app/src/release
          printf '%s' "$GOOGLE_SERVICES_JSON" > android/app/google-services.json
          cp android/app/google-services.json android/app/src/google-services.json
          cp android/app/google-services.json android/app/src/main/google-services.json
          cp android/app/google-services.json android/app/src/release/google-services.json
          echo "google-services.json written to all required paths"

      - name: Generate GoogleService-Info.plist (if needed)
        env:
          GOOGLE_SERVICE_INFO_PLIST: ${{ secrets.GOOGLE_SERVICE_INFO_PLIST }}
        run: |
          if [ -n "$GOOGLE_SERVICE_INFO_PLIST" ]; then
            mkdir -p ios/Runner
            printf '%s' "$GOOGLE_SERVICE_INFO_PLIST" | base64 -d > ios/Runner/GoogleService-Info.plist
            echo "Generated ios/Runner/GoogleService-Info.plist ($(wc -c < ios/Runner/GoogleService-Info.plist) bytes)"
          else
            echo "Skipping iOS plist (not required for Android build)"
          fi
```

---

## User Action Required: Add GitHub Secrets

Before the modified workflows can run, add these 3 secrets to the GitHub repository:

### Secret 1: `FIREBASE_OPTIONS_DART`

1. On your local machine, run in PowerShell (as admin):

```powershell
# Navigate to the project root (where lib/firebase_options.dart lives)
cd C:\Users\ahilm\flutter\HallBooker\eventbookingapp

# Base64-encode the file and copy to clipboard
$content = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes("lib\firebase_options.dart"))
Set-Clipboard $content
Write-Host "Copied base64 content to clipboard ($($content.Length) chars)"
```

2. Go to GitHub → Repository → Settings → Secrets and variables → Actions
3. Add new secret: Name = `FIREBASE_OPTIONS_DART`, Value = (paste from clipboard)

### Secret 2: `GOOGLE_SERVICE_INFO_PLIST`

1. In the same PowerShell session:

```powershell
$content = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes("ios\Runner\GoogleService-Info.plist"))
Set-Clipboard $content
Write-Host "Copied base64 content to clipboard ($($content.Length) chars)"
```

2. Add new GitHub Secret: Name = `GOOGLE_SERVICE_INFO_PLIST`, Value = (paste)

### Secret 3: `GOOGLE_SERVICES_JSON`

1. In the same PowerShell session:

```powershell
$content = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes("android\app\google-services.json"))
Set-Clipboard $content
Write-Host "Copied base64 content to clipboard ($($content.Length) chars)"
```

2. Add new GitHub Secret: Name = `GOOGLE_SERVICES_JSON`, Value = (paste)

> **Note:** If `GOOGLE_SERVICES_JSON` already exists as a raw JSON secret, you have 2 options:
> - Option A: Replace it with the base64-encoded version for consistency
> - Option B: Keep it as raw JSON (the workflow `printf '%s'` approach works with both, but base64 ensures no encoding/escaping issues)

---

## Workflow Execution Flow (Build & Distribute APK)

```mermaid
flowchart TD
    A[Checkout Repository] --> B[Setup Java]
    B --> C[Setup Flutter]
    C --> D[Generate firebase_options.dart\nfrom $FIREBASE_OPTIONS_DART]
    D --> E[Install Dependencies\nflutter pub get]
    E --> F[Validate google-services source]
    F --> G[Create google-services.json\nfrom $GOOGLE_SERVICES_JSON]
    G --> H[Generate GoogleService-Info.plist\nfrom $GOOGLE_SERVICE_INFO_PLIST]
    H --> I[Build APK\nflutter build apk --release]
    I --> J[Upload to Firebase\nApp Distribution]
```

---

## Verification Checklist

| # | Item | Who |
|---|------|-----|
| 1 | Add `FIREBASE_OPTIONS_DART` secret to GitHub | You |
| 2 | Add `GOOGLE_SERVICE_INFO_PLIST` secret to GitHub | You |
| 3 | Add/update `GOOGLE_SERVICES_JSON` secret to GitHub (base64) | You |
| 4 | Modify `.github/workflows/build.yml` | Code mode |
| 5 | Modify `.github/workflows/obfuscate-build.yml` | Code mode |
| 6 | Commit and push workflow changes | Code mode |
| 7 | Trigger a build (push to main or dispatch) | You |
| 8 | Verify build succeeds on GitHub Actions | You |
