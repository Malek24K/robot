# VIMO1.6.0 — signed local OTA source

- Flutter update page with bounded native file selection, format/hash preflight, progress and cancel before commit.
- Authenticated LAN-only endpoints, pinned public-key release verification, inactive-slot flash and explicit commit.
- Retry-safe chunks; no success inferred until same identity/version/ELF returns.
- min_spiffs two-slot layout, preserved NVS region, one-time USB migration required.
- Publisher key generation on owner's machine, no real private keys supplied; signed .vimo output after actual build.
- Native app full rebuild needed; source-only delivery. Host tests and separate operator/user guides.
- Existing GPIO, behavior and provisioning unchanged outside active OTA.

# VIMO 1.5.0

Based on user-uploaded Firmware.zip plus the previously supplied VIMO 1.4.2 app.

- VIMO/فيمو branding; preserve NVS and protocol identifiers and custom profile names.
- One-shot head-inactivity reminders at 30 and 90 total minutes, 2s and 5s tones.
- Randomized no-immediate-repeat existing expressions with bounce, wink and sparkles.
- Every short head touch is a face interaction; removed conflicting double-tap focus control.
- Head hold is OLED-only sleep/wake, including during focus; button hold remains deep standby.
- Optional GPIO0 active-high external peripheral power gate, disabled by default.
- Face/Focus/Inbox navigation; separate last-message RAM reader, up to eight image pages.
- Stronger rhythmic patterns, safety-conscious 50% PWM; no false electrical volume claim.
- App screen-off/wake controls, behavior guide, version and optional gate status.
- New host regression tests; source only, no full target builds or physical testing.
