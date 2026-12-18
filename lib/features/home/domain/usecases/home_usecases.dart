import 'package:vimo/features/home/domain/entities/home_summary.dart';
import 'package:vimo/features/home/domain/repositories/home_repository.dart';

final class HomeUseCases {
  const HomeUseCases(this.repository);
  final HomeRepository repository;
  HomeSummary get current => repository.current;
  Stream<HomeSummary> get summaries => repository.summaries;
}
