/// UI feedback port shared by buttons and sheets. Widgets do not depend on
/// the application's state manager or a concrete feature implementation.
abstract interface class ActionRunner {
  Future<String?> perform(Future<void> Function() action);
}
