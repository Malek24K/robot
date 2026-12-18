# Primary implementation references

Consulted for the relevant versioned transport and native workflow; reference review is not a substitute for compilation/hardware testing.

- ESP-IDF protocomm / Security1: https://docs.espressif.com/projects/esp-idf/en/v4.4/esp32/api-reference/provisioning/protocomm.html
- IDF4.4.7 HTTPD transport header: https://raw.githubusercontent.com/espressif/esp-idf/v4.4.7/components/protocomm/include/transports/protocomm_httpd.h
- IDF4.4.7 HTTPD session cookies and endpoint registration: https://raw.githubusercontent.com/espressif/esp-idf/v4.4.7/components/protocomm/src/transports/protocomm_httpd.c
- IDF4.4.7 security registration: https://raw.githubusercontent.com/espressif/esp-idf/v4.4.7/components/protocomm/src/common/protocomm.c
- Arduino ESP32 2.0.17 board menu names: https://raw.githubusercontent.com/espressif/arduino-esp32/2.0.17/boards.txt
- Android local-only Wi-Fi request: https://developer.android.com/develop/connectivity/wifi/wifi-bootstrap
- Android local-network permission rollout: https://developer.android.com/privacy-and-security/local-network-permission


## OTA implementation references (checked2026-10-24)
- Espressif ESP-IDF4.4.7 ESP32-C3 OTA API/rollback: https://docs.espressif.com/projects/esp-idf/en/v4.4.7/esp32c3/api-reference/system/ota.html
- Official Arduino2.0.17 min_spiffs layout: https://raw.githubusercontent.com/espressif/arduino-esp32/2.0.17/tools/partitions/min_spiffs.csv
- Prior Huge APP layout: https://raw.githubusercontent.com/espressif/arduino-esp32/2.0.17/tools/partitions/huge_app.csv
- Native file selection package: https://pub.dev/packages/file_picker/versions/10.3.10
