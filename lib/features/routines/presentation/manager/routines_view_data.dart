import 'package:equatable/equatable.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';

class RoutinesViewData extends Equatable {
  const RoutinesViewData({
    required this.routines,
    required this.busy,
    required this.connected,
    required this.dirty,
    required this.clockReady,
  });
  factory RoutinesViewData.fromSession(AppSession s) => RoutinesViewData(
    routines: s.routines,
    busy: s.busy,
    connected: s.connected,
    dirty: s.routinesDirty,
    clockReady: s.snapshot?.clockReady,
  );
  final List<Routine> routines;
  final bool busy, connected, dirty;
  final bool? clockReady;
  @override
  List<Object?> get props => [routines, busy, connected, dirty, clockReady];
}
