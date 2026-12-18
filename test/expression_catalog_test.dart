import 'package:flutter_test/flutter_test.dart';
import '../lib/core/models.dart';
import '../lib/domain/expression_catalog.dart';

void main() {
  test('all sixteen expression IDs are unique and sleep animation is not screen off', () {
    final expressions = ExpressionCatalog.forCapabilities(16);
    expect(expressions.length, 16);
    expect(expressions.map((e) => e.id).toSet().length, 16);
    expect(expressions.any((e) => e.id == 'sleep_face'), isTrue);
    expect(expressions.any((e) => e.id == 'sleep'), isFalse);
    expect(ExpressionCatalog.forCapabilities(0).length, 6);
  });
  test('capabilities remain optional for previously paired firmware', () {
    final base = <String, dynamic>{'product': 'nuno', 'protocol_version': 1, 'hardware_id': 'abc123'};
    expect(RobotSnapshot.fromJson(base).faceAnimationCount, 0);
    final updated = RobotSnapshot.fromJson({...base,
      'face_animation_count': 16, 'local_focus': {'minutes': 65}});
    expect(updated.faceAnimationCount, 16);
    expect(updated.localFocusMinutes, 65);
  });
}
