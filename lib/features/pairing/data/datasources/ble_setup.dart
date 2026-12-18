import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/pairing/data/datasources/provisioning_security.dart';

class PairedRobot {
  const PairedRobot({required this.id, required this.key, required this.host});
  final String id, key, host;
  Map<String, String> toJson() => {'id': id, 'key': key, 'host': host};
}

class SetupNetwork {
  const SetupNetwork(this.ssid, this.rssi, this.open);
  final String ssid;
  final int rssi;
  final bool open;
}

class BleSetup extends ChangeNotifier {
  final _ble = FlutterReactiveBle();
  final _security = ProvisioningSecurity();
  static final service = Uuid.parse('6e750000-6e6f-4e55-9a6e-6f6e6f000013');
  static final session = Uuid.parse('6e75ff51-6e6f-4e55-9a6e-6f6e6f000013');
  static final control = Uuid.parse('6e75ff52-6e6f-4e55-9a6e-6f6e6f000013');
  static const _permissions = MethodChannel('nuno/bluetooth');
  StreamSubscription<DiscoveredDevice>? _scan;
  StreamSubscription<ConnectionStateUpdate>? _connection;
  Timer? _scanTimer;
  String _device = '', _id = '', _key = '';
  bool _disposed = false, _authenticated = false, _exchangeBusy = false;
  int _generation = 0;
  bool busy = false, scanning = false;
  String phase = 'devices', status = '', error = '', connectedIp = '';
  final Map<String, DiscoveredDevice> devices = {};
  List<SetupNetwork> networks = [];
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (busy || _disposed) return;
    busy = true;
    error = '';
    _notify();
    try {
      await action();
    } catch (e) {
      if (!_disposed)
        error = e is AppFailure
            ? e.message
            : 'تعذّر الربط. قرّب الهاتف، وتأكد من الرمز والأذونات ثم أعد المحاولة.';
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> scan() => _run(() async {
    await disconnect();
    devices.clear();
    phase = 'devices';
    status = 'البحث عن نونو القريب…';
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      throw const AppFailure('الربط بالبلوتوث متاح على Android وiOS.');
    }
    if (defaultTargetPlatform == TargetPlatform.android &&
        await _permissions.invokeMethod<bool>('ensure') != true) {
      throw const AppFailure(
        'اسمح بالوصول إلى الأجهزة القريبة. على Android القديم يلزم أيضاً إذن الموقع وتشغيله.',
      );
    }
    await _ble.initialize();
    if (_ble.status != BleStatus.ready) {
      try {
        await _ble.statusStream
            .firstWhere((s) => s == BleStatus.ready)
            .timeout(const Duration(seconds: 12));
      } on TimeoutException {
        throw const AppFailure(
          'شغّل بلوتوث الهاتف وامنح الإذن للتطبيق، ثم أعد البحث.',
        );
      }
    }
    if (_disposed) return;
    scanning = true;
    _scan = _ble
        .scanForDevices(withServices: [service], scanMode: ScanMode.lowLatency)
        .listen(
          (device) {
            devices[device.id] = device;
            _notify();
          },
          onError: (Object _) {
            error =
                'تعذّر البحث. راجع إذن البلوتوث والموقع على الأجهزة القديمة.';
            unawaited(stopScan());
          },
        );
    _scanTimer = Timer(const Duration(seconds: 15), () {
      unawaited(stopScan());
    });
    _notify();
  });
  Future<void> stopScan() async {
    _scanTimer?.cancel();
    _scanTimer = null;
    final subscription = _scan;
    _scan = null;
    await subscription?.cancel();
    scanning = false;
    _notify();
  }

