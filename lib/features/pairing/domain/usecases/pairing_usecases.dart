import 'package:vimo/core/utils.dart';
import 'package:vimo/features/pairing/domain/entities/pairing_session.dart';
import 'package:vimo/features/connection/domain/repositories/connection_repository.dart';
import 'package:vimo/features/pairing/domain/repositories/pairing_repository.dart';

class PairingUseCases {
  PairingUseCases(this.repository, this.app);
  final PairingRepository repository;
  final ConnectionRepository app;
  bool _disposed = false;
  Future<void>? _cleanup;

  void _checkOpen() {
    if (_disposed) throw const AppFailure('تم إغلاق إعداد فيمو.');
  }

  Future<void> _active(Future<void> Function() operation) async {
    _checkOpen();
    await operation();
    _checkOpen();
  }

  void begin() {
    _checkOpen();
    app.setProvisioning(true, notify: false);
  }

  void pauseDevicePolling(bool value) {
    if (!_disposed) app.setProvisioning(value);
  }

  PairingSession get current => repository.current;
  Stream<PairingSession> get sessions => repository.sessions;
  bool get connected => app.current.connected;

  Future<void> connect({bool manual = false}) =>
      _active(() => repository.connect(manual: manual));
  Future<void> resume() => _active(repository.connectIfAlreadyJoined);
  Future<void> settings() => _active(repository.openPhoneSettings);
  Future<void> refreshNetworks() => _active(repository.refreshNetworks);

  static String normalizePin(String text) => String.fromCharCodes(
    text.trim().runes.map((r) {
      if (r >= 0x660 && r <= 0x669) return r - 0x660 + 48;
      if (r >= 0x6f0 && r <= 0x6f9) return r - 0x6f0 + 48;
      return r;
    }),
  );

  Future<void> authenticate(String pin) async {
    _checkOpen();
    final value = normalizePin(pin);
    if (!RegExp(r'^[0-9]{8}$').hasMatch(value)) {
      throw const AppFailure('أدخل رمز الشاشة كاملًا: 8 أرقام.');
    }
    await repository.authenticate(value);
    _checkOpen();
    if (repository.current.phase != PairingPhase.network) {
      throw AppFailure(
        repository.current.error.isEmpty
            ? 'تعذّر تأكيد رمز شاشة فيمو. حاول مجددًا.'
            : repository.current.error,
      );
    }
  }

  Future<void> join(
    String ssid,
    String password, {
    bool keepNetwork = false,
    required void Function() onCheckpoint,
  }) async {
    _checkOpen();
    if (!keepNetwork && ssid.trim().isEmpty) {
      throw const AppFailure('اختر شبكة البيت أو اكتب اسمها.');
    }
    final identity = repository.identity;
    if (identity == null)
      throw const AppFailure('أعد التحقق من رمز شاشة فيمو أولًا.');
    // Persist identity only. Wi-Fi credentials stay in this request's stack.
    await app.rememberPendingPairing(identity);
    _checkOpen();
    onCheckpoint();
    final paired = await repository.join(
      ssid,
      password,
      keepNetwork: keepNetwork,
    );
    _checkOpen();
    if (paired == null) {
      throw AppFailure(
        repository.current.error.isEmpty
            ? 'لم يكتمل اتصال فيمو بالشبكة.'
            : repository.current.error,
      );
    }
    await app.rememberPairing(paired);
    _checkOpen();
    try {
      await repository.finish();
    } catch (_) {
      /* device has a grace period */
    }
    _checkOpen();
    app.setProvisioning(false);
  }

  Future<bool> verify({bool recover = false}) async {
    _checkOpen();
    await repository.release();
    _checkOpen();
    app.setProvisioning(false);
    if (recover) {
      await app.recoverPendingPairing();
    } else {
      await app.completePairing();
    }
    _checkOpen();
    // A canceled discovery can return without a new snapshot. Never infer success.
    return app.current.connected;
  }

  Future<void> dispose() {
    if (_cleanup != null) return _cleanup!;
    _disposed = true;
    return _cleanup = _dispose();
  }

  Future<void> _dispose() async {
    try {
      // Keep normal device polling paused until Android has released its setup
      // network; otherwise the first LAN request still uses the SoftAP route.
      await repository.dispose();
    } finally {
      app.setProvisioning(false, notify: false);
    }
  }
}
