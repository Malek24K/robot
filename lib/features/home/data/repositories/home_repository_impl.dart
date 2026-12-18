import 'package:vimo/features/home/domain/entities/home_summary.dart';
import 'package:vimo/features/home/domain/repositories/home_repository.dart';
import 'package:vimo/features/session/domain/repositories/app_repository.dart';
import '../datasources/home_data_source.dart';

final class HomeRepositoryImpl implements HomeRepository {
  HomeRepositoryImpl(AppRepository session) : source = HomeDataSource(session);
  final HomeDataSource source;
  @override
  HomeSummary get current => source.current;
  @override
  Stream<HomeSummary> get summaries => source.summaries;
}
