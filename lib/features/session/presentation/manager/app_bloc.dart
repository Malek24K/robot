import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/core/presentation/action_runner.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/pairing/domain/entities/setup_models.dart';
import 'package:vimo/features/session/domain/usecases/app_usecases.dart';
import 'package:vimo/features/session/presentation/manager/app_state.dart';
export 'package:vimo/features/session/presentation/manager/app_state.dart';

sealed class AppEvent {
  const AppEvent();
}

final class AppSessionChanged extends AppEvent {
  const AppSessionChanged(this.session);
  final AppSession session;
}

final class AppCommandRequested extends AppEvent {
  const AppCommandRequested(this.name, this.execute, this.completion);
  final String name;
  final Future<Object?> Function() execute;
  final Completer<Object?> completion;
}

/// Application command bus. Use-case results become immutable repository
/// snapshots; screen selectors rebuild only the values their UI actually uses.
class AppBloc extends Bloc<AppEvent, AppState> implements ActionRunner {
  AppBloc(this.useCases) : super(AppState(useCases.repository.current)) {
    on<AppSessionChanged>((event, emit) => emit(AppState(event.session)));
    on<AppCommandRequested>(_execute);
    _subscription = useCases.repository.sessions.listen((session) {
      if (!isClosed) add(AppSessionChanged(session));
    });
  }
  final AppUseCases useCases;
  late final StreamSubscription<AppSession> _subscription;
  Completer<Object?>? _inFlight;
  bool _starting = false;

  Future<void> initialize() async {
    if (_starting || isClosed) return;
    _starting = true;
    await useCases.repository.initialize();
  }

  Future<void> _execute(
    AppCommandRequested event,
    Emitter<AppState> emit,
  ) async {
    try {
      final result = await event.execute();
      if (!event.completion.isCompleted) event.completion.complete(result);
    } catch (error, stack) {
      if (!event.completion.isCompleted)
        event.completion.completeError(error, stack);
    } finally {
      if (identical(_inFlight, event.completion)) _inFlight = null;
      if (!emit.isDone) emit(AppState(useCases.repository.current));
    }
  }

  Future<T> _command<T>(String name, Future<T> Function() action) async {
    if (isClosed) throw const AppFailure('تم إغلاق التطبيق.');
    if (_inFlight != null || busy)
      throw const AppFailure('هناك عملية قيد التنفيذ.');
    final done = Completer<Object?>();
    _inFlight = done;
    add(AppCommandRequested(name, () async => await action(), done));
    return (await done.future) as T;
  }

  /// UI feedback adapter only: commands themselves own their exclusive state.
  @override
  Future<String?> perform(Future<void> Function() action) async {
    try {
      await action();
      return null;
    } catch (error) {
      return errorText(error);
    }
  }

