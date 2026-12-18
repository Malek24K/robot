# Validation status — NUNO 1.4.0 source revision

## What was actually executed

The included logs were generated against this revision, not copied as proof from a previous release.

| Scope | Result | Evidence |
|---|---|---|
| Actual tickPairing extracted into C++ time/network mocks | PASS | Firmware/validation/test_wifi_timing.txt |
| Actual startup/main-loop policy with mocks | PASS | Firmware/validation/test_startup.txt |
| Six-second gesture/release guard | PASS | Firmware/validation/test_pairing_gesture.txt |
| Actual teardown + home-interface authorization guard | PASS | Firmware/validation/test_setup_teardown.txt |
| Personality NVS failure/idempotency cases | PASS | Firmware/validation/test_personality_storage.txt |
| Digital touch / sleep and wake source tests | PASS | Firmware/validation/test_digital_touch.txt, test_sleep_flow.txt |
| Button, buzzer, focus/routine C++ host tests | PASS | Firmware/validation/button.txt, buzzer.txt, logic.txt |
| Embedded WebUI JavaScript response-order logic | PASS | Firmware/validation/web_ui.txt |
| Twenty cross-file source contract checks | PASS | App/docs/static_contract_results.json |
| Independent Python X25519/PoP/AES-CTR known-answer fixture | PASS | App/docs/security_fixture_check.txt |

The host runner performed 14 successful steps: 7 Python harnesses that compile source fragments, 3 direct C++ compiles plus executions, and 1 Node logic test. The source fragments use mocks instead of the ESP SDK/radio. This validates selected logic and regressions, NOT the entire firmware, native bindings or an end-to-end pairing.

## What was NOT executed / not established

- Full ESP32 Arduino compile, link, flash image sizing and upload: NOT RUN. Arduino CLI / ESP32 cross-toolchain unavailable.
- Flutter/Dart analyzer and Flutter tests (including new HTTP/cookie tests): NOT RUN. Flutter/Dart unavailable.
- Android Gradle build, APK installation, runtime permission/picker/routing behaviour: NOT RUN.
- iOS/Xcode/IPA signing, local-network permission, physical iPhone handoff: NOT RUN.
- ESP32-C3 board, OLED, Wi-Fi RF/channel changes, router interoperability, long-duration reconnect, reboot/power measurements: NOT RUN.
- Graphical message-canvas test: attempted, timed out, NO PASS result. Other browser/OLED renderer tests not rerun for this revision.
- Independent security audit, credential confidentiality under an active attacker, hardware key storage hardening: NOT established by these tests.

No APK, IPA, BIN, ELF or precompiled firmware is supplied. Source/build helpers are complete as files, but integration may still reveal compiler, dependency, platform or device issues. The prior reset log alone did not establish a BLE cause; this change must not be treated as proof that the reset was solved.

## Reproduce checks

From Firmware: `python tests/run_host_tests.py` (requires Python3, g++, Node).
From App: `python tools/check_contracts.py` and `python tools/check_security_fixture.py` (the latter needs Python cryptography).
For the actual app: `dart tool/setup.dart`, `flutter pub get`, `flutter analyze`, `flutter test`, then `flutter build apk --debug`.
For actual firmware: follow README_FIRST.txt or `python build_firmware.py --install` on a computer with Arduino CLI and Internet.

## Required hardware acceptance checks

1. USB-only boot with working OLED and no saved network: open AP, 8-digit code, five-minute closure. Configured boot: no AP.
2. Wrong screen code must not yield a key/network list; correct code must permit encrypted setup. Confirm no cleartext SSID/password/API key is sent as an application payload on the setup channel.
3. Wrong Wi-Fi password, absent router, and storage error must not replace previous settings. Try a different router channel to exercise AP+STA interruption/recovery.
4. Successful join: app persists identity, setup closes, ordinary control works only through home LAN. Verify /v1 endpoints are denied while setup is active, including by targeting the STA address.
5. Kill/reopen app after submitting Wi-Fi: recover pending identity on the home network. Repeat after screen timeout, manual Wi-Fi switch, Android permission rejection and cancelled picker.
6. Reboot, router restart, changed DHCP address, focus/face/touch/button/buzzer functions, optional cloud/Couple. Record Serial output if reboot continues; do not infer a cause from the reset header alone.

These acceptance checks are a checklist for real hardware, not a statement that they have passed.
