# VIMO 1.6.2 — Validation scope

- **Host C++ tests:** `python firmware/tests/run_host_tests.py` — all pass after updating test stubs for the screen-restoration state.
- **PackBits codec:** `g++ -std=c++17 -Wall -Wextra -Werror -O2 firmware/tests/test_routine_packbits.cpp -o test && ./test` — 2,400 672-byte frame round trips (sparse, dense, random), corrupt and wrong-output-length rejection.
- **OTA simulated handlers:** `python firmware/tests/run_ota_host.py` — 17 simulation scenarios (flash/network/HTTP mocked); signature/hash validated with OpenSSL.
- **Storage:** static code review confirmed `PUT /v1/routines` previously sent 500 on `Preferences.putBytes("routines12", raw JSON including up to six 896-char image frames)`. The revised handler packs each OLED frame before storing a compact versioned NVS snapshot. It commits the new key before removing any old snapshot and only updates in-memory routines after successful write. No claims of physical NVS validation.
- **Synchronization:** app now compares fresh robot state with the transmitted routines before clearing dirty state, and firmware filters out inactive empty slots.
- **Delivery:** due reminders queue through ongoing notifications and show different titles/moods for action types; deep sleep still suspends CPU scheduling, as before.
- **User-visible appearance:** Flutter theme/widgets/home/screens include finance-dashboard-inspired clay cards and softened navigation; app remains a robot controller, not a finance product.

**Not run here:** Arduino core compilation/linking, image size check against 1,966,080 byte OTA slot, Flutter analyzer/build/tests, real phone-LAN request, physical OLED/audio/NVS persistence, real update acceptance. No owner private key included. Do not distribute as production-tested binary.
