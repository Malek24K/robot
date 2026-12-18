import 'package:vimo/features/connection/domain/repositories/connection_repository.dart';
import 'package:vimo/features/pairing/domain/entities/setup_models.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/features/session/data/datasources/session_coordinator.dart';
import '../datasources/connection_data_source.dart';

final class ConnectionRepositoryImpl implements ConnectionRepository {
  const ConnectionRepositoryImpl(this.session, this.source);
  final SessionCoordinator session;
  final ConnectionDataSource source;
  @override
  AppSession get current => session.current;
  @override
  void setProvisioning(bool value, {bool notify = true}) =>
      session.setProvisioning(value, notify: notify);
  @override
  Future<void> rememberPendingPairing(PairedRobot value) =>
      session.runExclusive(() => source.rememberPendingPairing(value));
  @override
  Future<void> rememberPairing(PairedRobot value) =>
      session.runExclusive(() => source.rememberPairing(value));
  @override
  Future<void> recoverPendingPairing() =>
      session.runExclusive(() => source.recoverPendingPairing());
  @override
  Future<void> completePairing() =>
      session.runExclusive(() => source.completePairing());
  @override
  Future<void> openPairing() =>
      session.runExclusive(() => source.openPairing());
  @override
  Future<void> connect(String address, String key) =>
      session.runExclusive(() => source.connect(address, key));
  @override
  Future<void> forgetRobot() =>
      session.runExclusive(() => source.forgetRobot());
  @override
  Future<void> relocateForFirmwareUpdate() =>
      session.runExclusive(() => source.relocateForFirmwareUpdate());
  @override
  Future<void> refreshAfterFirmwareUpdate() =>
      session.runExclusive(() => source.refreshAfterFirmwareUpdate());
  @override
  Future<void> provisionNetwork(String ssid, String password) =>
      session.runExclusive(() => source.provisionNetwork(ssid, password));
  @override
  Future<void> refreshRobot({bool throwErrors = false}) =>
      source.refreshRobot(throwErrors: throwErrors);
}
