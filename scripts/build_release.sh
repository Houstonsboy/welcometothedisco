#!/usr/bin/env bash
# Builds a store release with Dart obfuscation and keeps the symbol files.
#
#   scripts/build_release.sh android   # → build/app/outputs/bundle/release/app-release.aab
#   scripts/build_release.sh ios       # → build/ios/ipa/ (run on a Mac)
#
# --obfuscate renames Dart symbols so the shipped binary is much harder to
# reverse-engineer; --split-debug-info writes the symbol files needed to read
# its stack traces (`flutter symbolize`, crash reporting). They're saved per
# version in release-symbols/ (outside build/, which `flutter clean` wipes).
# Archive that folder for every release you ship: without it, crash stack
# traces from that build can't be decoded.
set -euo pipefail
cd "$(dirname "$0")/.."

target="${1:-}"
version="$(sed -n 's/^version: *//p' pubspec.yaml)"
symbols="release-symbols/$version/$target"
# Flutter warns that the compiled library "contains unobfuscated DWARF debugging
# information". Packaging strips it: the libapp.so shipped in the .aab has no
# debug sections (AGP strips native libs; Play keeps the symbols in
# BUNDLE-METADATA, which never reaches devices), and Xcode strips iOS archives.
# Don't add --extra-gen-snapshot-options=--strip: Flutter's post-build check
# then fails with "failed to strip debug symbols from native libraries".
flags=(--release --obfuscate --split-debug-info="$symbols")

# Firebase app IDs (lib/firebase_options.dart), for uploading symbols to Crashlytics.
case "$target" in
  android) app_id="1:941925661587:android:85e9b8ad71a56c357ac666" ;;
  ios) app_id="1:941925661587:ios:f16152763c571a7a7ac666" ;;
esac

case "$target" in
  android)
    # Without the upload keystore Gradle silently signs with the debug key,
    # and Play Console rejects the bundle.
    if [[ ! -f android/key.properties ]]; then
      echo "error: android/key.properties is missing (upload keystore). See android/app/build.gradle." >&2
      exit 1
    fi
    flutter build appbundle "${flags[@]}"
    ;;
  ios)
    flutter build ipa "${flags[@]}"
    ;;
  *)
    echo "usage: scripts/build_release.sh android|ios" >&2
    exit 1
    ;;
esac

# Crashlytics needs this build's Dart symbols to decode its (obfuscated) stack traces.
upload=(firebase crashlytics:symbols:upload --app="$app_id" "$symbols")
if command -v firebase >/dev/null; then
  "${upload[@]}"
else
  echo "Firebase CLI not found; upload the Dart symbols to Crashlytics with:" >&2
  echo "  ${upload[*]}" >&2
fi

echo
echo "Built $target $version. Symbols: $symbols. Keep them for this release."
