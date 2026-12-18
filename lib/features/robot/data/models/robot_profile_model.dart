import 'package:vimo/core/domain/entities/robot_models.dart';

abstract final class RobotProfileMapper {
  static RobotProfile fromJson(Map<String, dynamic> j) => RobotProfile(
    name: _profileName(j['name'] as String?),
    personality: personalityNames.containsKey(j['personality'])
        ? j['personality'] as String
        : 'playful',
  );
  static String _profileName(String? value) =>
      value == null || value.isEmpty || value.toUpperCase() == 'VIMO'
      ? 'VIMO'
      : value;
  static Map<String, dynamic> toJson(RobotProfile p) => {
    'name': p.name,
    'personality': p.personality,
  };
}
