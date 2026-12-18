import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/domain/value_objects/routine_time.dart';
import 'package:vimo/core/utils.dart';

enum RoutineEditorStatus { editing, saving, saved, deleting, deleted, failed }

class RoutineEditorState extends Equatable {
  const RoutineEditorState({
    required this.id,
    this.title = '',
    this.hour = '09',
    this.minute = '00',
    this.period = RoutinePeriod.am,
    this.action = 'wake',
    this.days = 127,
    this.enabled = true,
    this.showValidation = false,
    this.status = RoutineEditorStatus.editing,
    this.editingExisting = false,
  });
  final String id, title, hour, minute, action;
  final RoutinePeriod period;
  final int days;
  final bool enabled, showValidation, editingExisting;
  final RoutineEditorStatus status;
  bool get busy =>
      status == RoutineEditorStatus.saving ||
      status == RoutineEditorStatus.deleting;
  RoutineTime? get time {
    final h = int.tryParse(hour), m = int.tryParse(minute);
    if (h == null || m == null) return null;
    return RoutineTime.tryCreate(hour12: h, minute: m, period: period);
  }

  bool get valid =>
      time != null &&
      title.trim().isNotEmpty &&
      title.trim().runes.length <= 40 &&
      days >= 1 &&
      days <= 127 &&
      routineNames.containsKey(action);
  Routine? get routine => valid
      ? Routine(
          id: id,
          title: title.trim(),
          minute: time!.minuteOfDay,
          days: days,
          action: action,
          enabled: enabled,
        )
      : null;
  RoutineEditorState copyWith({
    String? title,
    String? hour,
    String? minute,
    RoutinePeriod? period,
    String? action,
    int? days,
    bool? showValidation,
    RoutineEditorStatus? status,
  }) => RoutineEditorState(
    id: id,
    title: title ?? this.title,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    period: period ?? this.period,
    action: action ?? this.action,
    days: days ?? this.days,
    enabled: enabled,
    editingExisting: editingExisting,
    showValidation: showValidation ?? this.showValidation,
    status: status ?? this.status,
  );
  @override
  List<Object?> get props => [
    id,
    title,
    hour,
    minute,
    period,
    action,
    days,
    enabled,
    showValidation,
    status,
    editingExisting,
  ];
}

/// Field state and submission lifecycle live here. Injected callbacks execute the
/// domain command via AppBloc, while the view owns only keyboard and navigation.
class RoutineEditorCubit extends Cubit<RoutineEditorState> {
  RoutineEditorCubit({
    Routine? initial,
    required this.save,
    required this.remove,
  }) : super(_initial(initial));
  final Future<bool> Function(Routine) save;
  final Future<bool> Function(String) remove;
  static RoutineEditorState _initial(Routine? initial) {
    if (initial == null) return RoutineEditorState(id: newUuid());
    final time = RoutineTime.fromMinuteOfDay(initial.minute);
    return RoutineEditorState(
      id: initial.id,
      title: initial.title,
      hour: time.hour12.toString().padLeft(2, '0'),
      minute: time.minute.toString().padLeft(2, '0'),
      period: time.period,
      action: initial.action,
      days: initial.days,
      enabled: initial.enabled,
      editingExisting: true,
    );
  }

  void _edit(RoutineEditorState next) {
    if (!state.busy) emit(next.copyWith(status: RoutineEditorStatus.editing));
  }

  void changeTitle(String v) => _edit(state.copyWith(title: v));
  void changeHour(String v) => _edit(state.copyWith(hour: _digits(v)));
  void changeMinute(String v) => _edit(state.copyWith(minute: _digits(v)));
  void changePeriod(RoutinePeriod v) => _edit(state.copyWith(period: v));
  void changeAction(String v) => _edit(state.copyWith(action: v));
  void toggleDay(int day) {
    if (day >= 0 && day < 7)
      _edit(state.copyWith(days: state.days ^ (1 << day)));
  }

  void toggleAllDays() =>
      _edit(state.copyWith(days: state.days == 127 ? 0 : 127));
  void validate() => emit(state.copyWith(showValidation: true));
  Future<bool?> submit() async {
    if (state.busy) return null;
    validate();
    final routine = state.routine;
    if (routine == null) return null;
    emit(state.copyWith(status: RoutineEditorStatus.saving));
    bool ok;
    try {
      ok = await save(routine);
    } catch (_) {
      ok = false;
    }
    if (!isClosed)
      emit(
        state.copyWith(
          status: ok ? RoutineEditorStatus.saved : RoutineEditorStatus.failed,
        ),
      );
    return ok;
  }

  Future<bool?> delete() async {
    if (state.busy || !state.editingExisting) return null;
    emit(state.copyWith(status: RoutineEditorStatus.deleting));
    bool ok;
    try {
      ok = await remove(state.id);
    } catch (_) {
      ok = false;
    }
    if (!isClosed)
      emit(
        state.copyWith(
          status: ok ? RoutineEditorStatus.deleted : RoutineEditorStatus.failed,
        ),
      );
    return ok;
  }

  static String _digits(String text) => String.fromCharCodes(
    text.runes.map(
      (r) => r >= 0x660 && r <= 0x669
          ? r - 0x660 + 48
          : r >= 0x6f0 && r <= 0x6f9
          ? r - 0x6f0 + 48
          : r,
    ),
  );
}
