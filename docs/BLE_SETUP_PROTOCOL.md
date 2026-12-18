# NUNO BLE setup v1 — firmware/app v1.3.2

Transport: ESP-IDF 4.4.7 protocomm BLE, Security 1 (X25519, SHA256 PoP, AES-CTR).
The client verifies the robot's encrypted proof before transmitting Wi-Fi or
accepting the API key. Security 0 is never enabled. This is Espressif's Security 1
scheme, not an assertion of per-packet authenticated encryption or LAN TLS.

Service UUID: 6e750000-6e6f-4e55-9a6e-6f6e6f000013
Session:      6e75ff51-6e6f-4e55-9a6e-6f6e6f000013 (prov-session)
Control:      6e75ff52-6e6f-4e55-9a6e-6f6e6f000013 (nuno-setup)

Use characteristic write-with-response followed by read, strictly serialized.
No notifications or concurrent requests. The same continuous AES-CTR stream
covers both handshake verification blocks, then alternating encrypted requests
and responses. A transport error ends the session; never retry an encrypted
write on a stream whose position is uncertain. Reconnect and handshake again.
The native GATT transport supports long reads. Minimum negotiated MTU: 185.
Requests <=180 UTF-8 bytes; responses <480 bytes; no ad-hoc chunking.

Code: eight random digits shown below the yellow OLED strip only after a phone
connects to the BLE service. Advertising starts automatically at every boot,
including with saved Wi-Fi. Idle discovery has no five-minute timeout and leaves
faces, touch, routines, LAN and cloud operations available. The five-minute limit
starts at the transport connection, not power-on. Security 1 transport open/close
callbacks are delegated unchanged and observed via an atomic signal; loop() owns
all UI, network and persistence changes. No new unauthenticated endpoint was added.
An interrupted/expired attempt restores unfinished Wi-Fi and restarts advertising
with a fresh PoP. A successful finish stops BLE until reboot or an explicit setup
request. POST /v1/setup and the previous six-second gesture remain optional ways
to reopen discovery without reboot. Active focus/sleep rejects a new setup session.

Encrypted JSON operations (each response includes ok):
- info -> protocol=1, firmware, hardware_id, name, api_key, ip.
- scan -> starts asynchronous station Wi-Fi scan.
- scan_status -> running, failed, count (maximum30).
- scan_item {index} -> ssid, rssi, open; one network per request.
- wifi {ssid_b64,pass_b64} -> begins association. Base64 of UTF-8 preserves
  whitespace/quotes and bounds the maximum 32-byte SSID/63-byte password frame.
- status -> state, connected, ip. States ready/connecting/connected/wifi_failed/
  storage_failed. A failed candidate restores the previous saved Wi-Fi.
- finish -> allowed when connected; schedules BLE shutdown after two seconds (or earlier client disconnect); disables automatic restart for this boot.
- cancel -> closes the session after response; advertising resumes. The client normally disconnects on cancel.

New Wi-Fi is committed only after successful association, in one NVS wifi13
JSON record with readback. Old staSsid/staPass remain migration fallback. The
phone commits id/key/host in one secure paired_device record BEFORE finish.
If LAN handoff fails, keep this record and retry Wi-Fi without re-pairing.
All Wi-Fi/NVS/UI operations run in loop(); BLE callback uses bounded queues.
New cloud jobs are paused only while starting BLE or in a phone setup session;
idle advertising does not pause Couple polling. BLE/Wi-Fi/TLS coexistence and
minimum runtime heap still require a physical-board soak test. Existing
button/off behavior is retained.

Discovery: _nuno._tcp, TCP80, TXT id=<hardwareId>, v=1. Never advertise secrets.
Before sending the API key to a discovered/previously offline IP, POST
/v1/discover with a freshly generated 64-hex nonce. Verify hardware_id and
hex HMAC-SHA256 using ASCII API-key bytes over exact UTF-8 text:
  nuno-discovery-v1\n<nonce>\n<hardwareId>
Firmware limits this public route to one request per200ms. This authenticates
address discovery; protected LAN HTTP remains plaintext on a trusted network.
Client rejects public addresses and redirects. AP isolation/multicast blocking
can prevent local connectivity; same-SSID alone does not override router isolation.

No deployed cloud service is bundled. Couple still uses the unchanged backend.
For distribution, build the app with NUNO_CLOUD_URL and NUNO_CLOUD_PUBLIC_KEY
(public/anon only); this hides developer setup fields from the account UI.
