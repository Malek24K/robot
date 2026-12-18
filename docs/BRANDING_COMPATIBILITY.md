# Branding versus persistent/protocol identifiers

User-visible brand: **VIMO / فيمو**. Setup SSID: **VIMO-SETUP-XXXXXX**. Device display ID: **VIMO-XXXXXX**. mDNS hostname prefix: **vimo-**. Launcher display label: **VIMO | فيمو**.

The following intentionally remain unchanged to avoid a destructive migration:

- Flutter package nuno_companion and generated application identity dev.nuno.nuno_companion. Existing custom application/signing identities are retained by the installer.
- Flutter secure/preferences key prefix nuno_ and ESP Preferences namespace nuno.
- Android platform channel names nuno/wifi_setup and nuno/local_network; both sides still match.
- Local protocol product value nuno, protocol version 1, endpoint nuno-setup, and discovery HMAC domain nuno-discovery-v1.
- DNS-SD service type _nuno._tcp; firmware, Flutter discovery and iOS permission declaration still agree. The host and displayed robot identity use the new name.
- Existing nuno_* SQL tables/functions/RPC names, cloud credentials and certificate roots.
- Historical native templates under tool/native/legacy, used only to recognize an upgrade safely; they are not compiled as application classes.

Only former default profile names (case-insensitive NUNO and exact نونو) migrate to فيمو. Personal names are preserved. New profile defaults are فيمو. The default firmware rename writes only profileName, not Wi-Fi credentials or device keys. Failed storage writes remain retryable on reboot.

Cloud build definitions accept VIMO_CLOUD_URL/VIMO_CLOUD_PUBLIC_KEY first, falling back to the historical NUNO_CLOUD_URL/NUNO_CLOUD_PUBLIC_KEY. Display template changes do not automatically modify a deployed cloud email template or user-generated cloud records.

Do not erase ESP NVS or uninstall/clear app data merely for the rename. Preserving installed application data still requires matching application ID and signing identity. These are source-level compatibility measures, not a guarantee of migration on an untested physical device.
