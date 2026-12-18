import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/connection/data/datasources/robot_api.dart';

/// Clock synchronization and focus protocol exchange, kept outside Domain.
final class FocusRemoteDataSource {
  const FocusRemoteDataSource(this.robot);
  final RobotApi robot;
  Future<RobotSnapshot> start({
    required String requestId,
    required String title,
    required int focusMinutes,
    required int breakMinutes,
  }) async {
    await robot.syncTime();
    await robot.startFocus(
      requestId: requestId,
      title: title,
      focusMinutes: focusMinutes,
      breakMinutes: breakMinutes,
    );
    return robot.state();
  }

  Future<RobotSnapshot> control(String action, String id) async {
    await robot.focusAction(action, id);
    return robot.state();
  }
}
