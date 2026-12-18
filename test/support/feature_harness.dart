// Test-only convenience port: production repositories remain feature-specific.
import 'package:vimo/features/session/domain/repositories/app_repository.dart';
import 'package:vimo/features/session/domain/usecases/app_usecases.dart';
import 'package:vimo/features/connection/domain/repositories/connection_repository.dart';
import 'package:vimo/features/connection/domain/usecases/connection_usecases.dart';
import 'package:vimo/features/focus/domain/repositories/focus_repository.dart';
import 'package:vimo/features/focus/domain/usecases/focus_usecases.dart';
import 'package:vimo/features/routines/domain/repositories/routines_repository.dart';
import 'package:vimo/features/routines/domain/usecases/routines_usecases.dart';
import 'package:vimo/features/robot/domain/repositories/robot_repository.dart';
import 'package:vimo/features/robot/domain/usecases/robot_usecases.dart';
import 'package:vimo/features/cloud/domain/repositories/cloud_repository.dart';
import 'package:vimo/features/cloud/domain/usecases/cloud_usecases.dart';
import 'package:vimo/features/home/data/repositories/home_repository_impl.dart';
import 'package:vimo/features/home/domain/usecases/home_usecases.dart';

abstract interface class AllTestRepositories
    implements
        AppRepository,
        ConnectionRepository,
        FocusRepository,
        RoutinesRepository,
        RobotRepository,
        CloudRepository {}

AppUseCases makeTestUseCases(AllTestRepositories repository) => AppUseCases(
  repository,
  connection: ConnectionUseCases(repository),
  focus: FocusUseCases(repository),
  routines: RoutinesUseCases(repository),
  robot: RobotUseCases(repository),
  cloud: CloudUseCases(repository),
  home: HomeUseCases(HomeRepositoryImpl(repository)),
);
