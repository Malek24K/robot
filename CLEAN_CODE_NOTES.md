# Changed boundaries

- `lib/services/wifi_network_scanner.dart`: injected secure RPC / delay, scan orchestration and retry; independent of Widgets and platform channels.
- `lib/domain/expression_catalog.dart`: protocol identifiers separate from labels; capability-gated legacy compatibility.
- `lib/ui/components/setup_network_list.dart`: presentation-only, callback injection.
- `SoftApSetup`: existing security/session/application flow; receives scanner/transport/security dependencies.
- `PairingScreen`: renders state and forwards lifecycle/user events; does not parse radio scan protocol.
- Firmware `TouchGestures.h` and `FocusEditor.h`: bounded pure state machines, tested without ESP hardware.
- Firmware `FaceAnimator.h`: rendering; generated `FaceAssets.h`: data/decoder only.

This is an incremental refactor, not a claim that every legacy file is fully restructured. Tests under `test/` require Flutter; they were authored but not run here.
