import 'package:vimo/features/home/domain/entities/home_summary.dart';

abstract interface class HomeRepository {
  HomeSummary get current;
  Stream<HomeSummary> get summaries;
}
