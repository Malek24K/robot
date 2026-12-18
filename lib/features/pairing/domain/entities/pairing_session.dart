import 'package:vimo/features/pairing/domain/entities/setup_models.dart';

enum PairingPhase { connect, code, network }

/// Immutable setup information. Credentials are deliberately absent from UI state.
class PairingSession {
  PairingSession({
    this.phase = PairingPhase.connect,
    this.busy = false,
    this.error = '',
    this.status = '',
    this.connectedIp = '',
    List<SetupNetwork> networks = const [],
  }) : networks = List.unmodifiable(networks);

  final PairingPhase phase;
  final bool busy;
  final String error, status, connectedIp;
  final List<SetupNetwork> networks;
}
