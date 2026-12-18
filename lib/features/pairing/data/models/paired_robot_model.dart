import 'package:vimo/features/pairing/domain/entities/setup_models.dart';

/// Codec for the existing paired_device and pending_wifi_setup secure records.
/// Keys and fallback semantics are unchanged so installed users retain pairing.
abstract final class PairedRobotModel {
  static PairedRobot fromJson(
    Map<String, dynamic> json, {
    String fallbackHost = '',
  }) => PairedRobot(
    id: json['id']?.toString() ?? '',
    key: json['key']?.toString() ?? '',
    host: json['host']?.toString() ?? fallbackHost,
  );

  static Map<String, String> toJson(PairedRobot value) => {
    'id': value.id,
    'key': value.key,
    'host': value.host,
  };
}
