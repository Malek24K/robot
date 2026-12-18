import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../domain/entities/parents_models.dart';
import '../../domain/usecases/parents_usecases.dart';

enum ParentsPhase {
  loading,
  login,
  enrollment,
  ready,
  unsupported,
  disconnected,
  failure,
}

class ParentsState extends Equatable {
  const ParentsState({
    this.phase = ParentsPhase.loading,
    this.status,
    this.snapshot,
    this.busy = false,
    this.error = '',
    this.errorCode = '',
    this.message = '',
    this.feedbackRevision = 0,
    this.settingsRevision = 0,
    this.cooldownSeconds = 0,
  });
  final ParentsPhase phase;
  final ParentsStatus? status;
  final ParentsSnapshot? snapshot;
  final bool busy;
  final String error, errorCode, message;
  final int feedbackRevision, settingsRevision, cooldownSeconds;
  ParentsState copyWith({
    ParentsPhase? phase,
    ParentsStatus? status,
    ParentsSnapshot? snapshot,
    bool clearSnapshot = false,
    bool? busy,
    String? error,
    String? errorCode,
    String? message,
    int? feedbackRevision,
    int? settingsRevision,
    int? cooldownSeconds,
  }) => ParentsState(
    phase: phase ?? this.phase,
    status: status ?? this.status,
    snapshot: clearSnapshot ? null : snapshot ?? this.snapshot,
    busy: busy ?? this.busy,
    error: error ?? this.error,
    errorCode: errorCode ?? this.errorCode,
    message: message ?? this.message,
    feedbackRevision: feedbackRevision ?? this.feedbackRevision,
    settingsRevision: settingsRevision ?? this.settingsRevision,
    cooldownSeconds: cooldownSeconds ?? this.cooldownSeconds,
  );
  @override
  List<Object?> get props => [
    phase,
    status,
    snapshot,
    busy,
    error,
    errorCode,
    message,
    feedbackRevision,
    settingsRevision,
    cooldownSeconds,
  ];
}

class ParentsCubit extends Cubit<ParentsState> {
  ParentsCubit(this.useCases) : super(const ParentsState()) {
    _access = useCases.repository.accessChanges.listen((event) {
      if (isClosed) return;
      _generation++;
      final disconnected = event == ParentsAccessEvent.deviceChanged;
      emit(
        state.copyWith(
          phase: disconnected ? ParentsPhase.disconnected : ParentsPhase.login,
          clearSnapshot: true,
          busy: false,
          message: '',
          error: disconnected
              ? 'تغيّر اتصال فيمو. أعد الاتصال ثم افتح لوحة الأهل.'
              : 'أُغلقت جلسة الأهل. أدخل رمز الأهل للمتابعة.',
          errorCode: disconnected ? 'disconnected' : 'parent_login_required',
          feedbackRevision: state.feedbackRevision + 1,
        ),
      );
    });
  }
  final ParentsUseCases useCases;
  late final StreamSubscription<ParentsAccessEvent> _access;
  Timer? _cooldown;
  int _generation = 0;

