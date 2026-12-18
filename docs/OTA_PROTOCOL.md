# VIMO OTA v1 — implemented source contract

Local authenticated HTTP, same configured RobotApi base/port as existing LAN commands. Every OTA route enforces allowWrite()/authorizeDevice(); no open-AP or plaintext provisioning bypass. Hardware ID is unchanged. No cloud endpoint is needed.

GET /v1/ota/status: firmware, hardware_id, public key_id, layout_ready, signing_ready, available, busy, robot_busy, chunk_size=4096, max_image_size=1966080, running_elf_sha256, actual rollback_supported.
POST /v1/ota/start: format/product/board/layout/version/image_size/sha256/elf_sha256/key_id/signature + upload_id (32 lowercase hex). Checks signature and rejects old/wrong builds before erase.
POST /v1/ota/chunk: upload_id, zero-based offset, base64 data <=4096 decoded bytes. Exact last-chunk replay is idempotent; changed replay aborts; other offsets rejected.
POST /v1/ota/finish: upload_id. Verifies SHA256 and esp_ota_end; does NOT select new boot partition.
POST /v1/ota/commit: upload_id. Selects boot partition and reboots after reply grace. Client sends commit once, then verifies postboot identity/version/ELF even when reply is lost.
POST /v1/ota/cancel: upload_id. Allowed before commit only. Inactive slot may contain incomplete data but is never selected.

Per-request JSON max is existing 10000 bytes; OTA responses app-bound to4096. Device buffer4096; RSA signature256 bytes. Upload inactivity120s, total600s; timeout aborts uncommitted session. Active upload blocks normal writes, focus/idle/touch/button handling and background operations; no hardware power-cut prevention exists if power is physically disconnected.

Package bytes: ASCII VIMOOTA1 (8), JSON length LE uint32 (4), JSON (100..2048), raw application. Manifest exactly10 fields: format,product,board,layout,version,image_size,sha256,elf_sha256,key_id,signature. Canonical signature input ASCII with FINAL newline:

```text
VIMO-OTA-1
VIMO
esp32c3-supermini-4mb
esp32c3-4m-min-spiffs-v1
<MAJOR.MINOR.PATCH>
<image_size decimal>
<lowercase raw image SHA256>
<lowercase app descriptor ELF SHA256>
<first16 lowercase SHA256(SPKI DER public key)>
```

Signature RSA2048 PKCS1v1.5 SHA256. Strict numeric version components0..999, no leading zeros; order a*1000000+b*1000+c. App parses integrity, robot verifies publisher signature. This is custom application-level authenticity, not ESP Secure Boot, TLS, or an audited protocol. Trusted LAN required; bearer device keys remain exposed to a hostile LAN. Physical modification of flash remains possible without hardware protections.

The publisher parses the actual app header/segments/checksum/optional appended SHA; C3 chipid5 and appdescriptor magic; compiled version/board/layout marker and matching retained public key. Never signs merged-flash or bootloader images. Oversize >0x1E0000 stops release. Partitions are strictly validated from compiled partitions.bin before USB flash. The owner key remains local and excluded from source distributions. Rotation and partition/bootloader changes are not supported over this path.

Success in Flutter requires the SAME hardware_id + new firmware string + signed expected ELF hash after reboot, not merely100% upload or HTTP200. Discovery remains authenticated using the previously saved identity/key. Postboot rollback is advertised only if bootloader config actually enables it; stock pinned core does not.