  Future<void> select(DiscoveredDevice device) => _run(() async {
    await stopScan();
    await disconnect();
    _device = device.id;
    status = 'الاتصال بـ ${device.name}…';
    _notify();
    final connected = Completer<void>();
    final generation = _generation;
    _connection = _ble
        .connectToDevice(
          id: device.id,
          connectionTimeout: const Duration(seconds: 15),
          servicesWithCharacteristicsToDiscover: {
            service: [session, control],
          },
        )
        .listen(
          (update) {
            if (generation != _generation || _disposed) return;
            if (update.connectionState == DeviceConnectionState.connected &&
                !connected.isCompleted)
              connected.complete();
            if (update.connectionState == DeviceConnectionState.disconnected) {
              _authenticated = false;
              _security.dispose();
              if (!connected.isCompleted)
                connected.completeError(
                  const AppFailure('تعذّر الاتصال بنونو.'),
                );
              else {
                phase = 'devices';
                error = 'انقطع اتصال البلوتوث. أعد البحث والربط.';
                _notify();
              }
            }
          },
          onError: (Object e) {
            if (generation != _generation || _disposed) return;
            if (!connected.isCompleted) connected.completeError(e);
            _authenticated = false;
            _security.dispose();
            phase = 'devices';
            _notify();
          },
        );
    try {
      await connected.future.timeout(const Duration(seconds: 18));
      // Security packets and Wi-Fi requests need >20 payload bytes. No unsafe chunking.
      final mtu = await _ble.requestMtu(deviceId: _device, mtu: 512);
      if (mtu < 185)
        throw const AppFailure(
          'الهاتف تفاوض على حجم اتصال صغير. أعد تشغيل البلوتوث وحاول مجدداً.',
        );
      if (generation != _generation || _disposed) return;
      phase = 'code';
      status = 'أدخل الرمز الظاهر على شاشة نونو';
    } catch (_) {
      await disconnect();
      rethrow;
    }
  });
  Future<List<int>> _exchange(Uuid characteristic, List<int> bytes) async {
    final c = QualifiedCharacteristic(
      serviceId: service,
      characteristicId: characteristic,
      deviceId: _device,
    );
    await _ble
        .writeCharacteristicWithResponse(c, value: bytes)
        .timeout(const Duration(seconds: 8));
    return _ble.readCharacteristic(c).timeout(const Duration(seconds: 8));
  }

  Future<Map<String, dynamic>> _rpc(Map<String, dynamic> request) async {
    if (!_authenticated || _exchangeBusy)
      throw const AppFailure('أعد الربط بنونو.');
    _exchangeBusy = true;
    late Map<String, dynamic> response;
    try {
      final bytes = utf8.encode(jsonEncode(request));
      if (bytes.length > 180)
        throw const AppFailure('بيانات الشبكة طويلة جداً لهذا الاتصال.');
      final encrypted = await _exchange(control, _security.encrypt(bytes));
      if (encrypted.isEmpty || encrypted.length > 479)
        throw const FormatException('Invalid response');
      response = asMap(jsonDecode(utf8.decode(_security.decrypt(encrypted))));
    } catch (_) {
      await disconnect();
      rethrow;
    } finally {
      _exchangeBusy = false;
    }
    if (response['ok'] != true)
      throw AppFailure(switch (response['error']) {
        'busy' => 'انتظر انتهاء البحث أو الاتصال الجاري ثم حاول مجدداً.',
        'invalid_wifi' => 'تحقّق من اسم الشبكة وكلمة السر.',
        'not_connected' => 'نونو لم يتصل بالشبكة بعد.',
        _ => 'تعذّر تنفيذ طلب الإعداد. أعد المحاولة.',
      });
    return response;
  }

