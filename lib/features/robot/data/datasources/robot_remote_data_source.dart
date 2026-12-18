import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/connection/data/datasources/robot_api.dart';

/// Every state-changing command is followed by a real device snapshot.
final class RobotRemoteDataSource {
  const RobotRemoteDataSource(this.robot);
  final RobotApi robot;
  Future<void> saveProfile(RobotProfile profile) => robot.saveProfile(profile);
  Future<RobotSnapshot> state() => robot.state();
  Future<RobotSnapshot> expression(String expression) async {
    await robot.expression(expression);
    return robot.state();
  }

  Future<RobotSnapshot> sound(bool enabled, bool active) async {
    await robot.sound(enabled, active);
    return robot.state();
  }

  Future<void> testSound() => robot.testSound();
  Future<RobotSnapshot> coupleTouch(bool enabled) async {
    await robot.coupleTouch(enabled);
    return robot.state();
  }

  Future<RobotSnapshot> localMessage(String text) async {
    await robot.localMessage(text);
    return robot.state();
  }
}
