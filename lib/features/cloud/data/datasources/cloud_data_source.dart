import 'dart:async';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/session/data/datasources/session_coordinator.dart';
import 'cloud_api.dart';

/// Account transport, metadata publication and scheduled dashboard polling.
/// Tokens remain inside CloudApi; public session state is credential-free.
class CloudDataSource implements SessionParticipant {
  CloudDataSource(this.session, {CloudApi? api})
    : api = api ?? CloudApi(session.storage) {
    // Build-time configuration is already known before storage initialization.
    // Preserve it even when an earlier startup read prevents load() running.
    session.cloud.capture(this.api);
  }
  final SessionCoordinator session;
  final CloudApi api;
  bool _polling = false;
  DateTime _nextPoll = DateTime(2000);
  @override
  Future<void> initialize() async {
    try {
      await api.load();
    } finally {
      session.cloud.capture(api);
    }
  }

  void publish() {
    session.cloud.capture(api);
    session.notify();
  }

  @override
  void tick(DateTime now) {
    if (now.isAfter(_nextPoll)) unawaited(refreshCloud());
  }

  @override
  void invalidatePolling() {
    _nextPoll = DateTime(2000);
  }

  Future<void> refreshCloud({bool throwErrors = false}) async {
    if (session.isDisposed ||
        session.isProvisioning ||
        !api.signedIn ||
        _polling ||
        !session.isForeground)
      return;
    _polling = true;
    final userId = api.session?.userId;
    final revision = session.cloudRevision;
    bool currentRequest() =>
        !session.isDisposed &&
        api.session?.userId == userId &&
        revision == session.cloudRevision;
    try {
      final value = await api.dashboard();
      if (!currentRequest()) return;
      session.cloud.dashboard = value;
      session.cloud.error = '';
      publish();
    } catch (error) {
      if (!currentRequest()) return;
      session.cloud.error = errorText(error);
      publish();
      if (throwErrors) rethrow;
    } finally {
      _polling = false;
      _nextPoll = revision == session.cloudRevision
          ? DateTime.now().add(const Duration(seconds: 15))
          : DateTime(2000);
    }
  }

  @override
  Future<void> dispose() async {
    api.dispose();
  }
}
