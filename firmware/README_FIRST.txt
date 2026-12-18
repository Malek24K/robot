VIMO / فيمو 1.6.0 — OTA-enabled ESP32-C3 SOURCE

No compiled firmware is included. No real publisher private key is included.
FIRST READ OTA_OWNER_AR.md and START_HERE_AR.md.

Owner first build/USB migration (Python3.10+ / Arduino CLI required):
  BUILD_OTA_RELEASE.cmd --install --init-signing --port COM5
Later release (same key; no USB upload):
  BUILD_OTA_RELEASE.cmd --version 1.6.1

ESP32 Arduino core2.0.17, ESP32C3 Dev Module4MB, DIO40MHz, CDCOnBoot.
PartitionScheme=min_spiffs + included partitions.csv; NEVER Huge APP.
EraseFlash=none; old NVS range retained. Back up settings before migration.

Each OTA app slot:1966080 bytes. Oversized builds are refused.
End users get releases/VIMO-<version>-ESP32C3.vimo, NOT source/BIN/keys.
They update via the VIMO1.6.0 app on the home LAN, without an IDE.

The default OtaSigningKey.h intentionally has no real key. Run the owner build
helper to pin YOUR public key before flashing. Private key stays in .private/;
back it up securely and never include it in a distributed source ZIP.

No guarantee of automatic rollback after booting a buggy release with the
stock bootloader. Test every release on hardware. See VALIDATION.md.
