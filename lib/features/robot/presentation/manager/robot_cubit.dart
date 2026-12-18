import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/robot/domain/catalogs/expression_catalog.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/features/robot/domain/usecases/robot_usecases.dart';

enum RobotOperation { idle, expression, sound, screen, message }

class RobotState {
  const RobotState({
    required this.session,
    this.selected = 'neutral',
    this.lastSent,
    this.operation = RobotOperation.idle,
    this.feedback = '',
    this.feedbackError = false,
    this.feedbackRevision = 0,
  });
  final AppSession session;
  final String selected;
  final String? lastSent;
  final RobotOperation operation;
  final String feedback;
  final bool feedbackError;
  final int feedbackRevision;
  bool get working => operation != RobotOperation.idle;
  RobotState copyWith({
    AppSession? session,
    String? selected,
    String? lastSent,
    RobotOperation? operation,
    String? feedback,
    bool? feedbackError,
    int? feedbackRevision,
  }) => RobotState(
    session: session ?? this.session,
    selected: selected ?? this.selected,
    lastSent: lastSent ?? this.lastSent,
    operation: operation ?? this.operation,
    feedback: feedback ?? this.feedback,
    feedbackError: feedbackError ?? this.feedbackError,
    feedbackRevision: feedbackRevision ?? this.feedbackRevision,
  );
}

class RobotCubit extends Cubit<RobotState> {
  RobotCubit(this._useCases)
    : super(RobotState(session: _useCases.repository.current)) {
    _subscription = _useCases.repository.sessions.listen((session) {
      if (!isClosed && _visibleSessionChanged(state.session, session)) {
        emit(state.copyWith(session: session));
      }
    });
  }
  final RobotUseCases _useCases;
  late final StreamSubscription<AppSession> _subscription;

  static bool _visibleSessionChanged(AppSession a, AppSession b) =>
      a.connected != b.connected ||
      a.busy != b.busy ||
      a.profile != b.profile ||
      a.profileDirty != b.profileDirty ||
      a.snapshot?.soundEnabled != b.snapshot?.soundEnabled ||
      a.snapshot?.activeBuzzer != b.snapshot?.activeBuzzer ||
      a.snapshot?.faceAnimationCount != b.snapshot?.faceAnimationCount;

  void selectExpression(String id) {
    final expressions = ExpressionCatalog.forCapabilities(
      _useCases.repository.current.snapshot?.faceAnimationCount ?? 0,
    );
    if (expressions.any((item) => item.id == id))
      emit(state.copyWith(selected: id));
  }

  Future<bool?> _run(
    RobotOperation operation,
    Future<void> Function() action,
    String success, {
    String? expression,
  }) async {
    if (isClosed || state.working) return null;
    emit(state.copyWith(operation: operation));
    try {
      await action();
      if (isClosed) return null;
      emit(
        state.copyWith(
          lastSent: expression,
          feedback: success,
          feedbackError: false,
          feedbackRevision: state.feedbackRevision + 1,
        ),
      );
      return true;
    } catch (error) {
      if (!isClosed)
        emit(
          state.copyWith(
            feedback: errorText(error),
            feedbackError: true,
            feedbackRevision: state.feedbackRevision + 1,
          ),
        );
      return false;
    } finally {
      if (!isClosed) emit(state.copyWith(operation: RobotOperation.idle));
    }
  }

  Future<bool?> sendExpression(String id) => _run(
    RobotOperation.expression,
    () => _useCases.showExpression(id),
    'استلم فيمو التعبير.',
    expression: id,
  );
  Future<bool?> setSound(bool enabled) => _run(
    RobotOperation.sound,
    () => _useCases.setSound(
      enabled,
      _useCases.repository.current.snapshot?.activeBuzzer ?? false,
    ),
    'حُفظ إعداد الصوت.',
  );
  Future<bool?> testSound() =>
      _run(RobotOperation.sound, _useCases.testSound, 'أُرسل طلب تجربة الصوت.');
  Future<bool?> screen(bool awake) => _run(
    RobotOperation.screen,
    () => _useCases.showExpression(awake ? 'wake' : 'sleep'),
    awake ? 'تم إرسال أمر إيقاظ الشاشة.' : 'انطفأت الشاشة. يبقى فيمو متصلًا.',
  );
  Future<bool?> sendMessage(String text) => _run(
    RobotOperation.message,
    () => _useCases.sendLocalMessage(text.trim()),
    'أُرسلت الرسالة إلى فيمو.',
  );
  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
