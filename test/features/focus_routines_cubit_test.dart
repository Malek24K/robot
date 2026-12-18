import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/domain/value_objects/routine_time.dart';
import 'package:vimo/features/focus/presentation/manager/focus_draft_cubit.dart';
import 'package:vimo/features/focus/presentation/manager/focus_view_data.dart';
import 'package:vimo/features/routines/presentation/manager/routine_editor_cubit.dart';
import 'package:vimo/features/routines/presentation/manager/routines_cubit.dart';
import 'package:vimo/features/routines/presentation/manager/routines_view_data.dart';

void main() {
  test(
    '12-hour conversion handles midnight/noon and every protocol minute',
    () {
      expect(RoutineTime.fromMinuteOfDay(0).displayLabel, '12:00 AM');
      expect(RoutineTime.fromMinuteOfDay(720).displayLabel, '12:00 PM');
      expect(RoutineTime.fromMinuteOfDay(780).displayLabel, '01:00 PM');
      expect(RoutineTime.fromMinuteOfDay(1439).displayLabel, '11:59 PM');
      for (var minute = 0; minute < 1440; minute++) {
        final time = RoutineTime.fromMinuteOfDay(minute);
        expect(time.minuteOfDay, minute);
        expect(
          RoutineTime.tryCreate(
            hour12: time.hour12,
            minute: time.minute,
            period: time.period,
          ),
          time,
        );
      }
    },
  );
  test(
    '12-hour domain rejects 0, 13, invalid minutes, and invalid protocol range',
    () {
      for (final hour in [-1, 0, 13, 24]) {
        expect(
          RoutineTime.tryCreate(
            hour12: hour,
            minute: 0,
            period: RoutinePeriod.am,
          ),
          isNull,
        );
      }
      for (final minute in [-1, 60]) {
        expect(
          RoutineTime.tryCreate(
            hour12: 12,
            minute: minute,
            period: RoutinePeriod.pm,
          ),
          isNull,
        );
      }
      expect(() => RoutineTime.fromMinuteOfDay(-1), throwsRangeError);
      expect(() => RoutineTime.fromMinuteOfDay(1440), throwsRangeError);
    },
  );
  test(
    'focus Cubit normalizes Arabic/Persian fields and validates draft limits',
    () async {
      final cubit = FocusDraftCubit();
      cubit.changeMinutes('٤٥');
      cubit.changeBreak('۰');
      expect(cubit.state.focusValue, 45);
      expect(cubit.state.breakValue, 0);
      expect(cubit.state.valid, isTrue);
      cubit.changeMinutes('121');
      expect(cubit.state.valid, isFalse);
      cubit.changeMinutes('0');
      expect(cubit.state.valid, isFalse);
      cubit.changeMinutes('120');
      cubit.changeBreak('61');
      expect(cubit.state.valid, isFalse);
      cubit.changeBreak('60');
      expect(cubit.state.valid, isTrue);
      await cubit.close();
    },
  );
  test(
    'editor AM/PM creates correct canonical minute and guards incomplete days',
    () async {
      Routine? saved;
      final cubit = RoutineEditorCubit(
        save: (value) async {
          saved = value;
          return true;
        },
        remove: (_) async => true,
      );
      cubit.changeTitle('ماء');
      cubit.changeHour('١٢');
      cubit.changeMinute('٠٠');
      cubit.toggleAllDays();
      expect(await cubit.submit(), isNull);
      expect(saved, isNull);
      expect(cubit.state.showValidation, isTrue);
      cubit.toggleAllDays();
      cubit.changePeriod(RoutinePeriod.pm);
      expect(await cubit.submit(), isTrue);
      expect(saved!.minute, 720);
      expect(cubit.state.status, RoutineEditorStatus.saved);
      await cubit.close();
    },
  );
  test(
    'editing an existing midnight routine preserves ID, action, days and disabled state',
    () async {
      const original = Routine(
        id: 'id-unchanged',
        title: 'موعد',
        minute: 0,
        days: 5,
        action: 'water',
        enabled: false,
      );
      Routine? saved;
      final cubit = RoutineEditorCubit(
        initial: original,
        save: (value) async {
          saved = value;
          return true;
        },
        remove: (_) async => true,
      );
      expect(cubit.state.hour, '12');
      expect(cubit.state.period, RoutinePeriod.am);
      cubit.changePeriod(RoutinePeriod.pm);
      cubit.changeMinute('30');
      await cubit.submit();
      expect(saved!.id, original.id);
      expect(saved!.minute, 750);
      expect(saved!.enabled, isFalse);
      expect(saved!.days, 5);
      expect(saved!.action, 'water');
      await cubit.close();
    },
  );
  test(
    'editor prevents duplicate writes and freezes edits until pending save finishes',
    () async {
      final gate = Completer<bool>();
      int writes = 0;
      final cubit = RoutineEditorCubit(
        save: (_) {
          writes++;
          return gate.future;
        },
        remove: (_) async => true,
      );
      cubit.changeTitle('قراءة');
      final pending = cubit.submit();
      expect(cubit.state.busy, isTrue);
      cubit.changeTitle('لا يتغير أثناء الإرسال');
      expect(cubit.state.title, 'قراءة');
      expect(await cubit.submit(), isNull);
      expect(writes, 1);
      gate.complete(true);
      expect(await pending, isTrue);
      await cubit.close();
    },
  );
  test('editor exposes failure and retries without losing draft', () async {
    var attempts = 0;
    final cubit = RoutineEditorCubit(
      save: (_) async {
        attempts++;
        return attempts > 1;
      },
      remove: (_) async => false,
    );
    cubit.changeTitle('وقت الماء');
    cubit.changePeriod(RoutinePeriod.pm);
    expect(await cubit.submit(), isFalse);
    expect(cubit.state.status, RoutineEditorStatus.failed);
    expect(cubit.state.title, 'وقت الماء');
    expect(cubit.state.busy, isFalse);
    expect(await cubit.submit(), isTrue);
    expect(attempts, 2);
    await cubit.close();
  });
  test(
    'filter/sheet Cubit guards duplicate editor navigation and closes safely',
    () async {
      final cubit = RoutinesCubit();
      cubit.filterEnabled(true);
      expect(cubit.state.enabledOnly, isTrue);
      expect(cubit.beginEditing(), isTrue);
      expect(cubit.beginEditing(), isFalse);
      cubit.endEditing();
      expect(cubit.state.sheetOpen, isFalse);
      await cubit.close();
      cubit.endEditing();
    },
  );
  test(
    'feature selectors ignore timestamp-only polls; focus reacts to actual remaining time',
    () {
      AppSession session(DateTime at, int remaining) => AppSession(
        connected: true,
        remainingSeconds: remaining,
        snapshot: RobotSnapshot(
          hardwareId: 'test',
          profile: const RobotProfile(),
          focus: const FocusState(
            status: 'running',
            remaining: 60,
            duration: 60,
          ),
          routines: const [],
          receivedAt: at,
          clockReady: true,
        ),
      );
      final first = session(DateTime.utc(2026, 1, 1), 60);
      final poll = session(DateTime.utc(2026, 1, 1, 0, 0, 3), 60);
      final tick = session(DateTime.utc(2026, 1, 1, 0, 0, 4), 59);
      expect(FocusViewData.fromSession(first), FocusViewData.fromSession(poll));
      expect(
        FocusViewData.fromSession(first),
        isNot(FocusViewData.fromSession(tick)),
      );
      expect(
        RoutinesViewData.fromSession(first),
        RoutinesViewData.fromSession(tick),
      );
    },
  );
}
