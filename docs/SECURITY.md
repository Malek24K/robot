# Security boundaries —1.6.0

OTA addition: owner-signed application packages, RSA2048 PKCS1v1.5 SHA256, pinned PUBLIC key, active-device LAN authentication, inactive-slot write and explicit commit. App verifies integrity only; device verifies signature. No production private key distributed. Do not share .private after generating it. Host tests are not a penetration test or independent cryptographic review.

No Secure Boot/eFuse/flash encryption was enabled. A trusted signed but buggy release can still break boot/Wi-Fi; automatic rollback is not enabled by the stock prebuilt bootloader. Keep USB recovery available. OTA updates app only, not partitions/bootloader. Existing LAN HTTP is not encrypted and requires a trusted private network. Version floor is software-only. See OTA_PROTOCOL.md.


The setup AP is intentionally open and local-only. It supplies no Internet access. A nearby device can observe the SSID and traffic sizes, attempt connections, or deny service. One-client/five-minute limits reduce exposure but are not a DoS defense. Keep the OLED code private and reopen setup for a new code when necessary.

Credentials and the device API key travel in Espressif Security 1 payloads after the OLED proof handshake, not in plaintext Wi-Fi configuration requests. Security 1 is X25519 / PoP / AES-CTR: it is not TLS and is not AEAD; this project does not claim modern per-message authenticated encryption or an independent penetration test. The JSON protocol is deliberately bounded and plaintext/Security0 fallback is not provided. The client does not follow HTTP redirects and resets cryptographic state on exchange errors.

All ordinary API access, including discovery, is blocked during the open AP window, even when addressed through the STA IP. Old subnet-based authentication bypass was removed. Normal control after setup remains HTTP with a bearer-style device key on a trusted LAN; a hostile LAN is outside this protection. Do not port-forward the robot, expose it publicly, or put it on an untrusted shared network. Discovery verifies HMAC proof before sending a device key to a candidate address; this does not turn subsequent HTTP into TLS.

The phone keeps the device key and pending identity in flutter_secure_storage. Wi-Fi password and OLED proof are not persisted by the app. Robot Wi-Fi and API key remain in the project's NVS storage; flash/NVS encryption and secure boot were not introduced. Physical access to an unprotected board/flash is outside the threat model. Sensitive application buffers are cleared in several paths, but this is not a guarantee that every managed-language copy is zeroized.

No code/key/password is intentionally written to Serial or added to logs. Fixed fixture values under test/ are test-only, never actual credentials. Cloud HTTPS certificate validation remains enabled; cloud configuration and backend ownership still require the project's existing setup. No credentials/accounts were created by this edit.
