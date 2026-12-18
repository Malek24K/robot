import 'dart:async';

import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/features/connection/data/datasources/robot_api.dart';
import 'package:vimo/core/storage/app_storage.dart';
import 'package:vimo/features/cloud/data/models/cloud_status_cache.dart';
import 'package:vimo/features/connection/data/models/connection_cache.dart';
import 'package:vimo/features/session/data/models/local_robot_record.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';

/// Data-only cooperation port. No UI or Domain use case sees this mutable state.
abstract interface class SessionCoordinator {
  AppStorage get storage;
  RobotApi get robot;
  LocalRobotRecord get local;
  ConnectionCache get connection;
  CloudStatusCache get cloud;
  bool get isDisposed;
  bool get isForeground;
  bool get isProvisioning;
  bool get busy;
  bool get connected;
  int get connectionGeneration;
  int get cloudRevision;
  AppSession get current;
  Stream<AppSession> get sessions;

  /// Keep feature listeners alive for this session and cancel them on disposal.
  void ownSubscription(StreamSubscription<dynamic> subscription);
  void notify();
  void applySnapshot(RobotSnapshot value);
  void invalidateConnection();
  void setProvisioning(bool value, {bool notify = true});
  void requireConnection();
  Future<void> saveLocal();
  Future<T> runExclusive<T>(Future<T> Function() action);
}

/// Pollers are feature-owned. The session merely schedules their lifecycle.
abstract interface class SessionParticipant {
  Future<void> initialize();
  void tick(DateTime now);
  void invalidatePolling();
  Future<void> dispose();
}
