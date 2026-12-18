import 'package:equatable/equatable.dart';

class ChildProfile extends Equatable {
  const ChildProfile({
    required this.name,
    required this.age,
    this.language = 'ar',
  });
  final String name, language;
  final int age;
  @override
  List<Object?> get props => [name, age, language];
}

class ParentsStatus extends Equatable {
  const ParentsStatus({
    required this.configured,
    required this.active,
    required this.parentWindow,
    required this.lockedReason,
  });
  final bool configured, active, parentWindow;
  final String lockedReason;
  @override
  List<Object?> get props => [configured, active, parentWindow, lockedReason];
}

class KidsSettings extends Equatable {
  const KidsSettings({
    required this.profile,
    this.dailyMinutes = 180,
    this.breakMinutes = 40,
    this.bedtimeEnabled = true,
    this.bedtimeStart = 1320,
    this.bedtimeEnd = 420,
    this.soundLevel = 1,
  });
  final ChildProfile profile;
  final int dailyMinutes, breakMinutes, bedtimeStart, bedtimeEnd, soundLevel;
  final bool bedtimeEnabled;
  @override
  List<Object?> get props => [
    profile,
    dailyMinutes,
    breakMinutes,
    bedtimeEnabled,
    bedtimeStart,
    bedtimeEnd,
    soundLevel,
  ];
}

class KidsProgress extends Equatable {
  const KidsProgress({
    required this.xp,
    required this.level,
    required this.badges,
    required this.chapter,
  });
  final int xp, level, badges, chapter;
  int get badgeCount {
    var bits = badges, count = 0;
    while (bits > 0) {
      count += bits & 1;
      bits >>= 1;
    }
    return count;
  }

  @override
  List<Object?> get props => [xp, level, badges, chapter];
}

class ParentsSnapshot extends Equatable {
  const ParentsSnapshot({
    required this.settings,
    required this.active,
    required this.lockedReason,
    required this.remainingSeconds,
    required this.progress,
    required this.passiveBuzzer,
    required this.breakDurationSeconds,
  });
  final KidsSettings settings;
  final bool active, passiveBuzzer;
  final String lockedReason;
  final int remainingSeconds, breakDurationSeconds;
  final KidsProgress progress;
  @override
  List<Object?> get props => [
    settings,
    active,
    lockedReason,
    remainingSeconds,
    progress,
    passiveBuzzer,
    breakDurationSeconds,
  ];
}

/// Contains no credentials. Sensitive tokens stay inside the Data repository.
enum ParentsAccessEvent { expired, deviceChanged }

class ParentsFailure implements Exception {
  const ParentsFailure(this.code, this.message, {this.retryAfterSeconds = 0});
  final String code, message;
  final int retryAfterSeconds;
  @override
  String toString() => message;
}
