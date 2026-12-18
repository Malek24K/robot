import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/connection/domain/usecases/connection_usecases.dart';

class ConnectionFlowState {
  const ConnectionFlowState({
    this.working = false,
    this.error = '',
    this.message = '',
    this.revision = 0,
  });
  final bool working;
  final String error, message;
  final int revision;
}

class ConnectionCubit extends Cubit<ConnectionFlowState> {
  ConnectionCubit(this._useCases) : super(const ConnectionFlowState());
  final ConnectionUseCases _useCases;

  Future<bool?> _run(Future<void> Function() action, String message) async {
    if (isClosed || state.working) return null;
    emit(ConnectionFlowState(working: true, revision: state.revision));
    try {
      await action();
      if (isClosed) return null;
      emit(ConnectionFlowState(message: message, revision: state.revision + 1));
      return true;
    } catch (error) {
      if (!isClosed)
        emit(
          ConnectionFlowState(
            error: errorText(error),
            revision: state.revision + 1,
          ),
        );
      return false;
    }
  }

  Future<bool?> preparePairing() => _run(() async {
    if (_useCases.repository.current.connected) await _useCases.openPairing();
  }, '');
  Future<bool?> reconnect() => _run(() async {
    await _useCases.completePairing();
    if (!_useCases.repository.current.connected)
      throw const AppFailure('لم يتم تأكيد الاتصال بفيمو بعد.');
  }, 'فيمو متصل وجاهز.');
  Future<bool?> recover() => _run(() async {
    await _useCases.recoverPendingPairing();
    if (!_useCases.repository.current.connected)
      throw const AppFailure('لم يتم تأكيد استعادة الربط بعد.');
  }, 'تم استعادة الربط عبر شبكة البيت.');
  Future<bool?> forget() =>
      _run(_useCases.forgetRobot, 'تم نسيان الروبوت على هذا الهاتف.');
  Future<bool?> connect(String host, String key) =>
      _run(() => _useCases.connect(host.trim(), key.trim()), 'تم الاتصال.');
}
