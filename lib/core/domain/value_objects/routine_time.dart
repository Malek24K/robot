/// AM/PM is a presentation of the same minute-of-day used by the robot.
/// This value object has no Flutter, plugin, or serialization dependencies.
enum RoutinePeriod { am, pm }

class RoutineTime {
  const RoutineTime._(this.hour12, this.minute, this.period);
  final int hour12;
  final int minute;
  final RoutinePeriod period;

  static RoutineTime? tryCreate({
    required int hour12,
    required int minute,
    required RoutinePeriod period,
  }) {
    if (hour12 < 1 || hour12 > 12 || minute < 0 || minute > 59) return null;
    return RoutineTime._(hour12, minute, period);
  }

  factory RoutineTime.fromMinuteOfDay(int minuteOfDay) {
    if (minuteOfDay < 0 || minuteOfDay > 1439) {
      throw RangeError.range(minuteOfDay, 0, 1439, 'minuteOfDay');
    }
    final hour24 = minuteOfDay ~/ 60;
    return RoutineTime._(
      hour24 % 12 == 0 ? 12 : hour24 % 12,
      minuteOfDay % 60,
      hour24 < 12 ? RoutinePeriod.am : RoutinePeriod.pm,
    );
  }

  int get minuteOfDay =>
      (hour12 % 12 + (period == RoutinePeriod.pm ? 12 : 0)) * 60 + minute;
  String get clockLabel =>
      '${hour12.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  String get periodLabel => period == RoutinePeriod.am ? 'AM' : 'PM';
  String get displayLabel => '$clockLabel $periodLabel';

  @override
  bool operator ==(Object other) =>
      other is RoutineTime &&
      other.hour12 == hour12 &&
      other.minute == minute &&
      other.period == period;
  @override
  int get hashCode => Object.hash(hour12, minute, period);
}
