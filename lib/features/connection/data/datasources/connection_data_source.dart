import 'dart:async';
import 'dart:convert';

import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/pairing/domain/entities/setup_models.dart';
import 'package:vimo/features/pairing/data/models/paired_robot_model.dart';
import 'package:vimo/features/session/data/datasources/session_coordinator.dart';

import 'local_network_access.dart';
import 'robot_discovery.dart';
import 'robot_api.dart';

/// Owns LAN identity recovery, connection polling and persisted binding.
/// Commands run under the shared transaction in ConnectionRepositoryImpl.
class ConnectionDataSource implements SessionParticipant {
  ConnectionDataSource(
    this.session, {
    RobotDiscoveryClient? discovery,
    Future<void> Function(bool request)? ensureNetworkAccess,
  }) : _discovery = discovery ?? RobotDiscoveryClient(),
       _ensureAccess =
           ensureNetworkAccess ??
           ((request) => LocalNetworkAccess.ensure(request: request));

  final SessionCoordinator session;
  final RobotDiscoveryClient _discovery;
  final Future<void> Function(bool request) _ensureAccess;
  bool _robotPolling = false, _disposed = false;
  int _failures = 0;
  DateTime _nextRobotPoll = DateTime(2000);

  bool _current(int generation, {bool foreground = false}) =>
      !_disposed &&
      !session.isDisposed &&
      generation == session.connectionGeneration &&
      (!foreground || session.isForeground);

  @override
  Future<void> initialize() async {
    session.connection.host =
        await session.storage.read('host') ?? '192.168.4.1';
    final binding = await session.storage.readSecret('paired_device');
    if (_disposed || session.isDisposed) return;
    if (binding != null) {
      final saved = PairedRobotModel.fromJson(
        asMap(jsonDecode(binding)),
        fallbackHost: session.connection.host,
      );
      session.connection.pairedId = saved.id;
      session.connection.pairedKey = saved.key;
      session.connection.host = saved.host;
      session.robot.configure(
        session.connection.host,
        session.connection.pairedKey,
      );
    } else {
      final key = await session.storage.readSecret('device_key');
      if (_disposed || session.isDisposed) return;
      if (key != null && key.isNotEmpty)
        session.robot.configure(session.connection.host, key);
    }
    final pending = await session.storage.readSecret('pending_wifi_setup');
    if (!_disposed && !session.isDisposed)
      session.connection.hasPendingPairing = pending != null;
  }

  @override
  void tick(DateTime now) {
    if (!_disposed && now.isAfter(_nextRobotPoll)) unawaited(refreshRobot());
  }

  @override
  void invalidatePolling() => _nextRobotPoll = DateTime(2000);

  @override
  Future<void> dispose() async => _disposed = true;

  Future<void> rememberPendingPairing(PairedRobot value) async {
    final generation = session.connectionGeneration;
    await session.storage.writeSecret(
      'pending_wifi_setup',
      jsonEncode(PairedRobotModel.toJson(value)),
    );
    if (!_current(generation)) return;
    session.connection.hasPendingPairing = true;
  }

  Future<void> recoverPendingPairing() async {
    final generation = session.connectionGeneration;
    await _ensureAccess(true);
    if (!_current(generation)) return;
    final pending = await session.storage.readSecret('pending_wifi_setup');
    if (!_current(generation)) return;
    if (pending == null) {
      if (session.connection.pairedByPhone) {
        await completePairing();
        return;
      }
      throw const AppFailure(
        'لا توجد محاولة ربط محفوظة. ابدأ إعداد فيمو من جديد.',
      );
    }
    final saved = PairedRobotModel.fromJson(asMap(jsonDecode(pending)));
    final id = saved.id;
    final key = saved.key;
    if (!RegExp(r'^[a-f0-9]{1,16}$').hasMatch(id) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(key)) {
      throw const AppFailure('سجل الربط غير صالح. أعد إعداد الروبوت.');
    }
    var address = saved.host;
    if (!await _discovery.verify(
      address,
      id,
      key,
      cancelled: () => !_current(generation),
    )) {
      if (!_current(generation)) return;
      address =
          await _discovery.find(
            id,
            key,
            cancelled: () => !_current(generation),
          ) ??
          '';
    }
    if (!_current(generation)) return;
    if (address.isEmpty) {
      throw const AppFailure(
        'لم يُعثر على فيمو بعد. وصّل الهاتف بالبيت، وانتظر إغلاق نافذة الإعداد أو اكتمالها، ثم أعد المحاولة.',
      );
    }
    await rememberPairing(PairedRobot(id: id, key: key, host: address));
    if (!_current(generation + 1) ||
        session.connection.pairedId != id ||
        session.connection.pairedKey != key ||
        session.connection.host != address)
      return;
    await completePairing();
  }

