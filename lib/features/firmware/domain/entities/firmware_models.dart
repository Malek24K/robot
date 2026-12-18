/// Safe immutable values exposed by the firmware workflow. Signed image bytes,
/// networking clients and file-provider handles remain in the data layer.
class FirmwareDeviceStatus {
  const FirmwareDeviceStatus({
    required this.firmware,
    required this.hardwareId,
    required this.available,
    required this.layoutReady,
    required this.signingReady,
    required this.busy,
    required this.robotBusy,
  });
  final String firmware, hardwareId;
  final bool available, layoutReady, signingReady, busy, robotBusy;
}

class FirmwareRelease {
  const FirmwareRelease({
    required this.version,
    required this.file,
    required this.fileSize,
    required this.notes,
    required this.newer,
  });
  final String version, file, notes;
  final int fileSize;
  final bool newer;
}

class SelectedFirmware {
  const SelectedFirmware({
    required this.id,
    required this.fileName,
    required this.version,
    required this.imageSize,
  });
  final String id, fileName, version;
  final int imageSize;
}

enum FirmwareStage { checking, sending, verifying, rebooting, confirmed }

class FirmwareProgress {
  const FirmwareProgress(this.stage, this.sent, this.total);
  final FirmwareStage stage;
  final int sent, total;
  double get fraction =>
      total == 0 ? 0 : (sent / total).clamp(0.0, 1.0).toDouble();
}
