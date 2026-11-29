#!/usr/bin/env bash
# Builds, validates and uploads RateWise to App Store Connect.
#
# Run on a Mac with Xcode 15.4 or newer installed. Before the first run:
#   xcrun notarytool store-credentials  (not needed; the App Store key is enough)
#
# Usage:
#   ./scripts/upload.sh ios            # build and upload the iPhone/iPad app
#   ./scripts/upload.sh macos          # build and upload the Mac app
#   ./scripts/upload.sh ios --validate # upload and wait for App Store Connect to process it
#
# Required environment variables:
#   TEAM_ID     your 10-character Apple Developer Team ID
#   API_KEY     the Key ID of an App Store Connect API key (.p8)
#   API_ISSUER  the Issuer ID shown next to that key
#
# The .p8 file must be at ~/.appstoreconnect/private_keys/AuthKey_$API_KEY.p8

set -euo pipefail

PLATFORM="${1:-ios}"
MODE="${2:-}"

: "${TEAM_ID:?set TEAM_ID to your Apple Developer Team ID}"
: "${API_KEY:?set API_KEY to your App Store Connect key id}"
: "${API_ISSUER:?set API_ISSUER to your App Store Connect issuer id}"

SCHEME="RateWise"
PROJECT="RateWise.xcodeproj"
BUILD_DIR="build"
ARCHIVE="$BUILD_DIR/RateWise-$PLATFORM.xcarchive"

case "$PLATFORM" in
  ios)   DEST='generic/platform=iOS' ;;
  macos) DEST='generic/platform=macOS' ;;
  *)     echo "unknown platform: $PLATFORM (use ios or macos)"; exit 1 ;;
esac

echo "== generating the project"
if command -v xcodegen >/dev/null 2>&1; then
  xcodegen generate
else
  echo "xcodegen not found; using the checked-in project if it exists."
  echo "install it with: brew install xcodegen"
  [ -d "$PROJECT" ] || { echo "no $PROJECT and no xcodegen"; exit 1; }
fi

echo "== archiving $PLATFORM"
rm -rf "$ARCHIVE"
xcodebuild archive \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination "$DEST" \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  CODE_SIGN_STYLE=Automatic \
  | tee "$BUILD_DIR/archive-$PLATFORM.log" \
  | grep -E "error:|warning: .*deprecated|ARCHIVE SUCCEEDED|ARCHIVE FAILED" || true

if [ ! -d "$ARCHIVE" ]; then
  echo "archive failed, see $BUILD_DIR/archive-$PLATFORM.log"
  exit 1
fi

echo "== uploading"
rm -rf "$BUILD_DIR/export-$PLATFORM"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportPath "$BUILD_DIR/export-$PLATFORM" \
  -exportOptionsPlist ExportOptions.plist \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$HOME/.appstoreconnect/private_keys/AuthKey_$API_KEY.p8" \
  -authenticationKeyID "$API_KEY" \
  -authenticationKeyIssuerID "$API_ISSUER"

echo "== uploaded"
echo "App Store Connect shows the build under TestFlight in a few minutes."
echo "Open https://appstoreconnect.apple.com/apps and answer the export compliance question once."

if [ "$MODE" = "--validate" ]; then
  echo "== waiting for processing"
  # altool reports the same state App Store Connect does; 30 minutes is enough for a build this size.
  for attempt in $(seq 1 30); do
    sleep 60
    if xcrun altool --build-info --apiKey "$API_KEY" --apiIssuer "$API_ISSUER" 2>&1 | grep -q "state.*VALID"; then
      echo "build is ready"
      exit 0
    fi
    echo "  still processing ($attempt/30)"
  done
  echo "still processing; check App Store Connect directly"
fi
