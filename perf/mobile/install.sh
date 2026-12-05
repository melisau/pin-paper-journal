#!/usr/bin/env bash
# Copies the Flutter performance scenarios into the mobile app without
# editing its own code: adds integration_test/perf_test.dart and
# test_driver/perf_driver.dart, and the two SDK dev dependencies if missing.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
app="${1:-$here/../../mobile}"
if [ ! -f "$app/pubspec.yaml" ]; then
  echo "No Flutter app at $app (pubspec.yaml missing)." >&2
  exit 1
fi
package="$(sed -n 's/^name:[[:space:]]*//p' "$app/pubspec.yaml" | head -1 | tr -d '[:space:]')"
mkdir -p "$app/integration_test" "$app/test_driver"
cp "$here/integration_test/perf_test.dart" "$app/integration_test/perf_test.dart"
# Seeded launcher (signed in, 12 journals) when the app has the in-memory
# backend it needs; otherwise the app's own main().
if [ "$package" = "pin_paper" ] && [ -f "$app/test/support/fake_backend.dart" ]; then
  cp "$here/launchers/pin_paper_seeded_launch.dart" "$app/integration_test/perf_launch.dart"
else
  sed "s/APP_PACKAGE/$package/" "$here/launchers/default_launch.dart" > "$app/integration_test/perf_launch.dart"
fi
cp "$here/test_driver/perf_driver.dart" "$app/test_driver/perf_driver.dart"
(
  cd "$app"
  grep -q "integration_test:" pubspec.yaml || flutter pub add 'dev:integration_test:{"sdk":"flutter"}'
  grep -q "flutter_driver:" pubspec.yaml || flutter pub add 'dev:flutter_driver:{"sdk":"flutter"}'
)
echo "Installed perf scenarios for package '$package' in $app."
