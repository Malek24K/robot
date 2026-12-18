import 'package:equatable/equatable.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';

class FocusViewData extends Equatable {
  const FocusViewData({
    required this.focus,
    required this.remaining,
    required this.connected,
    required this.busy,
  });
  factory FocusViewData.fromSession(AppSession session) => FocusViewData(
    focus: session.focus,
    remaining: session.remainingSeconds,
    connected: session.connected,
    busy: session.busy,
  );
  final FocusState focus;
  final int remaining;
  final bool connected, busy;
  @override
  List<Object?> get props => [focus, remaining, connected, busy];
}
