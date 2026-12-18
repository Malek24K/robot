import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/utils.dart';

abstract final class FocusMapper {
  static FocusState fromJson(Map<String, dynamic> j) => FocusState(
    id: (j['id'] as String?) ?? '',
    title: (j['title'] as String?) ?? '',
    status: (j['status'] as String?) ?? 'idle',
    phase: (j['phase'] as String?) ?? 'focus',
    remaining: asInt(j['remaining_seconds']),
    duration: asInt(j['duration_seconds'], 1500),
    completedTotal: asInt(j['completed_total']),
    focusMinutesTotal: asInt(j['focus_minutes_total']),
  );
}
