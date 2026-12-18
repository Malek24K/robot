import 'package:vimo/features/session/data/datasources/session_coordinator.dart';
import 'package:vimo/core/utils.dart';
import '../../domain/entities/parents_models.dart';

class ParentsDevice {
  const ParentsDevice({required this.host, required this.identity});
  final String host, identity;
  @override
  bool operator ==(Object other) =>
      other is ParentsDevice &&
      other.host == host &&
      other.identity == identity;
  @override
  int get hashCode => Object.hash(host, identity);
}

abstract interface class ParentsDeviceSource {
  ParentsDevice? get current;
  Stream<ParentsDevice?> get changes;
  Future<T> exclusive<T>(Future<T> Function() action);
}

/// Reuses the authenticated local connection. While this source owns the
/// session's exclusive operation, its verified device may outlive the normal
/// snapshot TTL: polling is deliberately paused by that same operation.
/// Nothing else (identity, host, lifecycle or connection error) is exempted.
class SessionParentsDeviceSource implements ParentsDeviceSource {
  SessionParentsDeviceSource(this.session);
  final SessionCoordinator session;
  _ParentsTransaction? _transaction;

  ParentsDevice? get _availableDevice {
    final id = session.connection.snapshot?.hardwareId ?? '';
    if (session.isDisposed ||
        !session.isForeground ||
        session.isProvisioning ||
        session.connection.error.isNotEmpty ||
        !session.robot.configured ||
        id.isEmpty) {
      return null;
    }
    return ParentsDevice(host: session.robot.host, identity: id);
  }

  bool _owns(_ParentsTransaction transaction, ParentsDevice? device) {
    // Only an in-flight exclusive operation observes this generation. Normal
    // commands can increment it without expiring a subsequent parent session.
    if (device != transaction.device ||
        session.connectionGeneration != transaction.generation) {
      transaction.revoked = true;
    }
    return !transaction.revoked;
  }

  @override
  ParentsDevice? get current {
    final device = _availableDevice, transaction = _transaction;
    if (transaction != null) {
      return _owns(transaction, device) ? device : null;
    }
    return session.connected ? device : null;
  }

  @override
  Stream<ParentsDevice?> get changes =>
      session.sessions.map((_) => current).distinct();

  static const _disconnected = ParentsFailure(
    'disconnected',
    'تغيّر الاتصال بالروبوت. أعد الاتصال ثم افتح صفحة الأهل.',
  );

  Future<void> _renewIfStale(_ParentsTransaction transaction) async {
    if (!_owns(transaction, _availableDevice)) throw _disconnected;
    if (session.connected) return;
    // GET only: normal /v1/time is intentionally blocked while KIDS is locked.
    // This refresh remains inside the exclusive operation, before polling can
    // resume. Do not apply a late response after a lifecycle/device change.
    final snapshot = await session.robot.state().catchError((Object error) {
      throw const ParentsFailure(
        'connection_unconfirmed',
        'تعذّر تأكيد اتصال الروبوت بعد الطلب. قد يكون الطلب نُفّذ؛ أعد الاتصال وتحقّق من حالته قبل إعادة المحاولة.',
      );
    });
    if (!_owns(transaction, _availableDevice) ||
        snapshot.hardwareId != transaction.device.identity) {
      transaction.revoked = true;
      throw _disconnected;
    }
    session.applySnapshot(snapshot);
  }

  @override
  Future<T> exclusive<T>(Future<T> Function() action) async {
    if (session.busy) {
      throw const ParentsFailure('app_busy', 'هناك عملية قيد التنفيذ.');
    }
    final device = current;
    if (device == null) throw _disconnected;
    var entered = false;
    try {
      return await session.runExclusive(() async {
        entered = true;
        if (_availableDevice != device || !session.connected) {
          throw _disconnected;
        }
        final transaction = _ParentsTransaction(
          device,
          session.connectionGeneration,
        );
        _transaction = transaction;
        try {
          late T result;
          Object? actionError;
          StackTrace? actionStack;
          try {
            result = await action();
          } catch (error, stack) {
            actionError = error;
            actionStack = stack;
          }
          try {
            await _renewIfStale(transaction);
          } catch (_) {
            // A cleanup read must not replace a useful original PIN/API error.
            // If the action succeeded, failed verification is an unknown result
            // and propagates instead of claiming continued connectivity.
            if (actionError == null) rethrow;
          }
          if (actionError != null) {
            Error.throwWithStackTrace(actionError, actionStack!);
          }
          return result;
        } finally {
          // Clear before runExclusive emits its final session update. A failed
          // renewal therefore invalidates access; a fresh verified read does not.
          _transaction = null;
        }
      });
    } on AppFailure catch (e) {
      if (!entered) {
        if (session.isDisposed) throw _disconnected;
        throw ParentsFailure('app_busy', e.message);
      }
      rethrow;
    }
  }
}

class _ParentsTransaction {
  _ParentsTransaction(this.device, this.generation);
  final ParentsDevice device;
  final int generation;
  bool revoked = false;
}
