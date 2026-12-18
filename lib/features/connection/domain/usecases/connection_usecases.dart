import 'package:vimo/features/connection/domain/repositories/connection_repository.dart';
import 'package:vimo/features/pairing/domain/entities/setup_models.dart';

class ConnectionUseCases {
  const ConnectionUseCases(this.repository);
  final ConnectionRepository repository;
  Future<void> rememberPendingPairing(PairedRobot value) =>
      repository.rememberPendingPairing(value);
  Future<void> rememberPairing(PairedRobot value) =>
      repository.rememberPairing(value);
  Future<void> recoverPendingPairing() => repository.recoverPendingPairing();
  Future<void> completePairing() => repository.completePairing();
  Future<void> openPairing() => repository.openPairing();
  Future<void> connect(String address, String key) =>
      repository.connect(address, key);
  Future<void> forgetRobot() => repository.forgetRobot();
  Future<void> relocateForFirmwareUpdate() =>
      repository.relocateForFirmwareUpdate();
  Future<void> refreshAfterFirmwareUpdate() =>
      repository.refreshAfterFirmwareUpdate();
  Future<void> refreshRobot({bool throwErrors = false}) =>
      repository.refreshRobot(throwErrors: throwErrors);
  Future<void> provisionNetwork(String ssid, String password) =>
      repository.provisionNetwork(ssid, password);
}
