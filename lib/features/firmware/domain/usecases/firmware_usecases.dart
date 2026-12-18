import 'package:vimo/core/utils.dart';
import 'package:vimo/features/firmware/domain/entities/firmware_models.dart';
import 'package:vimo/features/firmware/domain/repositories/firmware_repository.dart';

class FirmwareUseCases {
  FirmwareUseCases(this.repository);
  final FirmwareRepository repository;
  bool get feedConfigured => repository.feedConfigured;
  bool get appBusy => repository.appBusy;
  Stream<bool> get busyChanges => repository.busyChanges;
  Future<FirmwareDeviceStatus> loadStatus() => repository.loadStatus();
  Future<FirmwareRelease> checkOnline() => repository.checkOnline();
  Future<SelectedFirmware?> pick() => repository.pickPackage();
  Future<SelectedFirmware> download(void Function(int, int) onProgress) =>
      repository.download(onProgress: onProgress);
  void cancelDownload() => repository.cancelDownload();

  static String? blockedReason({
    required FirmwareDeviceStatus? status,
    required bool packageReady,
    required bool appBusy,
  }) {
    if (!packageReady)
      return 'لم يتم تجهيز ملف .vimo صالح. اختر الملف وانتظر ظهور اسمه ورقم إصداره.';
    if (status == null)
      return 'لم يستطع التطبيق قراءة حالة OTA من فيمو. تأكد من شبكة البيت ثم اضغط «فحص الاتصال من جديد».';
    if (!status.layoutReady) return 'تقسيم ذاكرة OTA غير جاهز على الروبوت.';
    if (!status.signingReady) return 'مفتاح التوقيع غير جاهز على الروبوت.';
    if (!status.available)
      return 'OTA غير متاح حالياً على الروبوت. أعد فحص حالة الجهاز.';
    if (status.busy)
      return 'الروبوت يجري تحديثاً آخر. انتظر ثم أعد فحص الاتصال.';
    if (status.robotBusy)
      return 'الروبوت مشغول، ربما بجلسة فوكس. أنهِ الجلسة ثم أعد فحص الاتصال.';
    if (appBusy)
      return 'هناك طلب تحكم آخر قيد التنفيذ في التطبيق. انتظر اكتماله.';
    return null;
  }

  Future<FirmwareDeviceStatus?> install(
    SelectedFirmware selected,
    FirmwareDeviceStatus status, {
    required void Function(FirmwareProgress) onProgress,
    required bool Function() cancelled,
  }) {
    final reason = blockedReason(
      status: status,
      packageReady: true,
      appBusy: repository.appBusy,
    );
    if (reason != null) throw AppFailure(reason);
    return repository.install(
      selected,
      expectedHardwareId: status.hardwareId,
      onProgress: onProgress,
      cancelled: cancelled,
    );
  }

  Future<void> dispose() => repository.dispose();
}
