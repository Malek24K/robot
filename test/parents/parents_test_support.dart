import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:vimo/features/parents/domain/entities/parents_models.dart';
import 'package:vimo/features/parents/domain/repositories/parents_repository.dart';

Matcher failsWith(String code) =>
    throwsA(isA<ParentsFailure>().having((error) => error.code, 'code', code));

const parentsStatus = ParentsStatus(
  configured: true,
  active: true,
  parentWindow: false,
  lockedReason: 'none',
);

const parentsSnapshot = ParentsSnapshot(
  settings: KidsSettings(profile: ChildProfile(name: 'ليان', age: 7)),
  active: true,
  lockedReason: 'none',
  remainingSeconds: 9000,
  progress: KidsProgress(xp: 45, level: 3, badges: 5, chapter: 2),
  passiveBuzzer: true,
  breakDurationSeconds: 120,
);

Map<String, dynamic> settingsReply() => {
  'ok': true,
  'settings': {
    'name': 'ليان',
    'age': 7,
    'language': 'ar',
    'daily_minutes': 180,
    'break_minutes': 40,
    'bedtime_enabled': true,
    'bedtime_start': 1320,
    'bedtime_end': 420,
    'sound_level': 1,
  },
  'active': true,
  'locked_reason': 'none',
  'remaining_seconds': 9000,
  'progress': {'xp': 45, 'level': 3, 'badges': 5, 'chapter': 2},
  'passive_buzzer': true,
  'break_duration_seconds': 120,
};

/// Deterministic test-only repository; contains no platform or network access.
class FakeParentsRepository implements ParentsRepository {
  final events = StreamController<ParentsAccessEvent>.broadcast(sync: true);
  final calls = <String>[];
  final handlers = <String, FutureOr<Object> Function()>{};
  String? loginPin;
  String? enrollmentCode;
  String? enrollmentPin;
  ChildProfile? enrolledProfile;
  KidsSettings? savedSettings;
  String? currentPin;
  String? newPin;
  bool? activeValue;
  bool disposed = false;

  Future<T> _answer<T>(String name, T fallback) async {
    calls.add(name);
    final handler = handlers[name];
    return handler == null ? fallback : await handler() as T;
  }

  @override
  Stream<ParentsAccessEvent> get accessChanges => events.stream;
  @override
  Future<ParentsStatus> status() => _answer('status', parentsStatus);
  @override
  Future<ParentsSnapshot> login(String pin) {
    loginPin = pin;
    return _answer('login', parentsSnapshot);
  }

  @override
  Future<ParentsSnapshot> enroll({
    required ChildProfile profile,
    required String code,
    required String pin,
  }) {
    enrolledProfile = profile;
    enrollmentCode = code;
    enrollmentPin = pin;
    return _answer('enroll', parentsSnapshot);
  }

  @override
  Future<ParentsSnapshot> refresh() => _answer('refresh', parentsSnapshot);
  @override
  Future<ParentsSnapshot> save(KidsSettings settings) {
    savedSettings = settings;
    return _answer('save', parentsSnapshot);
  }

  @override
  Future<ParentsSnapshot> setActive(bool active) {
    activeValue = active;
    return _answer('setActive', parentsSnapshot);
  }

  @override
  Future<ParentsSnapshot> syncClock() => _answer('syncClock', parentsSnapshot);
  @override
  Future<ParentsSnapshot> changePin(String currentPin, String newPin) {
    this.currentPin = currentPin;
    this.newPin = newPin;
    return _answer('changePin', parentsSnapshot);
  }

  @override
  Future<void> lock() async {
    await _answer('lock', true);
  }

  @override
  Future<void> dispose() async {
    if (disposed) return;
    disposed = true;
    calls.add('dispose');
    await events.close();
  }
}
