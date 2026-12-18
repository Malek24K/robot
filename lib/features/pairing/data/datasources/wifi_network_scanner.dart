import 'dart:async';

import 'package:vimo/core/utils.dart';
import 'package:vimo/features/pairing/domain/entities/setup_models.dart';

typedef SetupRpc =
    Future<Map<String, dynamic>> Function(Map<String, dynamic> request);
typedef ScanDelay = Future<void> Function(Duration duration);

class WifiScanCancelled implements Exception {
  const WifiScanCancelled();
}

/// Reads the ROBOT'S scan results over the authenticated provisioning session.
/// No Android Wi-Fi scan, UI widget, password, or global singleton is involved.
/// Transport and delay are injected so failure/retry behaviour is testable.
class WifiNetworkScanner {
  WifiNetworkScanner({
    required SetupRpc rpc,
    ScanDelay? delay,
    this.maxAttempts = 2,
    this.maxPolls = 55,
    this.pollInterval = const Duration(milliseconds: 400),
  }) : _rpc = rpc,
       _delay = delay ?? ((duration) => Future<void>.delayed(duration)),
       assert(maxAttempts > 0),
       assert(maxPolls > 0);

  final SetupRpc _rpc;
  final ScanDelay _delay;
  final int maxAttempts;
  final int maxPolls;
  final Duration pollInterval;

  Future<List<SetupNetwork>> scan({
    bool Function()? cancelled,
    void Function(int attempt)? onAttempt,
  }) async {
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      _checkCancelled(cancelled);
      onAttempt?.call(attempt);
      try {
        final networks = await _scanOnce(cancelled);
        if (networks.isNotEmpty || attempt == maxAttempts) return networks;
      } on WifiScanCancelled {
        rethrow;
      } catch (_) {
        // A fresh scan is safe to retry. Wi-Fi credential writes are NOT retried here.
        if (attempt == maxAttempts) rethrow;
      }
      await _delay(const Duration(milliseconds: 700));
    }
    return const <SetupNetwork>[];
  }

  Future<List<SetupNetwork>> _scanOnce(bool Function()? cancelled) async {
    final started = await _rpc({'op': 'scan'});
    _checkCancelled(cancelled);
    final scanId = started['scan_id']; // Optional for v1.6.x compatibility.
    Map<String, dynamic>? completed;
    for (var poll = 0; poll < maxPolls; poll++) {
      await _delay(pollInterval);
      _checkCancelled(cancelled);
      final status = await _rpc({'op': 'scan_status'});
      _checkCancelled(cancelled);
      _checkGeneration(scanId, status);
      if (status['running'] == true) continue;
      if (status['failed'] == true) {
        throw const AppFailure(
          'تعذّر بحث الروبوت عن الشبكات. قرّبه من الراوتر ثم أعد المحاولة.',
        );
      }
      completed = status;
      break;
    }
    if (completed == null) {
      throw const AppFailure(
        'انتهت مهلة البحث عن الشبكات. يمكنك التحديث أو كتابة اسم الشبكة يدوياً.',
      );
    }
    final count = asInt(completed['count']).clamp(0, 30).toInt();
    final strongestByName = <String, SetupNetwork>{};
    for (var index = 0; index < count; index++) {
      _checkCancelled(cancelled);
      final item = await _rpc({
        'op': 'scan_item',
        'index': index,
        if (scanId is int) 'scan_id': scanId,
      });
      _checkCancelled(cancelled);
      _checkGeneration(scanId, item);
      final ssid = item['ssid'];
      if (ssid is! String ||
          ssid.isEmpty ||
          ssid.startsWith('VIMO-SETUP-') ||
          ssid.startsWith('NUNO-SETUP-')) {
        continue;
      }
      final network = SetupNetwork(
        ssid,
        asInt(item['rssi'], -127),
        item['open'] == true,
      );
      final previous = strongestByName[ssid];
      if (previous == null || network.rssi > previous.rssi) {
        strongestByName[ssid] = network;
      }
    }
    final results = strongestByName.values.toList()
      ..sort((a, b) {
        final strength = b.rssi.compareTo(a.rssi);
        return strength != 0 ? strength : a.ssid.compareTo(b.ssid);
      });
    return List<SetupNetwork>.unmodifiable(results);
  }

  void _checkGeneration(Object? expected, Map<String, dynamic> response) {
    if (expected is int && response['scan_id'] != expected) {
      throw const AppFailure(
        'تغيّرت جلسة البحث؛ يجري إعادة البحث بدلاً من عرض نتائج قديمة.',
      );
    }
  }

  void _checkCancelled(bool Function()? cancelled) {
    if (cancelled?.call() == true) throw const WifiScanCancelled();
  }
}
