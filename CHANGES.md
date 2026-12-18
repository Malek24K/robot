# VIMO 1.7.8

- Replaced procedural face drawing with 16 supplied GIF clips, lossless PackBits after 1-bit resizing, deduplication, native timing.
- Digital-contact gesture policy: gentle, affection, repeated/angry and rapid/dizzy. No accelerometer, pressure inference or RSSI motion claim.
- Pure local focus editor state machine with explicit hours/minutes/start/back, 1..120 minutes, 5-minute break, NVS preset only on start.
- Protected editor from head-hold OLED sleep. Preserved button standby/wake, running focus, inbox and secure provisioning priorities.
- Queued robot Wi-Fi scan avoids stale STA connection races; bounded scans, generations, retryable results and mDNS alias/retry.
- Flutter scan service and immutable expression catalog separated from presentation; lifecycle reconnect and native diagnostics.
- Retained Clay UI, routine bitmap compression/verification, secure SoftAP, signed OTA and update feed.
- Publisher discovers existing Arduino CLI in IDE installation without a temporary PATH workaround.
- No new partition layout or signing key. Existing owners must apply the safe patch, not replace their signing header.
