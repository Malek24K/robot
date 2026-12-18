import 'package:equatable/equatable.dart';
import 'package:vimo/core/domain/value_objects/routine_time.dart';

const personalityNames = <String, String>{
  'calm': 'هادي',
  'curious': 'فضولي',
  'playful': 'مرح',
};
const routineNames = <String, String>{
  'notice': 'تنبيه مخصص',
  'wake': 'ترحيب وبداية اليوم',
  'break': 'استراحة قصيرة',
  'water': 'تذكير بالماء',
  'sleep': 'وقت الهدوء والنوم',
};
const styleNames = <String, String>{
  'heart': 'قلب',
  'cheer': 'تشجيع',
  'letter': 'رسالة',
  'smile': 'ابتسامة',
};
const dayNames = ['اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];

class RobotProfile extends Equatable {
  const RobotProfile({this.name = 'VIMO', this.personality = 'playful'});
  final String name;
  final String personality;
  @override
  List<Object?> get props => [name, personality];
}

class Routine extends Equatable {
  const Routine({
    required this.id,
    required this.title,
    required this.minute,
    required this.days,
    required this.action,
    this.enabled = true,
  });
  final String id;
  final String title;
  final int minute;

  /// Monday = 0, Sunday = 6. The firmware and app use the same bitmask.
  final int days;
  final String action;
  final bool enabled;
  String get timeLabel => RoutineTime.fromMinuteOfDay(minute).displayLabel;
  String get daysLabel => days == 127
      ? 'كل يوم'
      : [
          for (var i = 0; i < 7; i++)
            if ((days & (1 << i)) != 0) dayNames[i],
        ].join(' · ');
  Routine withEnabled(bool value) => Routine(
    id: id,
    title: title,
    minute: minute,
    days: days,
    action: action,
    enabled: value,
  );
  @override
  List<Object?> get props => [id, title, minute, days, action, enabled];
}

class FocusState extends Equatable {
  const FocusState({
    this.id = '',
    this.title = '',
    this.status = 'idle',
    this.phase = 'focus',
    this.remaining = 0,
    this.duration = 1500,
    this.completedTotal = 0,
    this.focusMinutesTotal = 0,
  });
  final String id, title, status, phase;
  final int remaining, duration, completedTotal, focusMinutesTotal;
  bool get active =>
      status == 'running' || status == 'paused' || status == 'waiting_clock';
  @override
  List<Object?> get props => [
    id,
    title,
    status,
    phase,
    remaining,
    duration,
    completedTotal,
    focusMinutesTotal,
  ];
}

class RobotSnapshot extends Equatable {
  RobotSnapshot({
    required this.hardwareId,
    required this.profile,
    required this.focus,
    required List<Routine> routines,
    required this.receivedAt,
    this.displayReady = false,
    this.clockReady = false,
    this.sleeping = false,
    this.rssi = 0,
    this.lanIp = '',
    this.cloudReady = false,
    this.cloudHttpStatus = 0,
    this.cloudAgeSeconds = -1,
    this.timezoneOffset = 0,
    this.soundEnabled = true,
    this.activeBuzzer = false,
    this.touchCouple = false,
    this.couplePaired = false,
    this.cpuMhz = 0,
    this.apEnabled = false,
    this.firmware = '',
    this.idleStage = 0,
    this.secondsSinceHeadTouch = 0,
    this.inboxPages = 0,
    this.physicalPeripheralCutAvailable = false,
    this.faceAnimationCount = 0,
    this.localFocusMinutes = 25,
  }) : routines = List.unmodifiable(routines);
  final bool soundEnabled, activeBuzzer, touchCouple, couplePaired, apEnabled;
  final int cpuMhz;
  final String firmware;
  final int idleStage, secondsSinceHeadTouch, inboxPages;
  final bool physicalPeripheralCutAvailable;
  final int faceAnimationCount, localFocusMinutes;
  final String hardwareId, lanIp;
  final RobotProfile profile;
  final FocusState focus;
  final List<Routine> routines;
  final DateTime receivedAt;
  final bool displayReady, clockReady, sleeping, cloudReady;
  final int rssi, cloudHttpStatus, cloudAgeSeconds, timezoneOffset;
  @override
  List<Object?> get props => [
    hardwareId,
    profile,
    focus,
    routines,
    receivedAt,
    displayReady,
    clockReady,
    sleeping,
    rssi,
    lanIp,
    cloudReady,
    cloudHttpStatus,
    cloudAgeSeconds,
    timezoneOffset,
    soundEnabled,
    activeBuzzer,
    touchCouple,
    couplePaired,
    cpuMhz,
    apEnabled,
    firmware,
    idleStage,
    secondsSinceHeadTouch,
    inboxPages,
    physicalPeripheralCutAvailable,
    faceAnimationCount,
    localFocusMinutes,
  ];
}
