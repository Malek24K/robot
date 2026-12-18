import 'package:vimo/features/session/domain/repositories/app_repository.dart';
import 'package:vimo/features/connection/domain/usecases/connection_usecases.dart';
import 'package:vimo/features/focus/domain/usecases/focus_usecases.dart';
import 'package:vimo/features/routines/domain/usecases/routines_usecases.dart';
import 'package:vimo/features/robot/domain/usecases/robot_usecases.dart';
import 'package:vimo/features/cloud/domain/usecases/cloud_usecases.dart';
import 'package:vimo/features/home/domain/usecases/home_usecases.dart';

class AppUseCases {
  const AppUseCases(
    this.repository, {
    required this.connection,
    required this.focus,
    required this.routines,
    required this.robot,
    required this.cloud,
    required this.home,
  });
  final AppRepository repository;
  final ConnectionUseCases connection;
  final FocusUseCases focus;
  final RoutinesUseCases routines;
  final RobotUseCases robot;
  final CloudUseCases cloud;
  final HomeUseCases home;
}
