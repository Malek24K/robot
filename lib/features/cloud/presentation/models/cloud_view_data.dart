import 'package:equatable/equatable.dart';

import 'package:vimo/core/utils.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';

class CloudViewData extends Equatable {
  const CloudViewData({
    required this.busy,
    required this.connected,
    required this.configured,
    required this.signedIn,
    required this.preconfigured,
    required this.url,
    required this.publicKey,
    required this.email,
    required this.friendCode,
    required this.error,
    required this.hasRemoteRobot,
    required this.lastSeen,
    required this.recentlySeen,
    required this.robotCloudReady,
    required this.cloudHttpStatus,
  });
  factory CloudViewData.fromSession(AppSession session, {DateTime? now}) {
    final robot = asMap(session.dashboard['robot']);
    final lastSeen = DateTime.tryParse(robot['last_seen']?.toString() ?? '');
    final elapsed = lastSeen == null
        ? null
        : (now ?? DateTime.now()).toUtc().difference(lastSeen.toUtc());
    return CloudViewData(
      busy: session.busy,
      connected: session.connected,
      configured: session.cloudConfigured,
      signedIn: session.cloudSignedIn,
      preconfigured: session.cloudPreconfigured,
      url: session.cloudUrl,
      publicKey: session.cloudPublicKey,
      email: session.cloudEmail,
      friendCode: session.friendCode,
      error: session.cloudError,
      hasRemoteRobot: robot.isNotEmpty,
      lastSeen: lastSeen,
      recentlySeen:
          elapsed != null && !elapsed.isNegative && elapsed.inSeconds < 90,
      robotCloudReady: session.snapshot?.cloudReady ?? false,
      cloudHttpStatus: session.snapshot?.cloudHttpStatus ?? 0,
    );
  }
  final bool busy, connected, configured, signedIn, preconfigured;
  final String url, publicKey, email, friendCode, error;
  final bool hasRemoteRobot, recentlySeen, robotCloudReady;
  final DateTime? lastSeen;
  final int cloudHttpStatus;
  @override
  List<Object?> get props => [
    busy,
    connected,
    configured,
    signedIn,
    preconfigured,
    url,
    publicKey,
    email,
    friendCode,
    error,
    hasRemoteRobot,
    lastSeen,
    recentlySeen,
    robotCloudReady,
    cloudHttpStatus,
  ];
}

enum CloudAuthMode { login, signup, verify, recovery }

/// Transient form values, never emitted or persisted as application state.
class CloudAuthSubmission {
  const CloudAuthSubmission({
    required this.mode,
    required this.name,
    required this.email,
    required this.password,
    required this.otp,
  });
  final CloudAuthMode mode;
  final String name, email, password, otp;
}

class CloudAuthResult {
  const CloudAuthResult(this.success, this.message);
  final bool success;
  final String message;
}
