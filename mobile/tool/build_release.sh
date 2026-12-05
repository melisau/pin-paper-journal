#!/usr/bin/env bash
# Builds the signed Android App Bundle for Google Play.
#
#   SUPABASE_URL=https://xyz.supabase.co \
#   SUPABASE_PUBLISHABLE_KEY=sb_publishable_... \
#   ./tool/build_release.sh
#
# Needs the upload key: android/key.properties (see RELEASE.md) or the
# ANDROID_KEYSTORE_PATH / _PASSWORD / ANDROID_KEY_ALIAS / ANDROID_KEY_PASSWORD
# environment variables. Output: build/app/outputs/bundle/release/app-release.aab
set -euo pipefail
cd "$(dirname "$0")/.."

: "${SUPABASE_URL:?Set SUPABASE_URL (same value as the web app's NEXT_PUBLIC_SUPABASE_URL)}"
: "${SUPABASE_PUBLISHABLE_KEY:?Set SUPABASE_PUBLISHABLE_KEY (the publishable key, never the service role key)}"
if [[ "$SUPABASE_PUBLISHABLE_KEY" == *service_role* || "$SUPABASE_PUBLISHABLE_KEY" == sb_secret_* ]]; then
  echo "Refusing to build: that looks like a secret key. Use the publishable key." >&2
  exit 1
fi
if [[ ! -f android/key.properties && -z "${ANDROID_KEYSTORE_PATH:-}" ]]; then
  echo "No upload key: create android/key.properties (RELEASE.md) before building for Play." >&2
  exit 1
fi

flutter pub get
flutter analyze
flutter test
flutter build appbundle --release \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY" \
  ${AUTH_REDIRECT_URL:+--dart-define=AUTH_REDIRECT_URL="$AUTH_REDIRECT_URL"} \
  --obfuscate --split-debug-info=build/symbols

echo
echo "Upload this to Play Console → Testing → Internal testing:"
echo "  $(pwd)/build/app/outputs/bundle/release/app-release.aab"
echo "Keep build/symbols (needed to read crash reports)."
