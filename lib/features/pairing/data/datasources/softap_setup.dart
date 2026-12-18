import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/pairing/data/datasources/provisioning_http.dart';
import 'package:vimo/features/pairing/data/datasources/provisioning_security.dart';
import 'package:vimo/features/pairing/domain/entities/setup_models.dart';
import 'package:vimo/features/pairing/data/datasources/setup_reachability.dart';
import 'package:vimo/features/pairing/data/datasources/wifi_setup_access.dart';
import 'package:vimo/features/pairing/data/datasources/wifi_network_scanner.dart';

class SetupLinkLost implements Exception {
  const SetupLinkLost();
}

class _SetupDeadlineExpired implements Exception {
  const _SetupDeadlineExpired();
}

class SoftApSetup extends ChangeNotifier {
  SoftApSetup({
    ProvisioningHttp? wire,
    ProvisioningSecurity? security,
    WifiNetworkScanner? scanner,
    Future<bool> Function()? joinNetwork,
    Future<void> Function()? useConnectedNetwork,
    Future<bool> Function()? tryUseConnectedNetwork,
    Future<void> Function()? releaseNetwork,
    Future<void> Function()? probe,
    Future<void> Function(Duration)? delay,
    this.joinTimeout = const Duration(seconds: 45),
    this.finishTimeout = const Duration(seconds: 10),
  }) : _wire = wire ?? ProvisioningHttp(),
       _security = security ?? ProvisioningSecurity(),
       _joinNetwork = joinNetwork ?? WifiSetupAccess.join,
       _useConnectedNetwork =
           useConnectedNetwork ?? WifiSetupAccess.useConnectedNetwork,
       _tryUseConnectedNetwork =
           tryUseConnectedNetwork ?? WifiSetupAccess.tryUseConnectedNetwork,
       _releaseNetwork = releaseNetwork ?? WifiSetupAccess.release,
       _probe = probe ?? SetupReachability.ensure,
       _delay = delay ?? Future<void>.delayed {
    _scanner = scanner ?? WifiNetworkScanner(rpc: _read);
  }
  final ProvisioningHttp _wire;
  final ProvisioningSecurity _security;
  late final WifiNetworkScanner _scanner;
  final Future<bool> Function() _joinNetwork, _tryUseConnectedNetwork;
  final Future<void> Function() _useConnectedNetwork, _releaseNetwork, _probe;
  final Future<void> Function(Duration) _delay;
  final Duration joinTimeout, finishTimeout;
  Stopwatch? _transactionClock;
  Duration? _transactionLimit;

  Duration _budget([Duration maximum = const Duration(seconds: 8)]) {
    final clock = _transactionClock;
    if (clock == null) return maximum;
    final remaining = _transactionLimit! - clock.elapsed;
    if (remaining <= Duration.zero) throw const _SetupDeadlineExpired();
    return remaining < maximum ? remaining : maximum;
  }

  Future<T> _withinDeadline<T>(
    Duration limit,
    Future<T> Function() operation,
  ) async {
    final clock = Stopwatch()..start();
    _transactionClock = clock;
    _transactionLimit = limit;
    try {
      return await operation();
    } finally {
      clock.stop();
      if (identical(_transactionClock, clock)) {
        _transactionClock = null;
        _transactionLimit = null;
      }
    }
  }

  Future<List<int>> _exchange(String endpoint, List<int> bytes) =>
      _wire.exchange(endpoint, bytes, timeout: _budget());

  Future<void> _wait(Duration duration, int generation) async {
    final wait = _budget(duration);
    await _delay(wait);
    _check(generation);
  }

  Future<void> _recoverRoute(int generation) async {
    _check(generation);
    status =
        'الشبكة تنتقل إلى الراوتر… نعيد الاتصال بفيمو للتحقق من نفس المحاولة.';
    _notify();
    await _wait(const Duration(milliseconds: 600), generation);
    // Rebind an already connected setup network silently; never reopen the
    // Android picker or send credentials until a fresh Security1 handshake.
    try {
      await _tryUseConnectedNetwork().timeout(
        _budget(const Duration(seconds: 2)),
      );
    } catch (_) {
      // iOS/manual routing can recover without Android's binding operation.
    }
    _check(generation);
  }

