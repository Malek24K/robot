import 'package:vimo/features/routines/domain/repositories/routines_repository.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/utils.dart';

class RoutinesUseCases {
  const RoutinesUseCases(this.repository);
  final RoutinesRepository repository;
  Future<void> saveRoutine(Routine routine) async {
    if (routine.title.trim().isEmpty ||
        routine.title.runes.length > 40 ||
        routine.minute < 0 ||
        routine.minute > 1439 ||
        routine.days < 1 ||
        routine.days > 127 ||
        !routineNames.containsKey(routine.action)) {
      throw const AppFailure('أكمل اسم الروتين وأيامه ووقته.');
    }
    if (!repository.currentRoutines.any((r) => r.id == routine.id) &&
        repository.currentRoutines.length >= 6)
      throw const AppFailure('الحد الأقصى 6 مواعيد على الروبوت.');
    return repository.saveRoutine(routine);
  }

  Future<void> removeRoutine(String id) => repository.removeRoutine(id);
  Future<void> syncRoutines() => repository.syncRoutines();
}