  Future<void> authenticate(String pin) => _run(() async {
    status = 'التحقق من رمز الربط…';
    _notify();
    try {
      await _security.authenticate(
        pin.trim(),
        (bytes) => _exchange(session, bytes),
      );
      _authenticated = true;
      final info = await _rpc({'op': 'info'});
      if (info['protocol'] != 1)
        throw const AppFailure('نسخة الربط غير متوافقة. حدّث كود الروبوت.');
      _id = info['hardware_id']?.toString() ?? '';
      _key = info['api_key']?.toString() ?? '';
      if (!RegExp(r'^[a-f0-9]{1,16}$').hasMatch(_id) ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(_key)) {
        throw const FormatException('Invalid robot identity');
      }
      connectedIp = info['ip']?.toString() ?? '';
      phase = 'network';
      status = 'اختَر شبكة البيت';
      _notify();
    } catch (_) {
      await disconnect();
      rethrow;
    }
    // A scan failure still leaves authenticated manual SSID entry available.
    await _scanNetworks();
  });
  Future<void> refreshNetworks() => _run(_scanNetworks);
  Future<void> _scanNetworks() async {
    status = 'البحث عن شبكات 2.4GHz…';
    networks = [];
    _notify();
    await _rpc({'op': 'scan'});
    var count = 0;
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final value = await _rpc({'op': 'scan_status'});
      if (value['running'] != true) {
        if (value['failed'] == true)
          throw const AppFailure(
            'تعذّر البحث عن الشبكات. جرّب التحديث أو أدخل اسم الشبكة يدوياً.',
          );
        count = asInt(value['count']).clamp(0, 30).toInt();
        break;
      }
      if (i == 39)
        throw const AppFailure('البحث أخذ وقتاً طويلاً. حاول مجدداً.');
    }
    final rows = <String, SetupNetwork>{};
    for (var i = 0; i < count; i++) {
      final value = await _rpc({'op': 'scan_item', 'index': i});
      final ssid = value['ssid']?.toString() ?? '';
      if (ssid.isEmpty) continue;
      final n = SetupNetwork(ssid, asInt(value['rssi']), value['open'] == true);
      if (!rows.containsKey(ssid) || rows[ssid]!.rssi < n.rssi) rows[ssid] = n;
    }
    networks = rows.values.toList()..sort((a, b) => b.rssi.compareTo(a.rssi));
    status = 'اختَر شبكة البيت وأدخل كلمة السر مرة واحدة';
    _notify();
  }

  Future<PairedRobot?> join(
    String ssid,
    String password, {
    bool keepNetwork = false,
  }) async {
    PairedRobot? result;
    await _run(() async {
      if (!keepNetwork) {
        if (ssid.isEmpty ||
            utf8.encode(ssid).length > 32 ||
            utf8.encode(password).length > 63 ||
            (password.isNotEmpty && utf8.encode(password).length < 8)) {
          throw const AppFailure(
            'اسم الشبكة مطلوب؛ كلمة السر من 8 إلى 63 بايت، أو فارغة للشبكة المفتوحة.',
          );
        }
        await _rpc({
          'op': 'wifi',
          'ssid_b64': base64Encode(utf8.encode(ssid)),
          'pass_b64': base64Encode(utf8.encode(password)),
        });
      }
      status = 'نونو عم يتصل بشبكة البيت…';
      _notify();
      for (var i = 0; i < 45; i++) {
        await Future<void>.delayed(const Duration(seconds: 1));
        final value = await _rpc({'op': 'status'});
        if (value['state'] == 'wifi_failed')
          throw const AppFailure(
            'تعذّر الاتصال. راجع كلمة السر وقوة الإشارة؛ الشبكة السابقة لم تُحذف.',
          );
        if (value['state'] == 'storage_failed')
          throw const AppFailure('تعذّر حفظ الشبكة على نونو.');
        if (value['connected'] == true) {
          final host = value['ip']?.toString() ?? '';
          robotBaseUri(host);
          connectedIp = host;
          result = PairedRobot(id: _id, key: _key, host: host);
          status = 'اتصل نونو بالشبكة';
          return;
        }
      }
      throw const AppFailure('انتهت مهلة الاتصال. أعد المحاولة.');
    });
    return result;
  }

  Future<void> finish() async {
    try {
      if (_authenticated) await _rpc({'op': 'finish'});
    } finally {
      await disconnect();
    }
  }

  Future<void> disconnect() async {
    _generation++;
    _authenticated = false;
    _security.dispose();
    final connection = _connection;
    _connection = null;
    await connection?.cancel();
    _device = '';
    _id = '';
    _key = '';
    connectedIp = '';
    phase = 'devices';
  }

  Future<void> close() async {
    await stopScan();
    // Do not race an in-flight CTR request. Disconnecting is always safe; firmware
    // times out and restores an unfinished candidate without exposing credentials.
    await disconnect();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(close());
    super.dispose();
  }
}
