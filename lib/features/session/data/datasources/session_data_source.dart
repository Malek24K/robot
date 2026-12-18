import 'dart:async';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/connection/data/datasources/robot_api.dart';
import 'package:vimo/core/storage/app_storage.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/cloud/data/models/cloud_status_cache.dart';
import 'package:vimo/features/connection/data/models/connection_cache.dart';
import 'package:vimo/features/session/data/models/local_robot_record.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'local_robot_data_source.dart';
import 'session_coordinator.dart';

/// Shared session state, command arbitration and lifecycle only.
/// Feature operations and their HTTP/storage behavior live in their owners.
class SessionDataSource implements SessionCoordinator {
  SessionDataSource({AppStorage? storage, RobotApi? robot})
    : storage = storage ?? AppStorage(),
      robot = robot ?? RobotApi() {
    _localData = LocalRobotDataSource(this.storage);
  }
  @override
  final AppStorage storage;
  @override
  final RobotApi robot;
  late final LocalRobotDataSource _localData;
  @override
  LocalRobotRecord local = LocalRobotRecord();
  @override
  final ConnectionCache connection = ConnectionCache();
  @override
  final CloudStatusCache cloud = CloudStatusCache();
  bool loading = true;
  @override
  bool busy = false;
  String startupError = '';
  bool _disposed = false,
      _foreground = true,
      _provisioning = false,
      _initialized = false;
  int _connectionGeneration = 0, _cloudRevision = 0;
  Timer? _ticker;
  SessionParticipant? _connectionFeature, _cloudFeature;
  final _changes = StreamController<AppSession>.broadcast(sync: true);
  final _ownedSubscriptions = <StreamSubscription<dynamic>>[];
  AppSession? _lastSession;

  void attach({
    required SessionParticipant connection,
    required SessionParticipant cloud,
  }) {
    if (_initialized)
      throw StateError('Attach feature data sources before initialize.');
    _connectionFeature = connection;
    _cloudFeature = cloud;
  }

  @override
  bool get isDisposed => _disposed;
  @override
  bool get isForeground => _foreground;
  @override
  bool get isProvisioning => _provisioning;
  @override
  int get connectionGeneration => _connectionGeneration;
  @override
  int get cloudRevision => _cloudRevision;
  @override
  bool get connected =>
      connection.snapshot != null &&
      connection.error.isEmpty &&
      DateTime.now().difference(connection.snapshot!.receivedAt).inSeconds < 12;
  int get _remainingSeconds {
    final snapshot = connection.snapshot;
    if (snapshot == null) return 0;
    final elapsed = snapshot.focus.status == 'running'
        ? DateTime.now().difference(snapshot.receivedAt).inSeconds
        : 0;
    // A display estimate only: only robot state can mark a session completed.
    return (snapshot.focus.remaining - elapsed).clamp(0, 86400).toInt();
  }

  @override
  Stream<AppSession> get sessions => _changes.stream;
  @override
  void ownSubscription(StreamSubscription<dynamic> subscription) {
    if (_disposed) {
      unawaited(subscription.cancel());
      return;
    }
    _ownedSubscriptions.add(subscription);
  }

  @override
  AppSession get current => _lastSession ?? _capture();
  AppSession _capture() => AppSession(
    loading: loading,
    busy: busy,
    connected: connected,
    robotConfigured: robot.configured,
    pairedByPhone: connection.pairedByPhone,
    hasPendingPairing: connection.hasPendingPairing,
    profileDirty: local.profileDirty,
    routinesDirty: local.routinesDirty,
    profile: local.profile,
    routines: local.routines,
    snapshot: connection.snapshot,
    remainingSeconds: _remainingSeconds,
    dashboard: cloud.dashboard,
    connectionError: connection.error,
    cloudError: cloud.error,
    startupError: startupError,
    host: connection.host,
    cloudConfigured: cloud.configured,
    cloudSignedIn: cloud.signedIn,
    cloudPreconfigured: cloud.preconfigured,
    cloudUrl: cloud.url,
    cloudPublicKey: cloud.publicKey,
    cloudEmail: cloud.email,
    cloudUserId: cloud.userId,
  );
  @override
  void notify() {
    if (_disposed) return;
    final next = _capture();
    if (next == _lastSession) return;
    _lastSession = next;
    _changes.add(next);
  }

  Future<void> initialize() async {
    if (_initialized || _disposed) return;
    if (_connectionFeature == null || _cloudFeature == null) {
      throw StateError(
        'Session features were not attached at the composition root.',
      );
    }
    _initialized = true;
    try {
      local = await _localData.read();
      await _connectionFeature!.initialize();
      await _cloudFeature!.initialize();
    } catch (error) {
      startupError = 'لم تُسترجع بعض الإعدادات: ${errorText(error)}';
    } finally {
      loading = false;
      if (!_disposed)
        _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!_foreground) return;
          notify();
          final now = DateTime.now();
          _connectionFeature!.tick(now);
          _cloudFeature!.tick(now);
        });
      notify();
    }
    if (!_disposed) {
      _connectionFeature!.tick(DateTime.now());
      _cloudFeature!.tick(DateTime.now());
    }
  }

  @override
  Future<void> saveLocal() => _localData.save(local);
  @override
  Future<T> runExclusive<T>(Future<T> Function() action) async {
    if (_disposed) throw const AppFailure('تم إغلاق الاتصال.');
    if (busy) throw const AppFailure('هناك عملية قيد التنفيذ.');
    busy = true;
    _connectionGeneration++;
    _cloudRevision++;
    notify();
    try {
      return await action();
    } finally {
      busy = false;
      _connectionFeature?.invalidatePolling();
      _cloudFeature?.invalidatePolling();
      notify();
    }
  }

  void setForeground(bool value) {
    _foreground = value;
    if (value) {
      _connectionFeature?.invalidatePolling();
      _cloudFeature?.invalidatePolling();
      _connectionFeature?.tick(DateTime.now());
      _cloudFeature?.tick(DateTime.now());
    } else
      notify();
  }

  @override
  void invalidateConnection() {
    _connectionGeneration++;
  }

  @override
  void setProvisioning(bool value, {bool notify = true}) {
    _provisioning = value;
    _connectionGeneration++;
    _cloudRevision++;
    if (notify) this.notify();
  }

  @override
  void applySnapshot(RobotSnapshot value) {
    connection.snapshot = value;
    connection.error = '';
    if (!local.profileDirty) local.profile = value.profile;
    if (!local.routinesDirty) local.routines = value.routines;
    notify();
  }

  @override
  void requireConnection() {
    if (!connected)
      throw const AppFailure(
        'اربط الروبوت أولاً. لا يتم تشغيل جلسة افتراضية بدلاً منه.',
      );
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _ticker?.cancel();
    for (final subscription in _ownedSubscriptions) {
      await subscription.cancel();
    }
    _ownedSubscriptions.clear();
    await _connectionFeature?.dispose();
    await _cloudFeature?.dispose();
    robot.dispose();
    await _changes.close();
  }
}
