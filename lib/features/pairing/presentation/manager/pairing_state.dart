import 'package:vimo/features/pairing/domain/entities/pairing_session.dart';

class PairingState {
  PairingState({
    PairingSession? link,
    this.prepared = false,
    this.saving = false,
    this.saved = false,
    this.ready = false,
    this.checkpoint = false,
    this.error = '',
    this.pinError = '',
    this.ssidError = '',
  }) : link = link ?? PairingSession();
  final PairingSession link;
  final bool prepared, saving, saved, ready, checkpoint;
  final String error, pinError, ssidError;
  bool get locked => saving || link.busy;
  int get step => saved
      ? 4
      : switch (link.phase) {
          PairingPhase.network => 3,
          PairingPhase.code => 2,
          _ => prepared ? 1 : 0,
        };
  PairingState copyWith({
    PairingSession? link,
    bool? prepared,
    bool? saving,
    bool? saved,
    bool? ready,
    bool? checkpoint,
    String? error,
    String? pinError,
    String? ssidError,
  }) => PairingState(
    link: link ?? this.link,
    prepared: prepared ?? this.prepared,
    saving: saving ?? this.saving,
    saved: saved ?? this.saved,
    ready: ready ?? this.ready,
    checkpoint: checkpoint ?? this.checkpoint,
    error: error ?? this.error,
    pinError: pinError ?? this.pinError,
    ssidError: ssidError ?? this.ssidError,
  );
}
