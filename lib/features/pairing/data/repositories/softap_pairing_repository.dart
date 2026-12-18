import 'dart:async';

import 'package:vimo/features/pairing/domain/entities/pairing_session.dart';
import 'package:vimo/features/pairing/domain/entities/setup_models.dart';
import 'package:vimo/features/pairing/domain/repositories/pairing_repository.dart';
import 'package:vimo/features/pairing/data/datasources/softap_setup.dart';
import 'package:vimo/features/pairing/data/datasources/wifi_setup_access.dart';

/// Adapts the existing cryptographic setup transport without changing its wire flow.
class SoftApPairingRepository implements PairingRepository {
  SoftApPairingRepository({SoftApSetup? setup})
    : _setup = setup ?? SoftApSetup() {
    _setup.addListener(_publish);
  }

  final SoftApSetup _setup;
  final _changes = StreamController<PairingSession>.broadcast(sync: true);
  bool _disposed = false;

  @override
  PairingSession get current => PairingSession(
    phase: switch (_setup.phase) {
      'code' => PairingPhase.code,
      'network' => PairingPhase.network,
      _ => PairingPhase.connect,
    },
    busy: _setup.busy,
    error: _setup.error,
    status: _setup.status,
    connectedIp: _setup.connectedIp,
    networks: _setup.networks,
  );

  @override
  Stream<PairingSession> get sessions => _changes.stream;
  @override
  PairedRobot? get identity => _setup.identity;

  void _publish() {
    if (!_disposed) _changes.add(current);
  }

  @override
  Future<void> connect({bool manual = false}) => _setup.connect(manual: manual);
  @override
  Future<void> connectIfAlreadyJoined() => _setup.connectIfAlreadyJoined();
  @override
  Future<void> authenticate(String pin) => _setup.authenticate(pin);
  @override
  Future<void> refreshNetworks() => _setup.refreshNetworks();
  @override
  Future<PairedRobot?> join(
    String ssid,
    String password, {
    bool keepNetwork = false,
  }) => _setup.join(ssid, password, keepNetwork: keepNetwork);
  @override
  Future<void> openPhoneSettings() => WifiSetupAccess.openSettings();
  @override
  Future<void> finish() => _setup.finish();
  @override
  Future<void> release() => _setup.close();
  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _setup.removeListener(_publish);
    try {
      await _setup.close();
    } finally {
      _setup.dispose();
      await _changes.close();
    }
  }
}
