import 'package:equatable/equatable.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';

/// Immutable, credential-free application state shared through repository streams.
/// The session does not know Flutter, HTTP clients, platform channels or storage.
class AppSession extends Equatable {
  AppSession({
    this.loading = true,
    this.busy = false,
    this.connected = false,
    this.robotConfigured = false,
    this.pairedByPhone = false,
    this.hasPendingPairing = false,
    this.profileDirty = false,
    this.routinesDirty = false,
    this.profile = const RobotProfile(),
    List<Routine> routines = const [],
    this.snapshot,
    this.remainingSeconds = 0,
    Map<String, dynamic> dashboard = const {},
    this.connectionError = '',
    this.cloudError = '',
    this.startupError = '',
    this.host = '192.168.4.1',
    this.cloudConfigured = false,
    this.cloudSignedIn = false,
    this.cloudPreconfigured = false,
    this.cloudUrl = '',
    this.cloudPublicKey = '',
    this.cloudEmail = '',
    this.cloudUserId = '',
  }) : routines = List.unmodifiable(routines),
       dashboard = _freezeMap(dashboard);

  final bool loading, busy, connected, robotConfigured, pairedByPhone;
  final bool hasPendingPairing, profileDirty, routinesDirty;
  final RobotProfile profile;
  final List<Routine> routines;
  final RobotSnapshot? snapshot;
  final int remainingSeconds;
  final Map<String, dynamic> dashboard;
  final String connectionError, cloudError, startupError, host;
  final bool cloudConfigured, cloudSignedIn, cloudPreconfigured;
  final String cloudUrl, cloudPublicKey, cloudEmail, cloudUserId;

  FocusState get focus => snapshot?.focus ?? const FocusState();
  Map<String, dynamic> get couple => asMap(dashboard['couple']);
  String get friendCode =>
      asMap(dashboard['profile'])['friend_code']?.toString() ?? '';
  List<Map<String, dynamic>> get friends => mapList(dashboard['friends']);
  List<Map<String, dynamic>> get messages => mapList(dashboard['messages']);
  List<Map<String, dynamic>> get blocks => mapList(dashboard['blocks']);
  String get greeting => switch (profile.personality) {
    'calm' => 'خطوة صغيرة، وتركيز أهدأ.',
    'curious' => 'شو رح نكتشف وننجز اليوم؟',
    _ => 'يلا نعمل من اليوم حكاية حلوة!',
  };

  @override
  List<Object?> get props => [
    loading,
    busy,
    connected,
    robotConfigured,
    pairedByPhone,
    hasPendingPairing,
    profileDirty,
    routinesDirty,
    profile,
    routines,
    snapshot,
    remainingSeconds,
    dashboard,
    connectionError,
    cloudError,
    startupError,
    host,
    cloudConfigured,
    cloudSignedIn,
    cloudPreconfigured,
    cloudUrl,
    cloudPublicKey,
    cloudEmail,
    cloudUserId,
  ];
}

Map<String, dynamic> _freezeMap(Map<String, dynamic> value) =>
    Map.unmodifiable(value.map((key, item) => MapEntry(key, _freeze(item))));

Object? _freeze(Object? value) {
  if (value is Map) return _freezeMap(Map<String, dynamic>.from(value));
  if (value is List) return List.unmodifiable(value.map(_freeze));
  return value;
}
