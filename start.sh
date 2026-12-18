#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
dart tool/setup.dart
dart tool/check_android.dart
flutter clean
flutter pub get
flutter run "$@"
