import 'package:vimo/core/utils.dart';
import 'package:vimo/features/focus/domain/repositories/focus_repository.dart';
import 'package:vimo/features/session/data/datasources/session_coordinator.dart';
import '../datasources/focus_remote_data_source.dart';

/// Owns request identity across uncertain network failures. A retry of the same
/// draft reuses its UUID until a robot snapshot confirms that exact request.
final class FocusRepositoryImpl implements FocusRepository {
  FocusRepositoryImpl(this.session, {FocusRemoteDataSource? remote})
    : remote = remote ?? FocusRemoteDataSource(session.robot) {
    // Confirmation is remembered immediately, even if a later poll advances
    // to another session or idle before the user starts this draft again.
    // The shared session owns cancellation; this repository has its lifetime.
    session.ownSubscription(
      session.sessions.listen((state) {
        if (_pendingRequest != null &&
            state.snapshot?.focus.id == _pendingRequest) {
          _pendingRequest = null;
        }
      }),
    );
  }
  final SessionCoordinator session;
  final FocusRemoteDataSource remote;
  String? _pendingRequest;
  String _fingerprint = '';
  @override
  Future<void> startFocus(String title, int focusMinutes, int breakMinutes) =>
      session.runExclusive(() async {
        session.requireConnection();
        final fingerprint = '${title.trim()}|$focusMinutes|$breakMinutes';
        if (_pendingRequest == null || _fingerprint != fingerprint) {
          _pendingRequest = newUuid();
          _fingerprint = fingerprint;
        }
        final confirmed = await remote.start(
          requestId: _pendingRequest!,
          title: title.trim().isEmpty ? 'جلسة تركيز' : title.trim(),
          focusMinutes: focusMinutes,
          breakMinutes: breakMinutes,
        );
        session.applySnapshot(confirmed);
        _pendingRequest = null;
      });
  @override
  Future<void> controlFocus(String action) => session.runExclusive(() async {
    session.requireConnection();
    final confirmed = await remote.control(
      action,
      session.connection.snapshot!.focus.id,
    );
    session.applySnapshot(confirmed);
  });
}
