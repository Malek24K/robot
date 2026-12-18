# VIMO1.6.0 OTA addition

See OTA_PROTOCOL.md for the new OTA routes. All pre-existing control/provisioning contracts below remain.

# VIMO 1.5.0 transport and behavior contract

## Temporary provisioning

Open SSID `VIMO-SETUP-<six-character suffix>`, one AP station, address `192.168.4.1`. Setup exists for at most 300 seconds; first boot with no saved SSID opens it automatically, configured boots do not. Button plus head touch held six seconds and then both released requests setup outside focus/power-off. Working OLED and writable NVS are required.

HTTP port 8080, binary POST endpoints `/prov-session` and `/nuno-setup`. Transport is ESP-IDF protocomm_httpd, security scheme 1 only. The client retains its `session=<uint32>` cookie. Register HTTP transport before security/application endpoints. No ordinary API key is sent in HTTP headers on this interface.

Security 1 uses X25519, the SHA-256 hash of the eight-digit OLED proof as part of the key derivation, and a continuous AES-CTR stream shared across verification and application exchanges. This is not TLS, Security 2, or an AEAD protocol. A failed/timed-out exchange invalidates the client cipher state; recover with a new handshake, never blindly retransmit ciphertext.

Decrypted request JSON: fewer than 384 bytes including room for terminator. Decrypted response: fewer than 480 bytes. Fields and operations:

| op | request fields | result |
|---|---|---|
| info | none | protocol=1, transport=softap, security=1, firmware, hardware_id, name, api_key, ip |
| scan | none | start/retain async scan; refuses during joining |
| scan_status | none | running, count (up to 30), failed |
| scan_item | index | ssid, rssi, open |
| wifi | request_id UUID, ssid_b64, pass_b64 | begin trial; same request_id is idempotent |
| status | none | state, request_id, connected, ip |
| finish | none | requires connected and not joining; AP close scheduled after 2.5s |
| cancel | none | close after 1.5s; unfinished trial restores old network |

All operations above require the authenticated encrypted session. Passwords are 0 bytes for open networks, or 8–63 UTF-8 bytes; SSID 1–32 bytes, no NUL. Enterprise/captive-portal provisioning is not implemented. A trial has 30 seconds. Association+DHCP and confirmed NVS write precede state=connected; storage_failed/wifi_failed preserve the old live settings. Success without finish closes after up to 60s, bounded by the original 300s window. Reopening setup generates a fresh code.

AP+STA association can interrupt a phone connection due to channel changes. The app resolves a lost Wi-Fi ACK using request_id, not by assuming disconnect means success. It persists robot identity/key before submission, not the Wi-Fi password, and supports LAN recovery afterward.

## Home-LAN control

HTTP port 80. Ordinary control/discovery is rejected while AP/setup is active or teardown pending. After setup, the socket's local address must match the connected STA address. All state-changing and ordinary API requests require `X-Device-Key`; the public challenge `/v1/discover` is home-only, changes no state, and uses HMAC-SHA256 with the existing device key to prove identity before the client sends that key.

mDNS `_nuno._tcp` advertises port 80 with TXT `id` and `v=1`. Discovery is a convenience, not authentication. `/v1/setup` is an authenticated request to reopen setup. `/v1/network` rejects direct credential updates with HTTP410/use_secure_setup. Existing `/v1/state`, time, profile, focus, expression, routines and cloud contracts remain implemented in Connected.h and consumed by robot_api.dart.

Runtime BLE is absent. Firmware stores Wi-Fi in existing NVS wifi13; no format migration or erase-all is required. Existing cloud HTTPS/backend behaviour is retained and optional.

## VIMO 1.5 behavior extensions (backward-compatible)

`/v1/state` keeps `product: "nuno"` and protocol_version=1. New optional fields:
`screen_sleeping`, `idle_stage` (0/1/2), `seconds_since_head_touch`,
`inbox.available`, `inbox.pages`, `power.peripheral_switch_pin`,
`power.physical_peripheral_cut_available`, `sound.pwm_duty_percent`,
`sound.idle_gentle_ms`, `sound.idle_strong_ms`.
`sleeping` now reports display-only sleep (the home API is offline in button deep standby).
`/v1/expression` sleep and wake control OLED only and are allowed during focus.
The legacy `/api/command` also supports wake. Focus commands remain unchanged.
Head taps no longer mutate focus or acknowledge messages. Button navigation includes
an always-present Inbox page. The latest RAM inbox supports eight 128x42 pages.
No stored credential, RPC, HMAC input, platform channel or mDNS service was renamed.
