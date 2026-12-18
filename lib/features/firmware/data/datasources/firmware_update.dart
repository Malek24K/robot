import 'dart:async';
import 'dart:convert';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/firmware/data/models/firmware_package.dart';

import 'package:vimo/features/firmware/data/models/ota_models.dart';
export 'package:vimo/features/firmware/data/models/ota_models.dart';

/// Retries are safe because the device acknowledges identical chunk replays.
/// No "success" is emitted until the SAME device reports the new version AND
/// the expected ELF hash after reboot. A lost final reply is not a failure proof.
class FirmwareUpdater {
  FirmwareUpdater(
    this.transport, {
    this.rediscover,
    this.confirmationTimeout = const Duration(seconds: 90),
    Future<void> Function(Duration)? delay,
  }) : _delay = delay ?? ((duration) => Future<void>.delayed(duration));
  final OtaTransport transport;
  final Future<void> Function()? rediscover;
  final Duration confirmationTimeout;
  final Future<void> Function(Duration) _delay;

  Future<Map<String, dynamic>> _retry(
    String action,
    Map<String, dynamic> data, {
    required bool Function() cancelled,
  }) async {
    for (var attempt = 0; ; attempt++) {
      if (cancelled()) throw const AppFailure('تم إلغاء رفع التحديث.');
      try {
        return await transport.otaCommand(action, data);
      } on OtaNetworkFailure {
        if (attempt >= 2) rethrow;
        await _delay(const Duration(milliseconds: 500));
      }
    }
  }

  void _ack(
    Map<String, dynamic> response,
    String id,
    int expected,
    int total,
    String phase,
  ) {
    if (response['ok'] != true ||
        response['upload_id'] != id ||
        response['received'] != expected ||
        response['total'] != total ||
        response['phase'] != phase) {
      throw const AppFailure(
        'ردّ رفع غير متوقع. أُوقف التحديث لحماية الروبوت.',
      );
    }
  }

  Future<void> install(
    FirmwarePackage package, {
    required String expectedHardwareId,
    required void Function(FirmwareProgress) onProgress,
    bool Function()? cancelled,
  }) async {
    final isCancelled = cancelled ?? () => false;
    void progress(FirmwareStage stage, int sent) =>
        onProgress(FirmwareProgress(stage, sent, package.imageSize));
    progress(FirmwareStage.checking, 0);
    final status = await transport.otaStatus();
    if (status.hardwareId != expectedHardwareId)
      throw const AppFailure('هوية الروبوت تغيّرت. أعد الاتصال بفيمو الصحيح.');
    if (!status.layoutReady)
      throw const AppFailure(
        'يلزم تثبيت نسخة تفعيل OTA وتقسيم الذاكرة مرة واحدة عبر USB.',
      );
    if (!status.signingReady)
      throw const AppFailure(
        'لم يُجهَّز مفتاح التحديث في الروبوت. استخدم سكربت البناء الخاص بالمشروع أولاً.',
      );
    if (!status.available || status.busy || status.robotBusy)
      throw const AppFailure(
        'الروبوت مشغول. أنهِ جلسة الفوكس وانتظر انتهاء الطلب الحالي ثم أعد المحاولة.',
      );
    if (package.keyId != status.keyId)
      throw const AppFailure(
        'الملف صادر بمفتاح مختلف عن مفتاح هذا الروبوت. اطلب النسخة الصحيحة من صاحب المشروع.',
      );
    if (package.imageSize > status.maxImageSize)
      throw const AppFailure('التحديث أكبر من مساحة الذاكرة المخصصة.');
    if (firmwareVersionCode(package.version) <=
        firmwareVersionCode(status.firmware)) {
      throw const AppFailure(
        'هذا الإصدار مثبت بالفعل أو أقدم من الموجود. اختر إصداراً أحدث.',
      );
    }
    final id = secretHex(16);
    var started = false, mayHaveCommitted = false;
    try {
      // Set before sending: a lost start reply may still have opened a device session.
      started = true;
      var reply = await _retry('start', {
        ...package.manifest,
        'upload_id': id,
      }, cancelled: isCancelled);
      _ack(reply, id, 0, package.imageSize, 'receiving');
      var offset = 0;
      while (offset < package.imageSize) {
        final end = (offset + status.chunkSize)
            .clamp(0, package.imageSize)
            .toInt();
        reply = await _retry('chunk', {
          'upload_id': id,
          'offset': offset,
          'data': base64Encode(package.image.sublist(offset, end)),
        }, cancelled: isCancelled);
        _ack(reply, id, end, package.imageSize, 'receiving');
        offset = end;
        progress(
          FirmwareStage.sending,
          offset,
        ); // device-ACKNOWLEDGED bytes, not queued bytes
      }
      progress(FirmwareStage.verifying, offset);
      reply = await _retry('finish', {'upload_id': id}, cancelled: isCancelled);
      _ack(reply, id, offset, package.imageSize, 'verified');
      if (isCancelled())
        throw const AppFailure('تم إلغاء التحديث قبل إعادة التشغيل.');
      mayHaveCommitted = true;
      progress(FirmwareStage.rebooting, offset);
      try {
        reply = await transport.otaCommand('commit', {'upload_id': id});
        _ack(reply, id, offset, package.imageSize, 'rebooting');
      } on OtaNetworkFailure {
        /* It may already be rebooting; verify rather than guessing. */
      }
      final until = DateTime.now().add(confirmationTimeout);
      var misses = 0;
      while (DateTime.now().isBefore(until)) {
        await _delay(const Duration(seconds: 2));
        try {
          final current = await transport.otaStatus();
          if (current.hardwareId != expectedHardwareId)
            throw const AppFailure(
              'عاد جهاز مختلف على عنوان الشبكة؛ لم يُؤكَّد التحديث.',
            );
          if (current.firmware == package.version &&
              current.runningElfSha256 == package.elfSha256) {
            progress(FirmwareStage.confirmed, package.imageSize);
            return;
          }
        } on OtaNetworkFailure {
          misses++;
        }
        if (misses >= 4 && rediscover != null) {
          misses = 0;
          try {
            await rediscover!();
          } catch (_) {
            /* bounded discovery; continue confirmation */
          }
        }
      }
      throw const AppFailure(
        'أُرسل التحديث، لكن لم نتأكد من رجوع الروبوت بالإصدار الجديد. أبقه مشغّلاً، ثم أعد الاتصال وافحص رقم الإصدار. لا تعتبر وصول الرفع إلى 100% دليلاً على نجاح التشغيل.',
      );
    } finally {
      if (started && !mayHaveCommitted) {
        try {
          await transport.otaCommand('cancel', {'upload_id': id});
        } catch (_) {
          /* Device aborts an uncommitted upload after its bounded timeout. */
        }
      }
    }
  }
}
