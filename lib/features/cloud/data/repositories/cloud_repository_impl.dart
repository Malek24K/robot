import 'package:vimo/core/utils.dart';
import 'package:vimo/core/rendering/oled_renderer.dart';
import 'package:vimo/features/cloud/domain/repositories/cloud_repository.dart';
import 'package:vimo/features/session/data/datasources/session_coordinator.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import '../datasources/cloud_data_source.dart';

/// Coordinates cloud account/contact/message workflows, OLED encoding and the
/// robot/cloud binding transaction. Never nests another repository's lock.
final class CloudRepositoryImpl implements CloudRepository {
  const CloudRepositoryImpl(this.session, this.source);
  final SessionCoordinator session;
  final CloudDataSource source;
  @override
  AppSession get current => session.current;
  @override
  Stream<AppSession> get sessions => session.sessions;
  Future<T> _exclusive<T>(Future<T> Function() action) =>
      session.runExclusive(() async {
        try {
          return await action();
        } finally {
          source.publish();
        }
      });
  Future<void> _confirmedState() async =>
      session.applySnapshot(await session.robot.state());
  @override
  Future<void> refreshCloud({bool throwErrors = false}) =>
      source.refreshCloud(throwErrors: throwErrors);
  @override
  Future<void> configureCloud(String url, String key) =>
      _exclusive(() => _configureCloud(url, key));
  @override
  Future<void> signIn(String email, String password) =>
      _exclusive(() => _signIn(email, password));
  @override
  Future<bool> signUp(String name, String email, String password) =>
      _exclusive(() => _signUp(name, email, password));
  @override
  Future<void> signOut() => _exclusive(() => _signOut());
  @override
  Future<void> bindCloud() => _exclusive(() => _bindCloud());
  @override
  Future<void> unbindCloud() => _exclusive(() => _unbindCloud());
  @override
  Future<void> requestFriend(String code) =>
      _exclusive(() => _requestFriend(code));
  @override
  Future<void> respondFriend(String id, bool accept) =>
      _exclusive(() => _respondFriend(id, accept));
  @override
  Future<void> blockFriend(String id) => _exclusive(() => _blockFriend(id));
  @override
  Future<void> unblockFriend(String id) => _exclusive(() => _unblockFriend(id));
  @override
  Future<void> requestCouple(String other) =>
      _exclusive(() => _requestCouple(other));
  @override
  Future<void> respondCouple(String id, bool accept) =>
      _exclusive(() => _respondCouple(id, accept));
  @override
  Future<void> removeCouple() => _exclusive(() => _removeCouple());
  @override
  Future<void> markRead(String id) => _exclusive(() => _markRead(id));
  @override
  Future<void> deleteAccount() => _exclusive(() => _deleteAccount());
  @override
  Future<void> verifyCloudSignup(String email, String otp) =>
      _exclusive(() => _verifyCloudSignup(email, otp));
  @override
  Future<void> recoverCloudPassword(
    String email,
    String otp,
    String newPassword,
  ) => _exclusive(() => _recoverCloudPassword(email, otp, newPassword));
  @override
  Future<void> sendCloudRecovery(String email) =>
      _exclusive(() => _sendCloudRecovery(email));
  @override
  Future<void> resendCloudSignup(String email) =>
      _exclusive(() => _resendCloudSignup(email));
  @override
  Future<void> sendMessage(
    String recipient,
    String text,
    String style,
    String clientId, {
    bool couple = false,
    bool symbolOnly = false,
  }) => _exclusive(
    () => _sendMessage(
      recipient,
      text,
      style,
      clientId,
      couple: couple,
      symbolOnly: symbolOnly,
    ),
  );

  Future<void> _configureCloud(String url, String key) async {
    await source.api.configure(url, key);
    session.cloud.dashboard = {};
    session.cloud.error = '';
    source.publish();
  }

  Future<void> _signIn(String email, String password) async {
    await source.api.signIn(email, password);
    await refreshCloud(throwErrors: true);
    source.publish();
  }

