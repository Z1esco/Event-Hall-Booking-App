#!/usr/bin/env bash
set -euo pipefail

# Build script for local obfuscated release (Linux/macOS/WSL)
# Usage: ./scripts/build_release.sh [android|aab]

OUTDIR="build/symbols/android"
mkdir -p "$OUTDIR"

TARGET=${1:-android}
if [ "$TARGET" = "android" ]; then
  echo "Building obfuscated APK..."
  flutter pub get
  flutter build apk --release --obfuscate --split-debug-info=$OUTDIR
  echo "APK produced: build/app/outputs/flutter-apk/app-release.apk"
elif [ "$TARGET" = "aab" ]; then
  echo "Building obfuscated AAB..."
  flutter pub get
  flutter build appbundle --release --obfuscate --split-debug-info=$OUTDIR
  echo "AAB produced: build/app/outputs/bundle/release/app-release.aab"
else
  echo "Unknown target: $TARGET"
  exit 2
fi

echo "Split debug info saved to: $OUTDIR"
