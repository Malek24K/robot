abstract interface class FocusRepository {
  Future<void> startFocus(String title, int focusMinutes, int breakMinutes);
  Future<void> controlFocus(String action);
}
