import 'package:vimo/features/focus/domain/repositories/focus_repository.dart';
import 'package:vimo/core/utils.dart';

class FocusUseCases {
  const FocusUseCases(this.repository);
  final FocusRepository repository;
  Future<void> startFocus(
    String title,
    int focusMinutes,
    int breakMinutes,
  ) async {
    if (focusMinutes < 1 ||
        focusMinutes > 120 ||
        breakMinutes < 0 ||
        breakMinutes > 60 ||
        title.trim().runes.length > 40) {
      throw const AppFailure(
        'مدّة التركيز من 1 إلى 120 دقيقة، والاستراحة حتى 60 دقيقة.',
      );
    }
    return repository.startFocus(title, focusMinutes, breakMinutes);
  }

  Future<void> controlFocus(String action) async {
    if (!const {'pause', 'resume', 'cancel'}.contains(action))
      throw const AppFailure('أمر جلسة غير صالح.');
    return repository.controlFocus(action);
  }
}
