#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
command -v flutter >/dev/null || { echo 'Install Flutter and Android SDK first.' >&2; exit 1; }
dart tool/setup.dart
dart tool/check_android.dart
flutter clean
flutter pub get
flutter analyze --no-fatal-infos
dart tool/test_android_bridge.dart
dart tool/test_branding.dart
flutter test
if [[ -n "${VIMO_UPDATE_FEED_URL:-}" ]]; then
  flutter build apk --debug "--dart-define=VIMO_UPDATE_FEED_URL=$VIMO_UPDATE_FEED_URL"
else
  flutter build apk --debug
fi
printf 'APK: %s/build/app/outputs/flutter-apk/app-debug.apk\n' "$PWD"
