import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/features/pairing/domain/entities/setup_models.dart';

abstract interface class ConnectionRepository {
  AppSession get current;
  void setProvisioning(bool value, {bool notify = true});
  Future<void> rememberPendingPairing(PairedRobot value);
  Future<void> rememberPairing(PairedRobot value);
  Future<void> recoverPendingPairing();
  Future<void> completePairing();
  Future<void> openPairing();
  Future<void> connect(String address, String key);
  Future<void> forgetRobot();
  Future<void> relocateForFirmwareUpdate();
  Future<void> refreshAfterFirmwareUpdate();
  Future<void> refreshRobot({bool throwErrors = false});
  Future<void> provisionNetwork(String ssid, String password);
}
