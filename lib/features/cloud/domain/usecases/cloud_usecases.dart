import 'package:vimo/features/cloud/domain/repositories/cloud_repository.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';

class CloudUseCases {
  const CloudUseCases(this.repository);
  final CloudRepository repository;
  AppSession get current => repository.current;
  Stream<AppSession> get sessions => repository.sessions;
  Future<void> refreshCloud({bool throwErrors = false}) =>
      repository.refreshCloud(throwErrors: throwErrors);
  Future<void> configureCloud(String url, String key) =>
      repository.configureCloud(url, key);
  Future<void> signIn(String email, String password) =>
      repository.signIn(email, password);
  Future<bool> signUp(String name, String email, String password) =>
      repository.signUp(name, email, password);
  Future<void> signOut() => repository.signOut();
  Future<void> bindCloud() => repository.bindCloud();
  Future<void> unbindCloud() => repository.unbindCloud();
  Future<void> requestFriend(String code) => repository.requestFriend(code);
  Future<void> respondFriend(String id, bool accept) =>
      repository.respondFriend(id, accept);
  Future<void> blockFriend(String id) => repository.blockFriend(id);
  Future<void> unblockFriend(String id) => repository.unblockFriend(id);
  Future<void> requestCouple(String other) => repository.requestCouple(other);
  Future<void> respondCouple(String id, bool accept) =>
      repository.respondCouple(id, accept);
  Future<void> removeCouple() => repository.removeCouple();
  Future<void> sendMessage(
    String recipient,
    String text,
    String style,
    String clientId, {
    bool couple = false,
    bool symbolOnly = false,
  }) => repository.sendMessage(
    recipient,
    text,
    style,
    clientId,
    couple: couple,
    symbolOnly: symbolOnly,
  );
  Future<void> markRead(String id) => repository.markRead(id);
  Future<void> deleteAccount() => repository.deleteAccount();
  Future<void> verifyCloudSignup(String email, String otp) =>
      repository.verifyCloudSignup(email, otp);
  Future<void> recoverCloudPassword(
    String email,
    String otp,
    String newPassword,
  ) => repository.recoverCloudPassword(email, otp, newPassword);
  Future<void> sendCloudRecovery(String email) =>
      repository.sendCloudRecovery(email);
  Future<void> resendCloudSignup(String email) =>
      repository.resendCloudSignup(email);
}
