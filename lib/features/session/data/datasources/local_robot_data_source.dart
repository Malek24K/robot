import 'package:vimo/core/storage/app_storage.dart';
import 'package:vimo/features/session/data/models/local_robot_record.dart';

final class LocalRobotDataSource {
  const LocalRobotDataSource(this.storage);
  final AppStorage storage;
  Future<LocalRobotRecord> read() async =>
      LocalRobotRecord.fromJson(await storage.readJson('local'));
  Future<void> save(LocalRobotRecord value) =>
      storage.writeJson('local', value.toJson());
}
