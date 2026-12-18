import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/utils.dart';

abstract final class RoutineMapper {
  static Routine fromJson(Map<String, dynamic> j) => Routine(
    id: (j['id'] as String?) ?? newUuid(),
    title: (j['title'] as String?) ?? '',
    minute: asInt(j['minute']),
    days: asInt(j['days'], 127),
    action: (j['action'] as String?) ?? 'break',
    enabled: j['enabled'] != false,
  );
  static Map<String, dynamic> toJson(Routine r) => {
    'id': r.id,
    'title': r.title,
    'minute': r.minute,
    'days': r.days,
    'action': r.action,
    'enabled': r.enabled,
  };
}
