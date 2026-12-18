import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/routines/domain/repositories/routines_repository.dart';
import 'package:vimo/features/session/data/datasources/session_coordinator.dart';
import '../datasources/routines_remote_data_source.dart';

final class RoutinesRepositoryImpl implements RoutinesRepository {
  RoutinesRepositoryImpl(this.session, {RoutinesRemoteDataSource? remote})
    : remote = remote ?? RoutinesRemoteDataSource(session.robot);
  final SessionCoordinator session;
  final RoutinesRemoteDataSource remote;
  @override
  List<Routine> get currentRoutines =>
      List.unmodifiable(session.local.routines);
  @override
  Future<void> saveRoutine(Routine routine) => session.runExclusive(() async {
    final next = List<Routine>.of(session.local.routines);
    final index = next.indexWhere((item) => item.id == routine.id);
    if (index < 0) {
      next.add(routine);
    } else {
      next[index] = routine;
    }
    next.sort((a, b) => a.minute.compareTo(b.minute));
    session.local.routines = next;
    session.local.routinesDirty = true;
    await session.saveLocal();
    session.notify();
  });
  @override
  Future<void> removeRoutine(String id) => session.runExclusive(() async {
    session.local.routines = session.local.routines
        .where((item) => item.id != id)
        .toList();
    session.local.routinesDirty = true;
    await session.saveLocal();
    session.notify();
  });
  @override
  Future<void> syncRoutines() => session.runExclusive(() async {
    session.requireConnection();
    final expected = List<Routine>.of(session.local.routines);
    final confirmed = await remote.writeAndRead(expected);
    bool same(Routine a, Routine b) =>
        a.id.toLowerCase() == b.id.toLowerCase() &&
        a.title == b.title &&
        a.minute == b.minute &&
        a.days == b.days &&
        a.action == b.action &&
        a.enabled == b.enabled;
    if (confirmed.routines.length != expected.length ||
        !List.generate(
          expected.length,
          (i) => same(expected[i], confirmed.routines[i]),
        ).every((ok) => ok)) {
      throw const AppFailure(
        'الروبوت ردّ لكن المواعيد المحفوظة غير مطابقة. بقيت النسخة على الهاتف؛ لا تعِد الإرسال قبل فحص الحالة.',
      );
    }
    session.local.routinesDirty = false;
    session.applySnapshot(confirmed);
    await session.saveLocal();
  });
}