  Future<bool> _signUp(String name, String email, String password) async {
    if (name.trim().isEmpty || password.length < 8)
      throw const AppFailure('أدخل اسمك وكلمة مرور من 8 خانات على الأقل.');
    final loggedIn = await source.api.signUp(name, email, password);
    if (loggedIn) await refreshCloud(throwErrors: true);
    source.publish();
    return loggedIn;
  }

  Future<void> _signOut() async {
    try {
      await source.api.signOut();
    } finally {
      session.cloud.dashboard = {};
      session.cloud.error = '';
      source.publish();
    }
  }

  Future<void> _bindCloud() async {
    session.requireConnection();
    if (!source.api.signedIn)
      throw const AppFailure('سجّل دخول حساب الرسائل أولاً.');
    final secret = secretHex();
    final registered = await source.api.registerRobot(
      session.local.profile.name,
      secret,
    );
    final id = registered['device_id'];
    if (id is! String)
      throw const AppFailure('لم ترجع السحابة معرّفاً صالحاً للروبوت.');
    try {
      await session.robot.setCloud(
        url: source.api.url,
        publicKey: source.api.publicKey,
        deviceId: id,
        secret: secret,
      );
    } catch (e) {
      throw AppFailure(
        'سُجّل الربط سحابياً لكن لم تصل بياناته للروبوت. أعد الربط: ${errorText(e)}',
      );
    }
    await _confirmedState();
    await refreshCloud();
  }

  Future<void> _unbindCloud() async {
    // Revoke the cloud credential first, including when the hardware is offline.
    await source.api.removeRobot();
    if (session.connected) await session.robot.clearCloud();
    await refreshCloud();
    if (session.connected) await _confirmedState();
  }

  Future<void> _requestFriend(String code) async {
    await source.api.requestFriend(code);
    await refreshCloud(throwErrors: true);
  }

  Future<void> _respondFriend(String id, bool accept) async {
    await source.api.respondFriend(id, accept);
    await refreshCloud(throwErrors: true);
  }

  Future<void> _blockFriend(String id) async {
    await source.api.blockFriend(id);
    await refreshCloud(throwErrors: true);
  }

  Future<void> _unblockFriend(String id) async {
    await source.api.unblockFriend(id);
    await refreshCloud(throwErrors: true);
  }

  Future<void> _requestCouple(String other) async {
    await source.api.requestCouple(other);
    await refreshCloud(throwErrors: true);
  }

  Future<void> _respondCouple(String id, bool accept) async {
    await source.api.respondCouple(id, accept);
    await refreshCloud(throwErrors: true);
  }

  Future<void> _removeCouple() async {
    await source.api.removeCouple();
    await refreshCloud(throwErrors: true);
  }

  Future<void> _sendMessage(
    String recipient,
    String text,
    String style,
    String clientId, {
    bool couple = false,
    bool symbolOnly = false,
  }) async {
    if (text.trim().isEmpty || text.trim().runes.length > 280)
      throw const AppFailure('الرسالة من حرف واحد إلى 280 حرفاً.');
    final frames = symbolOnly
        ? [await OledRenderer.symbol(style)]
        : await OledRenderer.textFrames(text);
    await source.api.sendMessage(
      recipient,
      text,
      style,
      clientId,
      frames,
      couple: couple,
    );
    await refreshCloud(throwErrors: true);
  }

  Future<void> _markRead(String id) async {
    await source.api.markRead(id);
    await refreshCloud();
  }

  Future<void> _deleteAccount() async {
    await source.api.deleteAccount();
    session.cloud.dashboard = {};
    session.cloud.error = '';
    source.publish();
  }

  Future<void> _verifyCloudSignup(String email, String otp) async {
    await source.api.verifySignup(email, otp);
    await refreshCloud(throwErrors: true);
    source.publish();
  }

  Future<void> _recoverCloudPassword(
    String email,
    String otp,
    String newPassword,
  ) async {
    await source.api.recoverPassword(email, otp, newPassword);
    await refreshCloud(throwErrors: true);
    source.publish();
  }

  Future<void> _sendCloudRecovery(String email) async {
    await source.api.sendRecovery(email);
    source.publish();
  }

  Future<void> _resendCloudSignup(String email) async {
    await source.api.resendSignup(email);
    source.publish();
  }
}
