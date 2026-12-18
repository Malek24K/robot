import 'package:vimo/core/utils.dart';
import 'package:vimo/features/firmware/data/models/firmware_package.dart';

class OtaNetworkFailure extends AppFailure {
  const OtaNetworkFailure()
    : super(
        'انقطع التواصل مع الروبوت أثناء التحديث. أبقه مشغّلاً وعلى شبكة البيت.',
        -1,
      );
}

class OtaStatus {
  OtaStatus.fromJson(Map<String, dynamic> j)
    : firmware = j['firmware']?.toString() ?? '',
      hardwareId = j['hardware_id']?.toString() ?? '',
      keyId = j['key_id']?.toString() ?? '',
      runningElfSha256 = j['running_elf_sha256']?.toString() ?? '',
      available = j['available'] == true,
      layoutReady = j['layout_ready'] == true,
      signingReady = j['signing_ready'] == true,
      busy = j['busy'] == true,
      robotBusy = j['robot_busy'] == true,
      rollbackSupported = j['rollback_supported'] == true,
      maxImageSize = asInt(j['max_image_size']),
      chunkSize = asInt(j['chunk_size']) {
    if (j['ota_protocol'] != 1 ||
        j['product'] != 'VIMO' ||
        j['board'] != otaBoard ||
        j['layout'] != otaLayout ||
        hardwareId.isEmpty ||
        maxImageSize != otaMaxImageBytes ||
        chunkSize != 4096) {
      throw const AppFailure(
        'واجهة التحديث في الروبوت غير متوافقة مع التطبيق.',
      );
    }
    firmwareVersionCode(firmware);
  }
  final String firmware, hardwareId, keyId, runningElfSha256;
  final bool available,
      layoutReady,
      signingReady,
      busy,
      robotBusy,
      rollbackSupported;
  final int maxImageSize, chunkSize;
}

abstract interface class OtaTransport {
  Future<OtaStatus> otaStatus();
  Future<Map<String, dynamic>> otaCommand(
    String action,
    Map<String, dynamic> body,
  );
}

enum FirmwareStage { checking, sending, verifying, rebooting, confirmed }

class FirmwareProgress {
  const FirmwareProgress(this.stage, this.sent, this.total);
  final FirmwareStage stage;
  final int sent, total;
  double get fraction =>
      total == 0 ? 0 : (sent / total).clamp(0.0, 1.0).toDouble();
}
