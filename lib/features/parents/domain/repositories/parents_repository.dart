import '../entities/parents_models.dart';

typedef ParentsRepositoryFactory = ParentsRepository Function();

abstract interface class ParentsRepository {
  Stream<ParentsAccessEvent> get accessChanges;
  Future<ParentsStatus> status();
  Future<ParentsSnapshot> login(String pin);
  Future<ParentsSnapshot> enroll({
    required ChildProfile profile,
    required String code,
    required String pin,
  });
  Future<ParentsSnapshot> refresh();
  Future<ParentsSnapshot> save(KidsSettings settings);
  Future<ParentsSnapshot> setActive(bool active);
  Future<ParentsSnapshot> syncClock();
  Future<ParentsSnapshot> changePin(String currentPin, String newPin);
  Future<void> lock();
  Future<void> dispose();
}
