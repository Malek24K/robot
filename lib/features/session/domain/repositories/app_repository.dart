import 'package:vimo/features/session/domain/entities/app_session.dart';

/// Application lifecycle and immutable session observation only.
/// Feature commands belong to their own repository ports.
abstract interface class AppRepository {
  AppSession get current;
  Stream<AppSession> get sessions;
  Future<void> initialize();
  void setForeground(bool value);
  void setProvisioning(bool value, {bool notify = true});
  Future<void> dispose();
}
