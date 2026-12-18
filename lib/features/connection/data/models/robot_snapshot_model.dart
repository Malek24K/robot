import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/robot/data/models/robot_profile_model.dart';
import 'package:vimo/features/routines/data/models/routine_model.dart';
import 'package:vimo/features/focus/data/models/focus_model.dart';
export 'package:vimo/features/robot/data/models/robot_profile_model.dart';
export 'package:vimo/features/routines/data/models/routine_model.dart';
export 'package:vimo/features/focus/data/models/focus_model.dart';

abstract final class RobotSnapshotMapper {
  static RobotSnapshot fromJson(Map<String, dynamic> j) {
    if (j['product'] != 'nuno' ||
        asInt(j['protocol_version']) != 1 ||
        j['hardware_id'] is! String) {
      throw const AppFailure(
        'الجهاز لا يشغّل بروتوكول VIMO v1. حمّل الـ Firmware المرفق أولاً.',
      );
    }
    final cloud = asMap(j['cloud']);
    return RobotSnapshot(
      hardwareId: j['hardware_id'] as String,
      profile: RobotProfileMapper.fromJson(asMap(j['profile'])),
      focus: FocusMapper.fromJson(asMap(j['focus'])),
      routines: List.unmodifiable(
        mapList(j['routines']).map(RoutineMapper.fromJson),
      ),
      receivedAt: DateTime.now(),
      displayReady: j['display_ready'] == true,
      clockReady: j['clock_ready'] == true,
      sleeping: j['sleeping'] == true,
      rssi: asInt(j['rssi']),
      lanIp: (j['lan_ip'] as String?) ?? '',
      cloudReady: cloud['configured'] == true,
      cloudHttpStatus: asInt(cloud['http_status']),
      cloudAgeSeconds: asInt(cloud['last_success_age_seconds'], -1),
      timezoneOffset: asInt(j['timezone_offset_minutes']),
      soundEnabled: asMap(j['sound'])['enabled'] != false,
      activeBuzzer: asMap(j['sound'])['active_buzzer'] == true,
      touchCouple: asMap(j['couple'])['touch_send'] == true,
      couplePaired: asMap(j['couple'])['paired'] == true,
      cpuMhz: asInt(asMap(j['power'])['cpu_mhz']),
      apEnabled: asMap(j['power'])['ap_enabled'] == true,
      firmware: (j['firmware'] as String?) ?? '',
      idleStage: asInt(j['idle_stage']),
      secondsSinceHeadTouch: asInt(j['seconds_since_head_touch']),
      inboxPages: asInt(asMap(j['inbox'])['pages']),
      physicalPeripheralCutAvailable:
          asMap(j['power'])['physical_peripheral_cut_available'] == true,
      faceAnimationCount: asInt(j['face_animation_count']),
      localFocusMinutes: asInt(asMap(j['local_focus'])['minutes'], 25),
    );
  }
}