  Future<void> load() async {
    if (state.busy || isClosed) return;
    final generation = ++_generation;
    emit(
      state.copyWith(
        phase: ParentsPhase.loading,
        busy: true,
        error: '',
        errorCode: '',
        message: '',
        clearSnapshot: true,
      ),
    );
    try {
      final status = await useCases.status();
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          phase: status.configured
              ? ParentsPhase.login
              : ParentsPhase.enrollment,
          status: status,
          busy: false,
        ),
      );
    } on ParentsFailure catch (e) {
      if (!isClosed && generation == _generation) _failure(e, initial: true);
    } catch (_) {
      if (!isClosed && generation == _generation)
        _failure(
          const ParentsFailure(
            'unexpected',
            'تعذّر فتح لوحة الأهل. أعد المحاولة.',
          ),
          initial: true,
        );
    }
  }

  void _failure(ParentsFailure failure, {bool initial = false}) {
    final phase = switch (failure.code) {
      'unsupported' => ParentsPhase.unsupported,
      'disconnected' => ParentsPhase.disconnected,
      'parent_login_required' => ParentsPhase.login,
      _ => initial ? ParentsPhase.failure : state.phase,
    };
    final locked = phase != ParentsPhase.ready;
    emit(
      state.copyWith(
        phase: phase,
        clearSnapshot: locked,
        busy: false,
        error: failure.message,
        errorCode: failure.code,
        message: '',
        feedbackRevision: state.feedbackRevision + 1,
        cooldownSeconds: failure.retryAfterSeconds,
      ),
    );
    if (failure.retryAfterSeconds > 0) {
      _cooldown?.cancel();
      _cooldown = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (isClosed || state.cooldownSeconds <= 1) {
          timer.cancel();
          if (!isClosed) emit(state.copyWith(cooldownSeconds: 0));
        } else {
          emit(state.copyWith(cooldownSeconds: state.cooldownSeconds - 1));
        }
      });
    }
  }

  Future<bool?> _run(
    Future<ParentsSnapshot> Function() action,
    String success,
  ) async {
    if (state.busy || state.cooldownSeconds > 0 || isClosed) return null;
    final generation = ++_generation;
    emit(state.copyWith(busy: true, error: '', errorCode: '', message: ''));
    try {
      final value = await action();
      if (isClosed || generation != _generation) return null;
      emit(
        state.copyWith(
          phase: ParentsPhase.ready,
          snapshot: value,
          status: ParentsStatus(
            configured: true,
            active: value.active,
            parentWindow: false,
            lockedReason: value.lockedReason,
          ),
          busy: false,
          message: success,
          feedbackRevision: state.feedbackRevision + 1,
          settingsRevision: state.settingsRevision + 1,
        ),
      );
      return true;
    } on ParentsFailure catch (e) {
      if (!isClosed && generation == _generation) _failure(e);
    } catch (_) {
      if (!isClosed && generation == _generation)
        _failure(
          const ParentsFailure(
            'unexpected',
            'تعذّر تأكيد العملية. حدّث حالة فيمو قبل المحاولة مجددًا.',
          ),
        );
    }
    return false;
  }

  Future<bool?> login(String pin) =>
      _run(() => useCases.login(pin), 'فُتحت لوحة الأهل.');
  Future<bool?> enroll({
    required ChildProfile profile,
    required String code,
    required String newPin,
    required String confirmation,
  }) => _run(
    () => useCases.enroll(
      profile: profile,
      code: code,
      newPin: newPin,
      confirmation: confirmation,
    ),
    'حُفظ ملف الطفل وبدأ وضع KIDS.',
  );
  Future<bool?> refresh() => _run(useCases.refresh, 'تم تحديث حالة فيمو.');
  Future<bool?> save(KidsSettings settings) =>
      _run(() => useCases.save(settings), 'أكد فيمو حفظ الإعدادات.');
  Future<bool?> setActive(bool active) => _run(
    () => useCases.setActive(active),
    active ? 'بدأ وضع الأطفال.' : 'عاد فيمو إلى الوضع الأساسي.',
  );
  Future<bool?> syncClock() =>
      _run(useCases.syncClock, 'تمت مزامنة ساعة فيمو مع الهاتف.');
  Future<bool?> changePin(
    String currentPin,
    String newPin,
    String confirmation,
  ) => _run(
    () => useCases.changePin(currentPin, newPin, confirmation),
    'تم تغيير رمز الأهل.',
  );
  Future<void> lock() async {
    if (isClosed) return;
    final generation = ++_generation;
    emit(
      state.copyWith(
        phase: state.status?.configured == false
            ? ParentsPhase.enrollment
            : ParentsPhase.login,
        clearSnapshot: true,
        busy: true,
        error: '',
        errorCode: '',
        message: 'أُغلقت لوحة الأهل؛ وضع الطفل لم يتغيّر.',
        feedbackRevision: state.feedbackRevision + 1,
      ),
    );
    await useCases.lock();
    if (!isClosed && generation == _generation)
      emit(state.copyWith(busy: false));
  }

  @override
  Future<void> close() async {
    _generation++;
    _cooldown?.cancel();
    await _access.cancel();
    await useCases.dispose();
    return super.close();
  }
}
