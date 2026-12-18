import 'package:vimo/features/pairing/domain/entities/pairing_session.dart';
import 'package:vimo/features/pairing/domain/entities/setup_models.dart';

typedef PairingRepositoryFactory = PairingRepository Function();

/// A route-scoped secure provisioning session, independent of Flutter widgets.
abstract interface class PairingRepository {
  PairingSession get current;
  Stream<PairingSession> get sessions;
  PairedRobot? get identity;
  Future<void> connect({bool manual = false});
  Future<void> connectIfAlreadyJoined();
  Future<void> authenticate(String pin);
  Future<void> refreshNetworks();
  Future<PairedRobot?> join(
    String ssid,
    String password, {
    bool keepNetwork = false,
  });
  Future<void> openPhoneSettings();
  Future<void> finish();
  Future<void> release();
  Future<void> dispose();
}
