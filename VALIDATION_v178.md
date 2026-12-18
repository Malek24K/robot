# VIMO 1.7.8 — actual validation and limitations

## Executed here

- `python firmware/tests/run_host_tests.py`: **27/27 command entries passed**, including compilation entries. This is NOT 27 distinct hardware tests.
- Actual touch parser compiled with both active levels; debounce, held-at-boot suppression, rollover, short/long holds, editing conflicts.
- Actual power/button functions compiled with optional peripheral gate disabled and GPIO0 mock; no current measurement.
- Local editor: 72,000 bounded increments, 00:00 rejection, 120-minute ceiling, start/back and timeout rollover.
- Actual face renderer: **11,840 rendered frames**, 16 unique whole-clip sequences; all 874 asset records decode; all clips retain 4,000ms cycles.
- Digital gestures: gentle/nonrepeat, rapid triple/dizzy, spaced five/angry, cooldown, longer contact, rollover. No physical movement test.
- Actual scan scheduler: delayed start, connected/disconnected STA, fail/empty scan, timeout, generation/retry, rollover. Radio is mocked.
- Routine compression regression and existing timing/inbox/sound/browser tests passed.
- `python firmware/tests/run_ota_tests.py`: **5/5 command entries passed**, including package, signature/feed, format and mocked OTA-handler checks. Host OpenSSL, not ESP mbedTLS hardware execution.
- Portable GIF converter regenerates identical `FaceAssets.h` SHA256; originals are kept in firmware/animation_sources.
- CLI locator unit tests pass for PATH, existing IDE, project tool, explicit invalid override, and missing tool.

## Not executed / not claimed

- No ESP32 cross-compilation, actual sketch flash/heap measurement, radio scan or phone provisioning test.
- No Flutter/Dart analyzer, Flutter tests, Kotlin/Android build, APK or iOS build. Flutter tests were added, not executed.
- No actual OLED, buzzer loudness, motion sensing, battery/current or deep-sleep electrical measurements.
- No signed .vimo produced: only the owner's existing private key can produce the update accepted by their robot.

## Reproduction

```text
python firmware/tests/run_host_tests.py
python firmware/tests/run_ota_tests.py
flutter pub get
flutter analyze --no-fatal-infos
flutter test
dart tool/test_android_bridge.dart
```

The native/core mocks validate logic and integration boundaries; they do not substitute for the physical acceptance checklist in START_HERE_AR.md. Historical v1.6.x documentation in this archive is not evidence of a v1.7.8 hardware test.

- Safe patch installer: applied twice to a temporary existing project with spaces; original signing/public/partition/private sentinel files unchanged, original sketch backed up, invalid target rejected. No real private key used.
