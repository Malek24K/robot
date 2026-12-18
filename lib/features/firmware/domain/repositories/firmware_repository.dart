import 'package:vimo/features/firmware/domain/entities/firmware_models.dart';

typedef FirmwareRepositoryFactory = FirmwareRepository Function();

/// One firmware route owns one repository session and its verified selection.
abstract interface class FirmwareRepository {
  bool get feedConfigured;
  bool get appBusy;
  Stream<bool> get busyChanges;
  Future<FirmwareDeviceStatus> loadStatus();
  Future<FirmwareRelease> checkOnline();
  Future<SelectedFirmware> download({
    required void Function(int, int) onProgress,
  });
  void cancelDownload();
  Future<SelectedFirmware?> pickPackage();
  Future<FirmwareDeviceStatus?> install(
    SelectedFirmware selected, {
    required String expectedHardwareId,
    required void Function(FirmwareProgress) onProgress,
    required bool Function() cancelled,
  });
  Future<void> dispose();
}