  void setForeground(bool value) => useCases.repository.setForeground(value);
  void setProvisioning(bool value, {bool notify = true}) =>
      useCases.repository.setProvisioning(value, notify: notify);
  AppSession get session => state.session;
  bool get loading => state.session.loading;
  bool get busy => state.session.busy;
  bool get connected => state.session.connected;
  bool get robotConfigured => state.session.robotConfigured;
  bool get pairedByPhone => state.session.pairedByPhone;
  bool get hasPendingPairing => state.session.hasPendingPairing;
  bool get profileDirty => state.session.profileDirty;
  bool get routinesDirty => state.session.routinesDirty;
  bool get cloudConfigured => state.session.cloudConfigured;
  bool get cloudSignedIn => state.session.cloudSignedIn;
  bool get cloudPreconfigured => state.session.cloudPreconfigured;
  String get host => state.session.host;
  String get connectionError => state.session.connectionError;
  String get cloudError => state.session.cloudError;
  String get startupError => state.session.startupError;
  String get cloudUrl => state.session.cloudUrl;
  String get cloudPublicKey => state.session.cloudPublicKey;
  String get cloudEmail => state.session.cloudEmail;
  String get cloudUserId => state.session.cloudUserId;
  String get greeting => state.session.greeting;
  String get friendCode => state.session.friendCode;
  RobotProfile get profile => state.session.profile;
  List<Routine> get routines => state.session.routines;
  RobotSnapshot? get snapshot => state.session.snapshot;
  FocusState get focus => state.session.focus;
  int get remainingSeconds => state.session.remainingSeconds;
  Map<String, dynamic> get dashboard => state.session.dashboard;
  Map<String, dynamic> get couple => state.session.couple;
  List<Map<String, dynamic>> get friends => state.session.friends;
  List<Map<String, dynamic>> get messages => state.session.messages;
  List<Map<String, dynamic>> get blocks => state.session.blocks;
  Future<void> rememberPendingPairing(PairedRobot value) => _command(
    'rememberPendingPairing',
    () => useCases.connection.rememberPendingPairing(value),
  );
  Future<void> rememberPairing(PairedRobot value) => _command(
    'rememberPairing',
    () => useCases.connection.rememberPairing(value),
  );
  Future<void> recoverPendingPairing() => _command(
    'recoverPendingPairing',
    () => useCases.connection.recoverPendingPairing(),
  );
  Future<void> completePairing() =>
      _command('completePairing', () => useCases.connection.completePairing());
  Future<void> openPairing() =>
      _command('openPairing', () => useCases.connection.openPairing());
  Future<void> connect(String address, String key) =>
      _command('connect', () => useCases.connection.connect(address, key));
  Future<void> forgetRobot() =>
      _command('forgetRobot', () => useCases.connection.forgetRobot());
  Future<void> relocateForFirmwareUpdate() => _command(
    'relocateForFirmwareUpdate',
    () => useCases.connection.relocateForFirmwareUpdate(),
  );
  Future<void> refreshAfterFirmwareUpdate() => _command(
    'refreshAfterFirmwareUpdate',
    () => useCases.connection.refreshAfterFirmwareUpdate(),
  );
  Future<void> refreshRobot({bool throwErrors = false}) => _command(
    'refreshRobot',
    () => useCases.connection.refreshRobot(throwErrors: throwErrors),
  );
  Future<void> editProfile(String name, String personality) => _command(
    'editProfile',
    () => useCases.robot.editProfile(name, personality),
  );
  Future<void> sendProfile() =>
      _command('sendProfile', () => useCases.robot.sendProfile());
  Future<void> showExpression(String expression) => _command(
    'showExpression',
    () => useCases.robot.showExpression(expression),
  );
  Future<void> startFocus(String title, int focusMinutes, int breakMinutes) =>
      _command(
        'startFocus',
        () => useCases.focus.startFocus(title, focusMinutes, breakMinutes),
      );
  Future<void> controlFocus(String action) =>
      _command('controlFocus', () => useCases.focus.controlFocus(action));
  Future<void> saveRoutine(Routine routine) =>
      _command('saveRoutine', () => useCases.routines.saveRoutine(routine));
  Future<void> removeRoutine(String id) =>
      _command('removeRoutine', () => useCases.routines.removeRoutine(id));
  Future<void> syncRoutines() =>
      _command('syncRoutines', () => useCases.routines.syncRoutines());
  Future<void> provisionNetwork(String ssid, String password) => _command(
    'provisionNetwork',
    () => useCases.connection.provisionNetwork(ssid, password),
  );
  Future<void> refreshCloud({bool throwErrors = false}) => _command(
    'refreshCloud',
    () => useCases.cloud.refreshCloud(throwErrors: throwErrors),
  );
  Future<void> configureCloud(String url, String key) =>
      _command('configureCloud', () => useCases.cloud.configureCloud(url, key));
  Future<void> signIn(String email, String password) =>
      _command('signIn', () => useCases.cloud.signIn(email, password));
  Future<bool> signUp(String name, String email, String password) =>
      _command('signUp', () => useCases.cloud.signUp(name, email, password));
  Future<void> signOut() => _command('signOut', () => useCases.cloud.signOut());
  Future<void> bindCloud() =>
      _command('bindCloud', () => useCases.cloud.bindCloud());
  Future<void> unbindCloud() =>
      _command('unbindCloud', () => useCases.cloud.unbindCloud());
  Future<void> requestFriend(String code) =>
      _command('requestFriend', () => useCases.cloud.requestFriend(code));
  Future<void> respondFriend(String id, bool accept) =>
      _command('respondFriend', () => useCases.cloud.respondFriend(id, accept));
  Future<void> blockFriend(String id) =>
      _command('blockFriend', () => useCases.cloud.blockFriend(id));
  Future<void> unblockFriend(String id) =>
      _command('unblockFriend', () => useCases.cloud.unblockFriend(id));
  Future<void> requestCouple(String other) =>
      _command('requestCouple', () => useCases.cloud.requestCouple(other));
  Future<void> respondCouple(String id, bool accept) =>
      _command('respondCouple', () => useCases.cloud.respondCouple(id, accept));
  Future<void> removeCouple() =>
      _command('removeCouple', () => useCases.cloud.removeCouple());
  Future<void> setSound(bool enabled, bool active) =>
      _command('setSound', () => useCases.robot.setSound(enabled, active));
  Future<void> testSound() =>
      _command('testSound', () => useCases.robot.testSound());
  Future<void> setCoupleTouch(bool enabled) =>
      _command('setCoupleTouch', () => useCases.robot.setCoupleTouch(enabled));
  Future<void> sendLocalMessage(String text) =>
      _command('sendLocalMessage', () => useCases.robot.sendLocalMessage(text));
  Future<void> sendMessage(
    String recipient,
    String text,
    String style,
    String clientId, {
    bool couple = false,
    bool symbolOnly = false,
  }) => _command(
    'sendMessage',
    () => useCases.cloud.sendMessage(
      recipient,
      text,
      style,
      clientId,
      couple: couple,
      symbolOnly: symbolOnly,
    ),
  );
  Future<void> markRead(String id) =>
      _command('markRead', () => useCases.cloud.markRead(id));
  Future<void> deleteAccount() =>
      _command('deleteAccount', () => useCases.cloud.deleteAccount());

  @override
  Future<void> close() async {
    await _subscription.cancel();
    final pending = _inFlight;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(
        const AppFailure('أُغلقت الواجهة قبل اكتمال العملية.'),
      );
    }
    await super.close();
  }

  Future<void> verifyCloudSignup(String email, String otp) => _command(
    'verifyCloudSignup',
    () => useCases.cloud.verifyCloudSignup(email, otp),
  );
  Future<void> recoverCloudPassword(
    String email,
    String otp,
    String newPassword,
  ) => _command(
    'recoverCloudPassword',
    () => useCases.cloud.recoverCloudPassword(email, otp, newPassword),
  );
  Future<void> sendCloudRecovery(String email) => _command(
    'sendCloudRecovery',
    () => useCases.cloud.sendCloudRecovery(email),
  );
  Future<void> resendCloudSignup(String email) => _command(
    'resendCloudSignup',
    () => useCases.cloud.resendCloudSignup(email),
  );
}
