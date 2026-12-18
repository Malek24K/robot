import 'package:vimo/features/home/data/models/home_summary_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/home/presentation/models/home_view_data.dart';

AppSession sessionAt(
  DateTime time, {
  int remaining = 600,
  int completed = 3,
  bool connected = true,
}) => AppSession(
  connected: connected,
  remainingSeconds: remaining,
  snapshot: RobotSnapshot(
    hardwareId: 'test-fixture',
    profile: const RobotProfile(),
    focus: FocusState(
      status: 'running',
      title: 'مراجعة',
      remaining: remaining,
      completedTotal: completed,
      focusMinutesTotal: 75,
    ),
    routines: const [],
    receivedAt: time,
  ),
);

void main() {
  test('home read model preserves former UI values across session states', () {
    final time = DateTime.utc(2026, 1, 1);
    for (final session in [
      AppSession(loading: false),
      sessionAt(time),
      sessionAt(time, remaining: 0),
      sessionAt(time, connected: false, completed: 4),
    ]) {
      final summary = HomeSummaryModel.fromSession(session);
      expect(
        HomeHeroData.fromSummary(summary),
        HomeHeroData.fromSession(session),
      );
      expect(
        HomeFocusData.fromSummary(summary),
        HomeFocusData.fromSession(session),
      );
      expect(
        AchievementData.fromSummary(summary),
        AchievementData.fromSession(session),
      );
    }
  });

  test(
    'receivedAt polling updates do not change home hero or achievement selection',
    () {
      final first = sessionAt(DateTime.utc(2026, 1, 1));
      final second = sessionAt(DateTime.utc(2026, 1, 1, 0, 0, 3));
      expect(first, isNot(second));
      expect(
        HomeHeroData.fromSummary(HomeSummaryModel.fromSession(first)),
        HomeHeroData.fromSummary(HomeSummaryModel.fromSession(second)),
      );
      expect(
        AchievementData.fromSummary(HomeSummaryModel.fromSession(first)),
        AchievementData.fromSummary(HomeSummaryModel.fromSession(second)),
      );
    },
  );

  test('only focus summary selection changes on countdown tick', () {
    final time = DateTime.utc(2026, 1, 1);
    final first = sessionAt(time);
    final second = sessionAt(time, remaining: 599);
    expect(
      HomeFocusData.fromSummary(HomeSummaryModel.fromSession(first)),
      isNot(HomeFocusData.fromSummary(HomeSummaryModel.fromSession(second))),
    );
    expect(
      AchievementData.fromSummary(HomeSummaryModel.fromSession(first)),
      AchievementData.fromSummary(HomeSummaryModel.fromSession(second)),
    );
  });

  test('real completion and offline state update achievements', () {
    final time = DateTime.utc(2026, 1, 1);
    final current = AchievementData.fromSummary(
      HomeSummaryModel.fromSession(sessionAt(time)),
    );
    expect(
      current,
      isNot(
        AchievementData.fromSummary(
          HomeSummaryModel.fromSession(sessionAt(time, completed: 4)),
        ),
      ),
    );
    expect(
      AchievementData.fromSummary(
        HomeSummaryModel.fromSession(sessionAt(time, connected: false)),
      ).stale,
      isTrue,
    );
    expect(
      AchievementData.fromSummary(
        HomeSummaryModel.fromSession(AppSession()),
      ).completedSessions,
      isNull,
    );
  });
}
