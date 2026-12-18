import 'package:equatable/equatable.dart';

/// The home feature's read model; absent device statistics remain null.
/// Transport timestamps and credentials are intentionally not part of equality.
final class HomeSummary extends Equatable {
  const HomeSummary({
    required this.startupError,
    required this.connected,
    required this.personality,
    required this.sleeping,
    required this.focusActive,
    required this.focusPaused,
    required this.focusTitle,
    required this.remainingSeconds,
    required this.completedSessions,
    required this.focusMinutes,
    required this.enabledRoutines,
    required this.routinesDirty,
    required this.stale,
  });
  final String startupError, personality, focusTitle;
  final bool connected,
      sleeping,
      focusActive,
      focusPaused,
      routinesDirty,
      stale;
  final int remainingSeconds, enabledRoutines;
  final int? completedSessions, focusMinutes;
  @override
  List<Object?> get props => [
    startupError,
    connected,
    personality,
    sleeping,
    focusActive,
    focusPaused,
    focusTitle,
    remainingSeconds,
    completedSessions,
    focusMinutes,
    enabledRoutines,
    routinesDirty,
    stale,
  ];
}
