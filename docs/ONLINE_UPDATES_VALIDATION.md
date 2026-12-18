# Validation — online update catalog extension (Flutter 1.6.2)

- Python `firmware/tests/test_update_feed.py`: 5 local passing tests, including signed synthetic release publication, duplicate/downgrade prevention, publisher key mismatch, corrupted package, invalid filename, oversized notes.
- Existing OTA host suite `firmware/tests/run_ota_tests.py`: publisher, format compiler, format runtime, and simulated HTTP handlers passed in the current container.
- New Flutter tests: `test/update_catalog_test.dart`: expected to run with `flutter test`, checking URL constraints, key/version matching, valid feed download, redirect rejection, corruption rejection, and payload overrun; **not executed here** because Flutter/Dart SDK is unavailable.
- No Flutter APK, signed real ESP binary, `.vimo` release, GitHub Pages site, or physical-device OTA test was generated or performed here.
- Do not distribute before real Flutter compilation, test suite run, HTTPS upload test, installed application network test, and a physical OTA success/recovery check.
