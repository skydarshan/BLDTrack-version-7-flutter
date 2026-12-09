#!/usr/bin/env bash
# Build store-ready artifacts pointed at LIVE API: https://api.bldtrack.ai
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

LIVE_API="${API_BASE_URL:-https://api.bldtrack.ai}"
BUILD_NAME="${BUILD_NAME:-1.0.11}"
BUILD_NUMBER="${BUILD_NUMBER:-29}"

DEFINES=(--dart-define=API_BASE_URL="$LIVE_API")
if [[ -f firebase_release.properties ]]; then
  set -a
  # shellcheck disable=SC1091
  source firebase_release.properties
  set +a
fi
for key in FIREBASE_API_KEY FIREBASE_APP_ID FIREBASE_MESSAGING_SENDER_ID FIREBASE_PROJECT_ID; do
  val="${!key:-}"
  if [[ -n "$val" ]]; then
    DEFINES+=(--dart-define="${key}=${val}")
  fi
done

if [[ ! -f android/app/google-services.json ]]; then
  echo "WARN: android/app/google-services.json missing — add from Firebase Console"
fi

echo "==> Live API: ${LIVE_API}"
echo "==> Version: ${BUILD_NAME}+${BUILD_NUMBER}"

echo "==> flutter pub get"
flutter pub get

echo "==> Android App Bundle (Play Internal / Closed testing)"
if [[ ! -f android/key.properties ]]; then
  echo "ERROR: android/key.properties missing. Create it from android/key.properties.example"
  exit 1
fi
flutter build appbundle \
  --release \
  --build-name="$BUILD_NAME" \
  --build-number="$BUILD_NUMBER" \
  "${DEFINES[@]}"

AAB="build/app/outputs/bundle/release/app-release.aab"
echo "Android AAB: $AAB"

echo "==> iOS IPA (TestFlight) — requires Apple Developer signing in Xcode"
if [[ "$(uname)" == "Darwin" ]]; then
  flutter build ipa \
    --release \
    --build-name="$BUILD_NAME" \
    --build-number="$BUILD_NUMBER" \
    --export-options-plist=ios/ExportOptions.plist \
    --dart-define=API_BASE_URL="$LIVE_API" \
    || echo "WARN: iOS IPA build needs Team ID / certificates. Open ios/Runner.xcworkspace in Xcode → Signing & Capabilities."
  echo "If successful, IPA under: build/ios/ipa/"
else
  echo "Skipping iOS (not macOS)."
fi

echo ""
echo "Done."
echo "  Play Console → Testing → Internal testing → upload $AAB"
echo "  App Store Connect → TestFlight → upload IPA via Xcode Organizer / Transporter"
