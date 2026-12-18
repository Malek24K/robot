import 'package:flutter_test/flutter_test.dart';
import 'package:nuno_companion/core/models.dart';

void main() {
  Map<String, dynamic> state() => {
    'product': 'nuno', 'protocol_version': 1, 'hardware_id': 'test-vimo',
    'profile': {'name': 'فيمو', 'personality': 'playful'},
    'focus': <String, dynamic>{}, 'routines': <dynamic>[],
  };
  test('older state remains readable without v1.5 fields', () {
    final s = RobotSnapshot.fromJson(state());
    expect(s.idleStage, 0);
    expect(s.inboxPages, 0);
    expect(s.physicalPeripheralCutAvailable, isFalse);
  });
  test('screen-only sleep and optional physical gate are distinct', () {
    final j = state()..addAll({
      'firmware': '1.5.0', 'sleeping': true, 'idle_stage': 2,
      'seconds_since_head_touch': 5400, 'inbox': {'pages': 3},
      'power': {'physical_peripheral_cut_available': true},
    });
    final s = RobotSnapshot.fromJson(j);
    expect(s.firmware, '1.5.0');
    expect(s.sleeping, isTrue);
    expect(s.idleStage, 2);
    expect(s.secondsSinceHeadTouch, 5400);
    expect(s.inboxPages, 3);
    expect(s.physicalPeripheralCutAvailable, isTrue);
  });
}
