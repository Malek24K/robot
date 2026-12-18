# Upgrade existing VIMO checkout to1.6.0

Replace app source/tooling and firmware together. Keep the existing application ID/signing certificate to preserve phone data. Full native rebuild is required for file_picker; lib-only copying/Hot Reload is insufficient. Existing provisioning bridge revision142 is intentionally unchanged.

OldHuge APP flash layout needs one-time USB migration via firmware/build_firmware.py with min_spiffs. Do not flash only the app onto the old table. Keep erase-all disabled; same NVS range retained. Real hardware verification and backup are required.

The publisher's .private directory must NOT be overwritten, regenerated or distributed. Before merging a newer source bundle, restore the same private key AND pinned public key/header from your established release workspace. See OTA_OWNER_AR.md. Uploading unconfigured source with an empty public key disables OTA.
