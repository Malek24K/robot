import 'package:vimo/features/firmware/domain/entities/firmware_models.dart';
import 'package:vimo/features/firmware/domain/usecases/firmware_usecases.dart';

class FirmwareState {
  const FirmwareState({
    this.status,
    this.release,
    this.selected,
    this.progress,
    this.loading = false,
    this.working = false,
    this.picking = false,
    this.checkingOnline = false,
    this.downloading = false,
    this.downloadCancelled = false,
    this.onlineChecked = false,
    this.cancelRequested = false,
    this.success = false,
    this.appBusy = false,
    this.downloadedBytes = 0,
    this.error = '',
    this.onlineError = '',
    this.feedConfigured = false,
  });
  final FirmwareDeviceStatus? status;
  final FirmwareRelease? release;
  final SelectedFirmware? selected;
  final FirmwareProgress? progress;
  final bool loading, working, picking, checkingOnline, downloading;
  final bool downloadCancelled,
      onlineChecked,
      cancelRequested,
      success,
      appBusy;
  final bool feedConfigured;
  final int downloadedBytes;
  final String error, onlineError;
  bool get locked =>
      working || loading || picking || checkingOnline || downloading;
  bool get canCancel =>
      working &&
      progress?.stage != FirmwareStage.rebooting &&
      progress?.stage != FirmwareStage.confirmed;
  String? get blockedReason {
    if (working) return 'هناك تحديث قيد التنفيذ.';
    if (picking) return 'جارٍ قراءة ملف التحديث وفحصه.';
    if (loading) return 'جارٍ قراءة حالة التحديث من الروبوت.';
    if (checkingOnline || downloading)
      return 'جارٍ فحص أو تنزيل تحديث آخر. انتظر انتهاءه.';
    return FirmwareUseCases.blockedReason(
      status: status,
      packageReady: selected != null,
      appBusy: appBusy,
    );
  }

  String get stageText => switch (progress?.stage) {
    FirmwareStage.checking => 'فحص الروبوت وتوقيع التحديث…',
    FirmwareStage.sending => 'رفع أجزاء الملف والتحقق من استلامها…',
    FirmwareStage.verifying => 'الملف وصل. جارٍ فحص البرنامج على الروبوت…',
    FirmwareStage.rebooting => 'جارٍ إعادة التشغيل والتحقق من الإصدار الجديد…',
    FirmwareStage.confirmed => 'رجع فيمو بالإصدار الجديد وتم تأكيده.',
    null => 'جارٍ تجهيز التحديث…',
  };
  FirmwareState copyWith({
    FirmwareDeviceStatus? status,
    FirmwareRelease? release,
    SelectedFirmware? selected,
    FirmwareProgress? progress,
    bool clearStatus = false,
    bool clearRelease = false,
    bool clearSelected = false,
    bool clearProgress = false,
    bool? loading,
    bool? working,
    bool? picking,
    bool? checkingOnline,
    bool? downloading,
    bool? downloadCancelled,
    bool? onlineChecked,
    bool? cancelRequested,
    bool? success,
    bool? appBusy,
    int? downloadedBytes,
    String? error,
    String? onlineError,
  }) => FirmwareState(
    status: clearStatus ? null : status ?? this.status,
    release: clearRelease ? null : release ?? this.release,
    selected: clearSelected ? null : selected ?? this.selected,
    progress: clearProgress ? null : progress ?? this.progress,
    loading: loading ?? this.loading,
    working: working ?? this.working,
    picking: picking ?? this.picking,
    checkingOnline: checkingOnline ?? this.checkingOnline,
    downloading: downloading ?? this.downloading,
    downloadCancelled: downloadCancelled ?? this.downloadCancelled,
    onlineChecked: onlineChecked ?? this.onlineChecked,
    cancelRequested: cancelRequested ?? this.cancelRequested,
    success: success ?? this.success,
    appBusy: appBusy ?? this.appBusy,
    downloadedBytes: downloadedBytes ?? this.downloadedBytes,
    error: error ?? this.error,
    onlineError: onlineError ?? this.onlineError,
    feedConfigured: feedConfigured,
  );
}
