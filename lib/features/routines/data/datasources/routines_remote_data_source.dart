import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/connection/data/datasources/robot_api.dart';

final class RoutinesRemoteDataSource {
  const RoutinesRemoteDataSource(this.robot);
  final RobotApi robot;
  Future<RobotSnapshot> writeAndRead(List<Routine> expected) async {
    await robot.syncTime();
    await robot.saveRoutines(expected);
    return robot.state();
  }
}
