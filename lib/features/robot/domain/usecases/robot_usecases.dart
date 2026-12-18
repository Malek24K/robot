import 'package:vimo/features/robot/domain/repositories/robot_repository.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';

class RobotUseCases {
  const RobotUseCases(this.repository);
  final RobotRepository repository;
  Future<void> editProfile(String name, String personality) async {
    if (name.trim().isEmpty ||
        name.trim().runes.length > 24 ||
        !personalityNames.containsKey(personality)) {
      throw const AppFailure('اسم الروبوت مطلوب وبحد أقصى 24 حرفاً.');
    }
    return repository.editProfile(name, personality);
  }

  Future<void> sendProfile() => repository.sendProfile();
  Future<void> showExpression(String expression) =>
      repository.showExpression(expression);
  Future<void> setSound(bool enabled, bool active) =>
      repository.setSound(enabled, active);
  Future<void> testSound() => repository.testSound();
  Future<void> setCoupleTouch(bool enabled) =>
      repository.setCoupleTouch(enabled);
  Future<void> sendLocalMessage(String text) async {
    if (text.trim().isEmpty || text.trim().runes.length > 100)
      throw const AppFailure('اكتب رسالة من حرف واحد حتى 100 حرف.');
    return repository.sendLocalMessage(text);
  }
}
