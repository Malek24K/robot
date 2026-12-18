import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/robot/data/models/robot_profile_model.dart';
import 'package:vimo/features/routines/data/models/routine_model.dart';

/// One existing storage record, shared by profile and routine transactions.
/// Keeping the fields together prevents either feature overwriting the other.
final class LocalRobotRecord {
  LocalRobotRecord({
    this.profile = const RobotProfile(),
    List<Routine>? routines,
    this.profileDirty = false,
    this.routinesDirty = false,
  }) : routines = routines ?? [];
  RobotProfile profile;
  List<Routine> routines;
  bool profileDirty, routinesDirty;
  factory LocalRobotRecord.fromJson(Map<String, dynamic> json) =>
      LocalRobotRecord(
        profile: RobotProfileMapper.fromJson(asMap(json['profile'])),
        routines: mapList(
          json['routines'],
        ).map(RoutineMapper.fromJson).toList(),
        profileDirty: json['profile_dirty'] == true,
        routinesDirty: json['routines_dirty'] == true,
      );
  Map<String, dynamic> toJson() => {
    'profile': RobotProfileMapper.toJson(profile),
    'routines': routines.map(RoutineMapper.toJson).toList(),
    'profile_dirty': profileDirty,
    'routines_dirty': routinesDirty,
  };
}