  bool _closed = false;
  int _generation = 0;
  Future<void>? _releasePending;

  void _check([int? generation]) {
    if (_disposed ||
        _closed ||
        (generation != null && generation != _generation)) {
      throw const SetupLinkLost();
    }
    _budget();
  }

  bool _disposed = false, _authenticated = false, _exchangeBusy = false;
  String _pin = '', _id = '', _key = '';
  bool busy = false;
  String phase = 'connect', status = '', error = '', connectedIp = '';
  List<SetupNetwork> networks = [];
  PairedRobot? get identity => _id.isEmpty
      ? null
      : PairedRobot(
          id: _id,
          key: _key,
          host: connectedIp.isEmpty ? '192.168.4.1' : connectedIp,
        );

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (busy || _disposed || _closed) return;
    final generation = _generation;
    busy = true;
    error = '';
    _notify();
    try {
      await action();
    } catch (e) {
      if (!_disposed && !_closed && generation == _generation) {
        error = e is _SetupDeadlineExpired
            ? 'انتهت مهلة متابعة شبكة فيمو. إذا اختفت شبكة الإعداد، أعد الهاتف إلى شبكة البيت ثم استخدم استعادة الربط؛ لا تعِد إرسال كلمة السر قبل التحقق.'
            : e is AppFailure
            ? e.message
            : 'انقطع الاتصال بشبكة فيمو أو انتهت نافذة الإعداد. أعد اختيار شبكته وتحقق من الرمز. إذا اختفت الشبكة بعد إرسال كلمة السر، جرّب استعادة الربط من شبكة البيت.';
      }
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> connect({bool manual = false}) async {
    if (_disposed || busy) return;
    // Reopening is explicit. A late callback from an older operation cannot
    // reopen a closed session or publish a new wizard step.
    _closed = false;
    _releasePending = null;
    ++_generation;
    await _run(() async {
      final generation = _generation;
      _resetSession();
      _pin = '';
      _id = '';
      _key = '';
      connectedIp = '';
      networks = [];
      phase = 'connect';
      status = 'تجهيز اتصال Wi-Fi…';
      _notify();
      if (manual) {
        await _useConnectedNetwork();
        _check(generation);
      } else if (!await _joinNetwork()) {
        _check(generation);
        status =
            'اختر VIMO-SETUP من إعدادات Wi-Fi، ثم ارجع واضغط «أنا متصل بالشبكة». لا تحتاج كلمة سر للشبكة.';
        phase = 'connect';
        return;
      }
      _check(generation);
      status = 'فحص الوصول إلى فيمو على 192.168.4.1:8080…';
      _notify();
      await _probe();
      _check(generation);
      phase = 'code';
      status = 'أدخل الرمز الظاهر على شاشة الروبوت، وليس كلمة سر Wi-Fi.';
    });
  }

  /// Resume after Android Settings without another manual "continue" press.
  /// This does not open a Wi-Fi picker or prompt for permission automatically.
  Future<void> connectIfAlreadyJoined() async {
    if (_disposed || _closed || busy || phase != 'connect') return;
    await _run(() async {
      final generation = _generation;
      if (!await _tryUseConnectedNetwork()) return;
      _check(generation);
      status = 'وجدنا اتصال شبكة فيمو؛ عم نتحقق من الوصول…';
      _notify();
      await _probe();
      _check(generation);
      _resetSession();
      _pin = '';
      _id = '';
      _key = '';
      networks = [];
      connectedIp = '';
      phase = 'code';
      status = 'أدخل رمز الشاشة. بعدها نبحث تلقائياً عن شبكات البيت.';
    });
  }

  void _resetSession() {
    _authenticated = false;
    _security.dispose();
    _wire.reset();
  }

  Future<Map<String, dynamic>> _rpc(Map<String, dynamic> request) async {
    if (!_authenticated || _exchangeBusy || _disposed || _closed)
      throw const SetupLinkLost();
    final generation = _generation;
    _exchangeBusy = true;
    late Map<String, dynamic> response;
    try {
      final bytes = utf8.encode(jsonEncode(request));
      if (bytes.length >= 384) throw const FormatException('Request too large');
      final encrypted = await _exchange('nuno-setup', _security.encrypt(bytes));
      _check(generation);
      if (encrypted.length > 479) throw const FormatException('Invalid reply');
      response = asMap(jsonDecode(utf8.decode(_security.decrypt(encrypted))));
    } catch (_) {
      // AES-CTR advances for every packet. Never blindly replay a failed packet.
      _resetSession();
      throw const SetupLinkLost();
    } finally {
      _exchangeBusy = false;
    }
    if (response['ok'] != true) {
      throw AppFailure(switch (response['error']) {
        'busy' => 'انتظر انتهاء البحث أو الاتصال الجاري ثم حاول مجدداً.',
        'invalid_wifi' => 'تحقّق من اسم الشبكة وكلمة السر.',
        'not_connected' => 'الروبوت لم يتصل بالشبكة بعد.',
        'scan_changed' => 'تغيّرت نتائج البحث؛ أعد تحديث الشبكات.',
        _ => 'رفض الروبوت طلب الإعداد؛ تحقق من توافق نسختي التطبيق والروبوت.',
      });
    }
    return response;
  }

  Future<void> _authenticateSession(String pin) async {
    _check();
    final generation = _generation;
    _resetSession();
    try {
      await _security.authenticate(
        pin,
        (bytes) => _exchange('prov-session', bytes),
      );
      _check(generation);
      _authenticated = true;
      final info = await _rpc({'op': 'info'});
      _check(generation);
      if (info['protocol'] != 1 ||
          info['transport'] != 'softap' ||
          info['security'] != 1) {
        throw const AppFailure(
          'هذا الروبوت لا يشغّل بروتوكول إعداد Wi-Fi المطلوب. استخدم كود فيمو الذي يدعم إعداد Security 1.',
        );
      }
      final id = info['hardware_id']?.toString() ?? '';
      final key = info['api_key']?.toString() ?? '';
      if (!RegExp(r'^[a-f0-9]{1,16}$').hasMatch(id) ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(key)) {
        throw const FormatException('Invalid identity');
      }
      if (_id.isNotEmpty &&
          (id != _id ||
              !ProvisioningSecurity.sameBytes(
                utf8.encode(key),
                utf8.encode(_key),
              ))) {
        throw const AppFailure(
          'تغيّرت هوية الروبوت. أوقف الربط واختر جهازك من جديد.',
        );
      }
      _id = id;
      _key = key;
      final ip = info['ip']?.toString() ?? '';
      if (ip.isNotEmpty) robotBaseUri(ip);
      connectedIp = ip;
    } catch (e) {
      _resetSession();
      if (e is AppFailure) rethrow;
      throw const SetupLinkLost();
    }
  }

  Future<void> _ensureSession() async {
    _check();
    if (!_authenticated) {
      if (_pin.isEmpty || _disposed) throw const SetupLinkLost();
      await _authenticateSession(_pin);
    }
  }

  /// Only idempotent reads are retried, always after a fresh handshake if needed.
  Future<Map<String, dynamic>> _read(Map<String, dynamic> value) async {
    final generation = _generation;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        _check(generation);
        await _ensureSession();
        _check(generation);
        return await _rpc(value);
      } on SetupLinkLost {
        if (_closed || _disposed || generation != _generation || attempt == 2)
          rethrow;
        await _delay(const Duration(milliseconds: 600));
      }
    }
    throw const SetupLinkLost();
  }

  Future<void> authenticate(String pin) => _run(() async {
    final generation = _generation;
    _pin = pin.trim();
    status = 'التحقق من الرمز وإنشاء جلسة مشفّرة…';
    _notify();
    await _authenticateSession(_pin);
    _check(generation);
    phase = 'network';
    status = 'اختر شبكة البيت';
    _notify();
    // Failure to scan does not disable manual SSID entry.
    await _scanNetworks();
  });

  Future<void> refreshNetworks() => _run(_scanNetworks);
  Future<void> _scanNetworks() async {
    final generation = _generation;
    await _ensureSession();
    final found = await _scanner.scan(
      cancelled: () =>
          _disposed ||
          _closed ||
          generation != _generation ||
          phase != 'network',
      onAttempt: (attempt) {
        status = attempt == 1
            ? 'البحث تلقائياً عن شبكات البيت 2.4 GHz…'
            : 'إعادة البحث تلقائياً؛ المحاولة السابقة لم تعطِ شبكات…';
        _notify();
      },
    );
    _check(generation);
    networks = found;
    status = found.isEmpty
        ? 'لم يعثر الروبوت على شبكات. قرّبه من الراوتر أو أدخل اسم الشبكة يدوياً.'
        : 'ظهرت ${found.length} شبكة. اختر شبكة البيت وأدخل كلمة السر.';
    _notify();
  }

  Future<PairedRobot?> join(
    String ssid,
    String password, {
    bool keepNetwork = false,
  }) async {
    PairedRobot? result;
    await _run(
      () => _withinDeadline(joinTimeout, () async {
        final generation = _generation;
        final requestId = newUuid();
        if (!keepNetwork &&
            (ssid.isEmpty ||
                utf8.encode(ssid).length > 32 ||
                utf8.encode(password).length > 63 ||
                (password.isNotEmpty && utf8.encode(password).length < 8))) {
          throw const AppFailure(
            'اسم الشبكة مطلوب؛ كلمة السر من 8 إلى 63 بايت، أو فارغة للشبكة المفتوحة.',
          );
        }
        final request = {
          'op': 'wifi',
          'request_id': requestId,
          'ssid_b64': base64Encode(utf8.encode(ssid)),
          'pass_b64': base64Encode(utf8.encode(password)),
        };
        var accepted = keepNetwork;
        if (!keepNetwork) {
          try {
            await _ensureSession();
            await _rpc(request);
            accepted = true;
          } on SetupLinkLost {
            // The robot may already be joining. Resolve this same request_id via
            // status before deciding whether a write needs to be sent again.
            await _recoverRoute(generation);
          }
        }
        status =
            'فيمو يتصل بالبيت… ابقَ على شبكة فيمو حتى يطلب منك التطبيق الانتقال.';
        _notify();
        while (true) {
          await _wait(const Duration(seconds: 1), generation);
          try {
            await _ensureSession();
            final value = await _rpc({'op': 'status'});
            _check(generation);
            if (!keepNetwork && value['request_id'] != requestId) {
              if (accepted) {
                throw const AppFailure(
                  'لم يؤكد الروبوت محاولة الشبكة المطلوبة. أعد المحاولة.',
                );
              }
              // A successful, authenticated status response proves the first
              // request was not accepted. Reuse its idempotency ID exactly.
              await _rpc(request);
              accepted = true;
              continue;
            }
            accepted = true;
            if (value['state'] == 'wifi_failed') {
              throw const AppFailure(
                'فشل الاتصال. تحقق من كلمة السر و2.4 GHz. إعدادات الشبكة السابقة لم تُحذف.',
              );
            }
            if (value['state'] == 'storage_failed') {
              throw const AppFailure(
                'تعذّر حفظ الشبكة على الروبوت. لم نعتمد الشبكة الجديدة.',
              );
            }
            if (value['connected'] == true) {
              final host = value['ip']?.toString() ?? '';
              robotBaseUri(host);
              connectedIp = host;
              result = PairedRobot(id: _id, key: _key, host: host);
              status = 'اتصل فيمو بشبكة البيت وحفظها.';
              return;
            }
          } on SetupLinkLost {
            // AP+STA channel migration may outlast three quick reads. Continue
            // this transaction, not a new Wi-Fi attempt, within one total budget.
            await _recoverRoute(generation);
          }
        }
      }),
    );
    return result;
  }

  Future<void> finish() async {
    try {
      await _withinDeadline(finishTimeout, () async {
        final generation = _generation;
        for (var attempt = 0; attempt < 3; attempt++) {
          try {
            await _ensureSession();
            await _rpc({'op': 'finish'});
            return;
          } on SetupLinkLost {
            if (attempt == 2) rethrow;
            await _recoverRoute(generation);
          }
        }
      });
    } finally {
      await close();
    }
  }

  Future<void> close() {
    if (_releasePending != null) return _releasePending!;
    _closed = true;
    ++_generation;
    _resetSession();
    _pin = '';
    return _releasePending = _releaseNetwork();
  }

  @override
  void dispose() {
    if (_disposed) return;
    unawaited(close().catchError((Object _) {}));
    _disposed = true;
    _wire.dispose();
    _security.dispose();
    _pin = '';
    super.dispose();
  }
}