  Future<void> rememberPairing(PairedRobot value) async {
    final generation = session.connectionGeneration;
    // One secure-storage record commits identity, key and address together.
    robotBaseUri(value.host);
    await session.storage.writeSecret(
      'paired_device',
      jsonEncode(PairedRobotModel.toJson(value)),
    );
    if (!_current(generation)) return;
    await session.storage.deleteSecret('pending_wifi_setup');
    if (!_current(generation)) return;
    session.invalidateConnection();
    session.connection.hasPendingPairing = false;
    session.connection.pairedId = value.id;
    session.connection.pairedKey = value.key;
    session.connection.host = value.host;
    session.robot.configure(value.host, value.key);
    session.connection.snapshot = null;
    session.connection.error = 'جارٍ الانتقال إلى شبكة البيت…';
    session.notify();
  }

  Future<bool> _syncTimeIfAllowed() async {
    try {
      await session.robot.syncTime();
      return true;
    } on RobotApiFailure catch (failure) {
      if (failure.code != 423 ||
          failure.deviceCode != 'kids_parent_exit_required')
        rethrow;
      // The authenticated read path remains usable during the parental lock.
      // A parent-authorized /v1/kids/time request can set the clock; this path
      // never unlocks KIDS or pretends the clock is ready.
      return false;
    }
  }

  Future<RobotSnapshot?> _readAndSync(
    int generation, {
    String expectedId = '',
  }) async {
    final first = await session.robot.state();
    if (!_current(generation)) return null;
    if (expectedId.isNotEmpty && first.hardwareId != expectedId) {
      throw const AppFailure('هوية الجهاز غير مطابقة للروبوت المرتبط.');
    }
    // state() validates product/protocol before any mutation, including the clock.
    final synced = await _syncTimeIfAllowed();
    if (!_current(generation)) return null;
    if (!synced) return first;
    final latest = await session.robot.state();
    if (!_current(generation)) return null;
    if (expectedId.isNotEmpty && latest.hardwareId != expectedId) {
      throw const AppFailure('هوية الجهاز غير مطابقة للروبوت المرتبط.');
    }
    return latest;
  }

  Future<void> completePairing() async {
    final generation = session.connectionGeneration;
    await _ensureAccess(true);
    if (!_current(generation)) return;
    if (!session.robot.configured)
      throw const AppFailure('اربط الروبوت أولاً من صفحة الاتصال.');
    final paired = session.connection.pairedByPhone;
    final id = session.connection.pairedId;
    final key = session.connection.pairedKey;
    // Legacy/manual bindings have a saved endpoint/key but no hardware ID.
    // Reconnect validates that endpoint; an empty ID must never enter discovery.
    if (paired &&
        !await _discovery.verify(
          session.connection.host,
          id,
          key,
          cancelled: () => !_current(generation),
        )) {
      if (!_current(generation)) return;
      final found = await _discovery.find(
        id,
        key,
        cancelled: () => !_current(generation),
      );
      if (!_current(generation)) return;
      if (found == null) {
        throw const AppFailure(
          'فيمو اتصل بالشبكة وانحفظ ربطه. وصّل الهاتف بنفس شبكة البيت ثم اضغط إعادة الاتصال.',
        );
      }
      session.connection.host = found;
      session.robot.configure(found, key);
    }
    if (!_current(generation)) return;
    final value = await _readAndSync(generation, expectedId: paired ? id : '');
    if (value == null || !_current(generation)) return;
    if (paired) {
      await session.storage.writeSecret(
        'paired_device',
        jsonEncode(
          PairedRobotModel.toJson(
            PairedRobot(id: id, key: key, host: session.connection.host),
          ),
        ),
      );
      if (!_current(generation)) return;
    }
    session.applySnapshot(value);
    _failures = 0;
    _nextRobotPoll = DateTime.now().add(const Duration(seconds: 3));
  }

  Future<void> openPairing() async {
    session.requireConnection();
    await session.robot.openSetup();
  }

  Future<void> connect(String address, String key) async {
    session.invalidateConnection();
    final generation = session.connectionGeneration;
    session.robot.configure(address, key);
    session.connection.host = session.robot.host;
    session.connection.snapshot = null;
    session.connection.error = 'جارٍ التحقق من الجهاز…';
    session.notify();
    try {
      await _ensureAccess(true);
      if (!_current(generation)) return;
      final value = await _readAndSync(generation);
      if (value == null || !_current(generation)) return;
      await session.storage.deleteSecret('paired_device');
      if (!_current(generation)) return;
      await session.storage.write('host', session.connection.host);
      if (!_current(generation)) return;
      await session.storage.writeSecret('device_key', key.trim());
      if (!_current(generation)) return;
      session.connection.pairedId = '';
      session.connection.pairedKey = '';
      session.applySnapshot(value);
      await session.saveLocal();
      if (!_current(generation)) return;
      _failures = 0;
      _nextRobotPoll = DateTime.now().add(const Duration(seconds: 3));
    } catch (e) {
      if (!_current(generation)) return;
      session.connection.error = errorText(e);
      session.notify();
      rethrow;
    }
  }

