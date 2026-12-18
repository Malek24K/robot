# Current patch validation

v1.3.1 changes startup policy only. The new host regression runs the actual main
loop and setup policy with stubbed hardware: the original archive fails when no
SSID is saved; the patch passes with/without saved SSID. Explicit setup still
blocks normal touch only while its pairing UI is intentionally open. Actual
sensor parser, setup gesture and sleep/wake regressions were rerun and passed.
The first displayed frame and animated settling loop were inspected in source.

Flutter runtime behavior is unchanged; only pairing instruction text/version and
bundled firmware changed. No Flutter build or device test was run for this patch.
Firmware compile results are in validation/esp32c3_compile_v131.txt. Earlier reports
below/under inherited directories describe the original v1.3 revision only.

# Verification — v1.3.1

The ESP32-C3 firmware compiled successfully with Huge APP partitions. C++/Python
focus, button, buzzer, sleep/wake, touch, saved personality and six-second pairing
gesture tests passed. Embedded web tests, binary image/layout validation, Dart
syntax parsing and static route/RPC/import checks passed. See validation results
and the firmware BUILD_REPORT.txt for the exact scope.

Flutter 3.35.7 / Dart 3.9.2 could not start on this host:
`Failed to retrieve stack bounds`. Consequently **flutter analyze, flutter test,
Android/iOS builds, APK generation and phone BLE testing were not executed**.
The new Security1 tests compare Dart against a Python-generated X25519/AES-CTR
fixture, but those Dart tests remain UNRUN. Tree-sitter syntax is not type analysis.
No visual Flutter preview or real-radio success is claimed.

Backend SQL and original renderer modules are unchanged. Files in inherited_v12
are historical test evidence, not new test runs. No server was deployed.

## Required phone/board acceptance checks

1. Run `dart tool/setup.dart`, `flutter pub get`, `flutter analyze`, `flutter test`.
   Build/run Android and iOS on supported hardware; merge native permissions when
   using an existing project. Test grant, deny, re-grant and disabled Bluetooth.
2. Install v1.3 with the separate-file migration command. Verify old personality,
   routines, sound preference and Couple remain; test long-button on/off and touch.
3. Every normal boot/reset shows the face. After the original sensor settling
   interval, touch and the button work with no Wi-Fi credentials or an offline router.
   Open first-time/repeat setup through six-second button+touch then release.
   A short/interrupted combined hold must not open setup. Ordinary button still works.
4. Scan, wrong code, retry, valid code, Wi-Fi scan, hidden SSID, wrong Wi-Fi password,
   correct password, open Wi-Fi, maximum UTF-8/escaped SSID/password. Confirm old
   credentials survive a failed association. Test power loss during saving.
5. Phone on another network: binding persists, BLE ends, reconnect succeeds after
   joining home Wi-Fi. Close/background app mid-setup and retry. Rotate DHCP address,
   restart app/robot, test discovery with multicast/AP isolation settings.
6. Repeat setup/start/finish at least ten times, monitor /v1/state free_heap and
   stability; verify BLE stops after success and after the five-minute window.
   Test iOS long characteristic reads and Android negotiated MTU >=185.
7. Verify focus, routines, yellow-strip isolation, faces, buzzer, legacy LAN web UI,
   and Couple via two accounts/robots on different networks against the configured
   backend. Compare current/temperature under the same network and supply conditions.

Only publish a phone build after these checks; supplied BINs are compiled artifacts,
not evidence of real hardware behavior.
