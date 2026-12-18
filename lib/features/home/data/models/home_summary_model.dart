import 'package:vimo/features/home/domain/entities/home_summary.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';

abstract final class HomeSummaryModel {
  static HomeSummary fromSession(AppSession session) => HomeSummary(
    startupError: session.startupError,
    connected: session.connected,
    personality: session.profile.personality,
    sleeping: session.snapshot?.sleeping ?? false,
    focusActive: session.focus.active,
    focusPaused: session.focus.status == 'paused',
    focusTitle: session.focus.active ? session.focus.title : '',
    remainingSeconds: session.focus.active ? session.remainingSeconds : 0,
    completedSessions: session.snapshot == null
        ? null
        : session.focus.completedTotal,
    focusMinutes: session.snapshot == null
        ? null
        : session.focus.focusMinutesTotal,
    enabledRoutines: session.routines
        .where((routine) => routine.enabled)
        .length,
    routinesDirty: session.routinesDirty,
    stale: session.snapshot != null && !session.connected,
  );
}
