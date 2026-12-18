import 'package:vimo/features/session/domain/entities/app_session.dart';

abstract interface class CloudRepository {
  AppSession get current;
  Stream<AppSession> get sessions;
  Future<void> refreshCloud({bool throwErrors = false});
  Future<void> configureCloud(String url, String key);
  Future<void> signIn(String email, String password);
  Future<bool> signUp(String name, String email, String password);
  Future<void> signOut();
  Future<void> bindCloud();
  Future<void> unbindCloud();
  Future<void> requestFriend(String code);
  Future<void> respondFriend(String id, bool accept);
  Future<void> blockFriend(String id);
  Future<void> unblockFriend(String id);
  Future<void> requestCouple(String other);
  Future<void> respondCouple(String id, bool accept);
  Future<void> removeCouple();
  Future<void> markRead(String id);
  Future<void> deleteAccount();
  Future<void> verifyCloudSignup(String email, String otp);
  Future<void> recoverCloudPassword(
    String email,
    String otp,
    String newPassword,
  );
  Future<void> sendCloudRecovery(String email);
  Future<void> resendCloudSignup(String email);
  Future<void> sendMessage(
    String recipient,
    String text,
    String style,
    String clientId, {
    bool couple = false,
    bool symbolOnly = false,
  });
}
