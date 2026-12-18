import 'package:equatable/equatable.dart';

import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/features/home/domain/entities/home_summary.dart';

class HomeHeroData extends Equatable {
  const HomeHeroData({
    required this.connected,
    required this.personality,
    required this.sleeping,
  });
  factory HomeHeroData.fromSession(AppSession session) => HomeHeroData(
    connected: session.connected,
    personality: session.profile.personality,
    sleeping: session.snapshot?.sleeping ?? false,
  );
  factory HomeHeroData.fromSummary(HomeSummary summary) => HomeHeroData(
    connected: summary.connected,
    personality: summary.personality,
    sleeping: summary.sleeping,
  );
  final bool connected, sleeping;
  final String personality;
  @override
  List<Object?> get props => [connected, personality, sleeping];
}

class HomeFocusData extends Equatable {
  const HomeFocusData({
    required this.active,
    required this.connected,
    required this.paused,
    required this.title,
    required this.remainingSeconds,
  });
  factory HomeFocusData.fromSession(AppSession session) => HomeFocusData(
    active: session.focus.active,
    connected: session.connected,
    paused: session.focus.status == 'paused',
    title: session.focus.active ? session.focus.title : '',
    remainingSeconds: session.focus.active ? session.remainingSeconds : 0,
  );
  factory HomeFocusData.fromSummary(HomeSummary summary) => HomeFocusData(
    active: summary.focusActive,
    connected: summary.connected,
    paused: summary.focusPaused,
    title: summary.focusTitle,
    remainingSeconds: summary.remainingSeconds,
  );
  final bool active, connected, paused;
  final String title;
  final int remainingSeconds;
  @override
  List<Object?> get props => [
    active,
    connected,
    paused,
    title,
    remainingSeconds,
  ];
}

/// No receivedAt/snapshot object: polling alone doesn't rebuild this panel.
class AchievementData extends Equatable {
  const AchievementData({
    required this.completedSessions,
    required this.focusMinutes,
    required this.enabledRoutines,
    required this.routinesDirty,
    required this.stale,
  });
  factory AchievementData.fromSession(AppSession session) => AchievementData(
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
  factory AchievementData.fromSummary(HomeSummary summary) => AchievementData(
    completedSessions: summary.completedSessions,
    focusMinutes: summary.focusMinutes,
    enabledRoutines: summary.enabledRoutines,
    routinesDirty: summary.routinesDirty,
    stale: summary.stale,
  );
  final int? completedSessions, focusMinutes;
  final int enabledRoutines;
  final bool routinesDirty, stale;
  @override
  List<Object?> get props => [
    completedSessions,
    focusMinutes,
    enabledRoutines,
    routinesDirty,
    stale,
  ];
}
