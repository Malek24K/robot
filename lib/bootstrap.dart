import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/features/session/data/datasources/session_data_source.dart';
import 'package:vimo/core/storage/app_storage.dart';
import 'package:vimo/features/session/data/repositories/app_repository_impl.dart';
import 'package:vimo/features/appearance/data/repositories/preferences_repository_impl.dart';
import 'package:vimo/features/appearance/data/datasources/appearance_local_data_source.dart';
import 'package:vimo/features/appearance/domain/usecases/appearance_usecases.dart';
import 'package:vimo/features/connection/data/datasources/connection_data_source.dart';
import 'package:vimo/features/connection/data/repositories/connection_repository_impl.dart';
import 'package:vimo/features/connection/domain/repositories/connection_repository.dart';
import 'package:vimo/features/connection/domain/usecases/connection_usecases.dart';
import 'package:vimo/features/cloud/data/datasources/cloud_data_source.dart';
import 'package:vimo/features/cloud/data/repositories/cloud_repository_impl.dart';
import 'package:vimo/features/cloud/domain/usecases/cloud_usecases.dart';
import 'package:vimo/features/focus/data/repositories/focus_repository_impl.dart';
import 'package:vimo/features/focus/domain/usecases/focus_usecases.dart';
import 'package:vimo/features/routines/data/repositories/routines_repository_impl.dart';
import 'package:vimo/features/routines/domain/usecases/routines_usecases.dart';
import 'package:vimo/features/robot/data/repositories/robot_repository_impl.dart';
import 'package:vimo/features/robot/domain/usecases/robot_usecases.dart';
import 'package:vimo/features/home/data/repositories/home_repository_impl.dart';
import 'package:vimo/features/home/domain/usecases/home_usecases.dart';
import 'package:vimo/features/pairing/data/repositories/softap_pairing_repository.dart';
import 'package:vimo/features/firmware/data/repositories/firmware_repository_impl.dart';
import 'package:vimo/features/session/domain/repositories/app_repository.dart';
import 'package:vimo/features/appearance/domain/repositories/preferences_repository.dart';
import 'package:vimo/features/pairing/domain/repositories/pairing_repository.dart';
import 'package:vimo/features/firmware/domain/repositories/firmware_repository.dart';
import 'package:vimo/features/session/domain/usecases/app_usecases.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/features/session/presentation/manager/navigation_cubit.dart';
import 'package:vimo/features/session/presentation/screens/vimo_app.dart';
import 'package:vimo/features/appearance/presentation/manager/appearance_cubit.dart';
import 'package:vimo/features/shop/data/datasources/platform_shop_gateway.dart';
import 'package:vimo/features/shop/data/repositories/shop_repository_impl.dart';
import 'package:vimo/features/shop/domain/repositories/shop_repository.dart';
import 'package:vimo/features/shop/domain/usecases/shop_usecases.dart';
import 'package:vimo/features/shop/presentation/manager/shop_cubit.dart';

/// Sole composition root. Concrete Data implementations are wired to inward
/// Domain contracts here. Each transient setup/update flow owns its repository.
class VimoBootstrap extends StatefulWidget {
  const VimoBootstrap({super.key});
  @override
  State<VimoBootstrap> createState() => _VimoBootstrapState();
}

class _VimoBootstrapState extends State<VimoBootstrap> {
  late final AppStorage _storage = AppStorage();
  late final SessionDataSource _source = SessionDataSource(storage: _storage);
  late final ConnectionDataSource _connectionSource = ConnectionDataSource(
    _source,
  );
  late final CloudDataSource _cloudSource = CloudDataSource(_source);
  late final AppRepository _repository = AppRepositoryImpl(_source);
  late final ConnectionRepository _connection = ConnectionRepositoryImpl(
    _source,
    _connectionSource,
  );
  late final PreferencesRepository _preferences = PreferencesRepositoryImpl(
    AppearanceLocalDataSource(_storage),
  );
  late final AppUseCases _useCases = AppUseCases(
    _repository,
    connection: ConnectionUseCases(_connection),
    focus: FocusUseCases(FocusRepositoryImpl(_source)),
    routines: RoutinesUseCases(RoutinesRepositoryImpl(_source)),
    robot: RobotUseCases(RobotRepositoryImpl(_source)),
    cloud: CloudUseCases(CloudRepositoryImpl(_source, _cloudSource)),
    home: HomeUseCases(HomeRepositoryImpl(_repository)),
  );

  @override
  void initState() {
    super.initState();
    _source.attach(connection: _connectionSource, cloud: _cloudSource);
  }

  @override
  void dispose() {
    unawaited(_repository.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiRepositoryProvider(
    providers: [
      RepositoryProvider<AppRepository>.value(value: _repository),
      RepositoryProvider<ConnectionRepository>.value(value: _connection),
      RepositoryProvider<PreferencesRepository>.value(value: _preferences),
      RepositoryProvider<PairingRepositoryFactory>.value(
        value: () => SoftApPairingRepository(),
      ),
      RepositoryProvider<FirmwareRepositoryFactory>.value(
        value: () => FirmwareRepositoryImpl(_source, _connectionSource),
      ),
      RepositoryProvider<ShopRepositoryFactory>.value(
        value: () => ShopRepositoryImpl(gateway: PlatformShopGateway()),
      ),
    ],
    child: MultiBlocProvider(
      providers: [
        BlocProvider<AppBloc>(
          lazy: false,
          create: (_) => AppBloc(_useCases)..initialize(),
        ),
        BlocProvider<AppearanceCubit>(
          lazy: false,
          create: (_) =>
              AppearanceCubit(AppearanceUseCases(_preferences))..load(),
        ),
        BlocProvider<NavigationCubit>(create: (_) => NavigationCubit()),
        BlocProvider<ShopCubit>(
          create: (context) =>
              ShopCubit(ShopUseCases(context.read<ShopRepositoryFactory>()()))
                ..initialize(),
        ),
      ],
      child: const VimoApp(),
    ),
  );
}
