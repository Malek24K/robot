import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/core/utils.dart';
import 'package:vimo/features/pairing/domain/usecases/pairing_usecases.dart';
import 'package:vimo/features/pairing/presentation/manager/pairing_state.dart';
export 'package:vimo/features/pairing/presentation/manager/pairing_state.dart';

class PairingCubit extends Cubit<PairingState> {
  PairingCubit(this._useCases, {Future<void> Function(Duration)? delay})
    : _delay = delay ?? Future<void>.delayed,
      super(PairingState(link: _useCases.current)) {
    _useCases.begin();
    _subscription = _useCases.sessions.listen((link) {
      if (!_closing) emit(state.copyWith(link: link));
    });
  }
  final PairingUseCases _useCases;
  final Future<void> Function(Duration) _delay;
  late final StreamSubscription _subscription;
  bool _closing = false;

  void clearPinError() {
    if (!_closing && state.pinError.isNotEmpty)
      emit(state.copyWith(pinError: ''));
  }

  void clearSsidError() {
    if (!_closing && state.ssidError.isNotEmpty)
      emit(state.copyWith(ssidError: ''));
  }

  Future<bool?> prepare() async {
    if (_closing || state.locked) return null;
    emit(state.copyWith(prepared: true));
    unawaited(resume());
    return null;
  }

  Future<void> resume() async {
    if (_closing || state.locked || state.ready) return;
    if (state.saved) {
      await retry();
    } else if (state.prepared) {
      try {
        await _useCases.resume();
      } catch (e) {
        if (!_closing) emit(state.copyWith(error: errorText(e)));
      }
    }
  }

  Future<bool?> settings() async {
    if (_closing || state.locked) return null;
    try {
      await _useCases.settings();
      return null;
    } catch (e) {
      if (!_closing) emit(state.copyWith(error: errorText(e)));
      return false;
    }
  }

  Future<bool?> connect({bool manual = false}) async {
    if (_closing || state.locked) return null;
    emit(state.copyWith(error: '', pinError: ''));
    try {
      await _useCases.connect(manual: manual);
    } catch (e) {
      if (!_closing) emit(state.copyWith(error: errorText(e)));
      return false;
    }
    return _closing || state.link.error.isEmpty ? null : false;
  }

  Future<bool?> authenticate(String pin) async {
    if (_closing || state.locked) return null;
    if (!RegExp(r'^[0-9]{8}$').hasMatch(PairingUseCases.normalizePin(pin))) {
      emit(state.copyWith(pinError: 'أدخل رمز الشاشة كاملًا: 8 أرقام.'));
      return false;
    }
    emit(state.copyWith(pinError: '', error: ''));
    try {
      await _useCases.authenticate(pin);
      return null;
    } catch (e) {
      if (!_closing) emit(state.copyWith(error: errorText(e)));
      return false;
    }
  }

  Future<void> refreshNetworks() async {
    if (_closing || state.locked) return;
    try {
      await _useCases.refreshNetworks();
    } catch (e) {
      if (!_closing) emit(state.copyWith(error: errorText(e)));
    }
  }

  Future<bool?> join(
    String ssid,
    String password, {
    bool keepNetwork = false,
  }) async {
    if (_closing || state.locked) return null;
    if (!keepNetwork && ssid.trim().isEmpty) {
      emit(state.copyWith(ssidError: 'اختر شبكة البيت أو اكتب اسمها.'));
      return false;
    }
    emit(state.copyWith(saving: true, error: '', ssidError: '', ready: false));
    try {
      await _useCases.join(
        ssid,
        password,
        keepNetwork: keepNetwork,
        onCheckpoint: () {
          if (!_closing) emit(state.copyWith(checkpoint: true));
        },
      );
      if (_closing) return null;
      emit(state.copyWith(saved: true));
      await _delay(const Duration(seconds: 4));
      if (_closing) return null;
      final ready = await _useCases.verify();
      if (_closing) return null;
      emit(
        state.copyWith(
          ready: ready,
          error: ready
              ? ''
              : 'أعد هاتفك إلى شبكة البيت، ثم اضغط «التحقق من الاتصال».',
        ),
      );
      return ready ? true : null;
    } catch (e) {
      if (!_closing) emit(state.copyWith(error: errorText(e)));
      return false;
    } finally {
      if (!_closing) emit(state.copyWith(saving: false));
    }
  }

  Future<bool?> retry({bool recover = false}) async {
    if (_closing || state.locked) return null;
    emit(state.copyWith(saving: true, error: ''));
    try {
      final ready = await _useCases.verify(recover: recover);
      if (_closing) return null;
      emit(
        state.copyWith(
          ready: ready,
          saved: state.saved || ready,
          error: ready
              ? ''
              : 'لم نتأكد من اتصال فيمو بعد. تأكد أن الهاتف على شبكة البيت.',
        ),
      );
      return ready;
    } catch (e) {
      if (!_closing) emit(state.copyWith(error: errorText(e)));
      return false;
    } finally {
      if (!_closing) {
        if (!state.saved) _useCases.pauseDevicePolling(true);
        emit(state.copyWith(saving: false));
      }
    }
  }

  @override
  Future<void> close() async {
    _closing = true;
    final cleanup = _useCases.dispose();
    await _subscription.cancel();
    await cleanup;
    return super.close();
  }
}
