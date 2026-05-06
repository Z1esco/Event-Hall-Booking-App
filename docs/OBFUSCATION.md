# Obfuscation & split-debug-info — Guide

This document explains how to produce obfuscated Flutter release builds and safely store `split-debug-info` (symbol files) required to de-obfuscate stack traces.

Why: Obfuscating Dart code makes reverse engineering harder. `--split-debug-info` generates symbol maps that you must keep secure (private) to deobfuscate crash traces.

Local build (Linux/macOS/WSL):

```bash
./scripts/build_release.sh android    # APK
./scripts/build_release.sh aab        # Android App Bundle
```

Windows (PowerShell):

```powershell
# Example using Flutter on Windows
flutter pub get
flutter build apk --release --obfuscate --split-debug-info=build\\symbols\\android
```

CI (GitHub Actions):

- The workflow `.github/workflows/obfuscate-build.yml` builds an obfuscated APK/AAB and uploads:
  - `android-release-apk` (APK)
  - `android-release-aab` (AAB)
  - `split-debug-info-android` (symbol files — keep this private)

Storage recommendations:
- Do NOT commit `build/symbols` or symbol files to git. They are sensitive.
- Use secure artifact storage (GitHub Actions artifacts, private cloud storage, or an internal artifacts repo). The included CI uploads artifacts to GitHub Actions for private access.

De-obfuscation:
- Use the symbol files from the matching build to deobfuscate stack traces (Flutter tooling / third-party crash reporters).

Security notes:
- Rotate obfuscation/symbol secrets by rebuilding periodically if you fear leak.
- Protect access to CI artifacts and limit retention.