  /// Called inside the exclusive OTA operation. A new LAN address is proved
  /// with HMAC before the saved key can reach that address.
  Future<void> relocateForFirmwareUpdate() async {
    if (!session.connection.pairedByPhone) return;
    final generation = session.connectionGeneration;
    final found = await _discovery.find(
      session.connection.pairedId,
      session.connection.pairedKey,
      cancelled: () => !_current(generation),
    );
    if (found == null || !_current(generation)) return;
    session.connection.host = found;
    session.robot.configure(found, session.connection.pairedKey);
    await session.storage.writeSecret(
      'paired_device',
      jsonEncode(
        PairedRobotModel.toJson(
          PairedRobot(
            id: session.connection.pairedId,
            key: session.connection.pairedKey,
            host: found,
          ),
        ),
      ),
    );
  }

  Future<void> refreshAfterFirmwareUpdate() async {
    final generation = session.connectionGeneration;
    final value = await session.robot.state();
    if (!_current(generation)) return;
    if (session.connection.pairedId.isNotEmpty &&
        value.hardwareId != session.connection.pairedId) {
      throw const AppFailure('هوية الروبوت غير مطابقة.');
    }
    session.applySnapshot(value);
  }

  Future<void> forgetRobot() async {
    session.invalidateConnection();
    session.robot.clear();
    session.connection.snapshot = null;
    session.connection.error = '';
    session.connection.pairedId = '';
    session.connection.pairedKey = '';
    await session.storage.deleteSecret('paired_device');
    await session.storage.deleteSecret('device_key');
    await session.storage.deleteSecret('pending_wifi_setup');
    session.connection.hasPendingPairing = false;
    session.notify();
  }

  Future<void> refreshRobot({bool throwErrors = false}) async {
    if (_disposed ||
        session.isDisposed ||
        !session.robot.configured ||
        _robotPolling ||
        !session.isForeground ||
        session.busy ||
        session.isProvisioning)
      return;
    _robotPolling = true;
    final generation = session.connectionGeneration;
    bool current() => _current(generation, foreground: true);
    try {
      await _ensureAccess(false);
      if (!current()) return;
      final wasOffline = !session.connected;
      if (wasOffline && session.connection.pairedByPhone) {
        if (!await _discovery.verify(
          session.connection.host,
          session.connection.pairedId,
          session.connection.pairedKey,
          cancelled: () => !current(),
        )) {
          if (!current()) return;
          final found = await _discovery.find(
            session.connection.pairedId,
            session.connection.pairedKey,
            cancelled: () => !current(),
          );
          if (!current()) return;
          if (found == null) {
            throw const AppFailure(
              'فيمو غير متاح على شبكة الهاتف. تأكد أنه شغّال وعلى نفس شبكة البيت.',
            );
          }
          session.connection.host = found;
          session.robot.configure(found, session.connection.pairedKey);
          await session.storage.writeSecret(
            'paired_device',
            jsonEncode(
              PairedRobotModel.toJson(
                PairedRobot(
                  id: session.connection.pairedId,
                  key: session.connection.pairedKey,
                  host: found,
                ),
              ),
            ),
          );
          if (!current()) return;
        }
      }
      if (!current()) return;
      var value = await session.robot.state();
      if (!current()) return;
      if (session.connection.pairedId.isNotEmpty &&
          value.hardwareId != session.connection.pairedId) {
        throw const AppFailure('هوية الروبوت غير مطابقة.');
      }
      if (wasOffline || !value.clockReady) {
        final synced = await _syncTimeIfAllowed();
        if (!current()) return;
        if (synced) {
          value = await session.robot.state();
          if (!current()) return;
          if (session.connection.pairedId.isNotEmpty &&
              value.hardwareId != session.connection.pairedId) {
            throw const AppFailure('هوية الروبوت غير مطابقة.');
          }
        }
      }
      session.applySnapshot(value);
      _failures = 0;
      _nextRobotPoll = DateTime.now().add(const Duration(seconds: 3));
    } catch (e) {
      if (!current()) return;
      _failures = (_failures + 1).clamp(1, 5).toInt();
      session.connection.error = errorText(e);
      _nextRobotPoll = DateTime.now().add(
        Duration(seconds: (3 * _failures).clamp(3, 15).toInt()),
      );
      session.notify();
      if (throwErrors) rethrow;
    } finally {
      _robotPolling = false;
    }
  }

  Future<void> provisionNetwork(String ssid, String password) async {
    session.requireConnection();
    if (ssid.trim().isEmpty ||
        utf8.encode(ssid).length > 32 ||
        password.length > 63 ||
        (password.isNotEmpty && password.length < 8)) {
      throw const AppFailure(
        'اسم الشبكة مطلوب، وكلمة مرور Wi-Fi من 8 إلى 63 خانة.',
      );
    }
    await session.robot.setNetwork(ssid, password);
  }
}
