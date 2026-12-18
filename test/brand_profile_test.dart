import 'package:flutter_test/flutter_test.dart';
import '../lib/core/models.dart';

void main() {
  test('new robot profile defaults to فيمو', () {
    expect(const RobotProfile().name, 'فيمو');
    expect(RobotProfile.fromJson({}).name, 'فيمو');
  });
  test('former default names migrate without changing personality', () {
    for (final name in ['NUNO', 'nuno', 'Nuno', 'نونو', '']) {
      final profile = RobotProfile.fromJson({'name': name, 'personality': 'calm'});
      expect(profile.name, 'فيمو');
      expect(profile.personality, 'calm');
    }
  });
  test('custom profile names are never overwritten', () {
    for (final name in ['VIMO', 'فيمو', 'صديقي', 'Desk robot', 'NUNO Junior']) {
      final profile = RobotProfile.fromJson({'name': name, 'personality': 'curious'});
      expect(profile.name, name);
      expect(RobotProfile.fromJson(profile.toJson()).name, name);
    }
  });
}
