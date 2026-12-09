#!/usr/bin/env bash
# BldTrack — TestFlight / App Store IPA (macOS + Xcode only).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "ERROR: iOS IPA sirf Mac par banta hai. Is script ko macOS par chalao."
  exit 1
fi

LIVE_API="${API_BASE_URL:-https://api.bldtrack.ai}"

# Version from pubspec (1.0.11+28) unless overridden
if [[ -z "${BUILD_NAME:-}" || -z "${BUILD_NUMBER:-}" ]]; then
  VER_LINE="$(grep -E '^version:' pubspec.yaml | head -1 | awk '{print $2}')"
  BUILD_NAME="${BUILD_NAME:-${VER_LINE%%+*}}"
  if [[ "$VER_LINE" == *+* ]]; then
    BUILD_NUMBER="${BUILD_NUMBER:-${VER_LINE#*+}}"
  else
    BUILD_NUMBER="${BUILD_NUMBER:-1}"
  fi
fi

echo "==> Live API: $LIVE_API"
echo "==> Version: ${BUILD_NAME}+${BUILD_NUMBER}"
echo "==> Bundle ID: ai.bldtrack.avidusProduct"
echo ""
echo "Pehli baar: open ios/Runner.xcworkspace → Signing & Capabilities → Apple Team"
echo ""

flutter pub get
( cd ios && pod install )

DEFINES=(--dart-define=API_BASE_URL="$LIVE_API")
if [[ -n "${FIREBASE_API_KEY:-}" ]]; then
  DEFINES+=(--dart-define=FIREBASE_API_KEY="$FIREBASE_API_KEY")
  DEFINES+=(--dart-define=FIREBASE_APP_ID="$FIREBASE_APP_ID")
  DEFINES+=(--dart-define=FIREBASE_MESSAGING_SENDER_ID="$FIREBASE_MESSAGING_SENDER_ID")
  DEFINES+=(--dart-define=FIREBASE_PROJECT_ID="$FIREBASE_PROJECT_ID")
  DEFINES+=(--dart-define=FIREBASE_IOS_BUNDLE_ID=ai.bldtrack.avidusProduct)
fi

flutter build ipa \
  --release \
  --build-name="$BUILD_NAME" \
  --build-number="$BUILD_NUMBER" \
  --export-options-plist=ios/ExportOptions.plist \
  "${DEFINES[@]}"

IPA_DIR="$ROOT/build/ios/ipa"
echo ""
echo "SUCCESS — IPA:"
ls -la "$IPA_DIR"/*.ipa
echo ""
echo "Release:"
echo "  1. Mac App Store → Transporter → IPA upload"
echo "  2. appstoreconnect.apple.com → TestFlight → testers add"
echo "  3. iPhone users ko TestFlight invite (WhatsApp se .ipa mat bhejo)"