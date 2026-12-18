import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/features/session/domain/repositories/app_repository.dart';
import '../datasources/session_data_source.dart';

final class AppRepositoryImpl implements AppRepository {
  const AppRepositoryImpl(this.source);
  final SessionDataSource source;
  @override
  AppSession get current => source.current;
  @override
  Stream<AppSession> get sessions => source.sessions;
  @override
  Future<void> initialize() => source.initialize();
  @override
  void setForeground(bool value) => source.setForeground(value);
  @override
  void setProvisioning(bool value, {bool notify = true}) =>
      source.setProvisioning(value, notify: notify);
  @override
  Future<void> dispose() => source.dispose();
}
