import 'package:vimo/features/home/domain/entities/home_summary.dart';
import 'package:vimo/features/session/domain/repositories/app_repository.dart';
import '../models/home_summary_model.dart';

/// Read-only feature projection. Ordinary polling timestamps never cause a new
/// home summary; a genuine statistic, connection or countdown change does.
final class HomeDataSource {
  const HomeDataSource(this.session);
  final AppRepository session;
  HomeSummary get current => HomeSummaryModel.fromSession(session.current);
  Stream<HomeSummary> get summaries =>
      session.sessions.map(HomeSummaryModel.fromSession).distinct();
}
