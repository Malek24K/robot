import 'package:equatable/equatable.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
export 'package:vimo/features/session/domain/entities/app_session.dart';

class AppState extends Equatable {
  const AppState(this.session);
  final AppSession session;
  @override
  List<Object?> get props => [session];
}
