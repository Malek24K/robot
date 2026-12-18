import 'package:vimo/features/session/domain/entities/app_session.dart';

abstract interface class RobotRepository {
  AppSession get current;
  Stream<AppSession> get sessions;
  Future<void> editProfile(String name, String personality);
  Future<void> sendProfile();
  Future<void> showExpression(String expression);
  Future<void> setSound(bool enabled, bool active);
  Future<void> testSound();
  Future<void> setCoupleTouch(bool enabled);
  Future<void> sendLocalMessage(String text);
}
