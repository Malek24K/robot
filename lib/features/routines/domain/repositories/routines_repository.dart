import 'package:vimo/core/domain/entities/robot_models.dart';

abstract interface class RoutinesRepository {
  List<Routine> get currentRoutines;
  Future<void> saveRoutine(Routine routine);
  Future<void> removeRoutine(String id);
  Future<void> syncRoutines();
}
