import 'package:vimo/core/domain/entities/robot_models.dart';

/// Mutable transport cache. Device keys never enter the public AppSession.
final class ConnectionCache {
  String host = '192.168.4.1', pairedId = '', pairedKey = '', error = '';
  bool hasPendingPairing = false;
  RobotSnapshot? snapshot;
  bool get pairedByPhone => pairedId.isNotEmpty && pairedKey.isNotEmpty;
}
