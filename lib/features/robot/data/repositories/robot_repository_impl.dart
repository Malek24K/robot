import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/robot/domain/repositories/robot_repository.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/features/session/data/datasources/session_coordinator.dart';
import '../datasources/robot_remote_data_source.dart';

final class RobotRepositoryImpl implements RobotRepository {
  RobotRepositoryImpl(this.session, {RobotRemoteDataSource? remote})
    : remote = remote ?? RobotRemoteDataSource(session.robot);
  final SessionCoordinator session;
  final RobotRemoteDataSource remote;
  @override
  AppSession get current => session.current;
  @override
  Stream<AppSession> get sessions => session.sessions;
  @override
  Future<void> editProfile(String name, String personality) =>
      session.runExclusive(() async {
        session.local.profile = RobotProfile(
          name: name.trim(),
          personality: personality,
        );
        session.local.profileDirty = true;
        await session.saveLocal();
        session.notify();
      });
  @override
  Future<void> sendProfile() => session.runExclusive(() async {
    session.requireConnection();
    // Save the local dirty flag only after the write has reached the device.
    // A subsequent failed state read must not pretend a successful refresh.
    await remote.saveProfile(session.local.profile);
    session.local.profileDirty = false;
    await session.saveLocal();
    session.applySnapshot(await remote.state());
  });
  @override
  Future<void> showExpression(String expression) =>
      session.runExclusive(() async {
        session.requireConnection();
        session.applySnapshot(await remote.expression(expression));
      });
  @override
  Future<void> setSound(bool enabled, bool active) =>
      session.runExclusive(() async {
        session.requireConnection();
        session.applySnapshot(await remote.sound(enabled, active));
      });
  @override
  Future<void> testSound() => session.runExclusive(() async {
    session.requireConnection();
    await remote.testSound();
  });
  @override
  Future<void> setCoupleTouch(bool enabled) => session.runExclusive(() async {
    session.requireConnection();
    session.applySnapshot(await remote.coupleTouch(enabled));
  });
  @override
  Future<void> sendLocalMessage(String text) => session.runExclusive(() async {
    session.requireConnection();
    session.applySnapshot(await remote.localMessage(text));
  });
}
