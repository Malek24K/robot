import 'dart:convert';
import '../entities/parents_models.dart';
import '../repositories/parents_repository.dart';

class ParentsUseCases {
  const ParentsUseCases(this.repository);
  final ParentsRepository repository;

  static String normalizeDigits(String value) => String.fromCharCodes(
    value.runes.map(
      (r) => r >= 0x660 && r <= 0x669
          ? r - 0x660 + 48
          : r >= 0x6f0 && r <= 0x6f9
          ? r - 0x6f0 + 48
          : r,
    ),
  );

  static String pin(String value) {
    final normalized = normalizeDigits(value.trim());
    if (!RegExp(r'^[0-9]{6}$').hasMatch(normalized)) {
      throw const ParentsFailure(
        'six_digit_pin_required',
        'أدخل رمزًا من ستة أرقام.',
      );
    }
    return normalized;
  }

  static ChildProfile validateProfile(ChildProfile profile) {
    final name = profile.name.trim();
    if (name.isEmpty ||
        utf8.encode(name).length > 48 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(name)) {
      throw const ParentsFailure(
        'invalid_name',
        'اكتب اسمًا قصيرًا في سطر واحد، بحد أقصى 48 بايت (نحو 24 حرفًا عربيًا).',
      );
    }
    if (profile.age < 1 ||
        profile.age > 14 ||
        !const ['ar', 'en'].contains(profile.language)) {
      throw const ParentsFailure(
        'invalid_profile',
        'العمر من 1 إلى 14 سنة، واللغة عربية أو إنجليزية.',
      );
    }
    return ChildProfile(
      name: name,
      age: profile.age,
      language: profile.language,
    );
  }

  Future<ParentsStatus> status() => repository.status();
  Future<ParentsSnapshot> login(String value) async =>
      repository.login(pin(value));
  Future<ParentsSnapshot> enroll({
    required ChildProfile profile,
    required String code,
    required String newPin,
    required String confirmation,
  }) async {
    final value = pin(newPin);
    if (value != pin(confirmation)) {
      throw const ParentsFailure('pin_mismatch', 'تأكيد رمز الأهل غير مطابق.');
    }
    return repository.enroll(
      profile: validateProfile(profile),
      code: pin(code),
      pin: value,
    );
  }

  Future<ParentsSnapshot> refresh() => repository.refresh();
  Future<ParentsSnapshot> save(KidsSettings settings) async {
    final profile = validateProfile(settings.profile);
    if (settings.dailyMinutes < 15 ||
        settings.dailyMinutes > 1440 ||
        settings.breakMinutes < 30 ||
        settings.breakMinutes > 45 ||
        settings.bedtimeStart < 0 ||
        settings.bedtimeStart > 1439 ||
        settings.bedtimeEnd < 0 ||
        settings.bedtimeEnd > 1439 ||
        settings.soundLevel < 0 ||
        settings.soundLevel > 2) {
      throw const ParentsFailure(
        'invalid_settings',
        'راجع حدود الوقت والصوت قبل الحفظ.',
      );
    }
    if (settings.bedtimeEnabled &&
        settings.bedtimeStart == settings.bedtimeEnd) {
      throw const ParentsFailure(
        'invalid_bedtime',
        'بداية وقت النوم ونهايته يجب أن تكونا مختلفتين.',
      );
    }
    return repository.save(
      KidsSettings(
        profile: profile,
        dailyMinutes: settings.dailyMinutes,
        breakMinutes: settings.breakMinutes,
        bedtimeEnabled: settings.bedtimeEnabled,
        bedtimeStart: settings.bedtimeStart,
        bedtimeEnd: settings.bedtimeEnd,
        soundLevel: settings.soundLevel,
      ),
    );
  }

  Future<ParentsSnapshot> setActive(bool value) => repository.setActive(value);
  Future<ParentsSnapshot> syncClock() => repository.syncClock();
  Future<ParentsSnapshot> changePin(
    String current,
    String next,
    String confirmation,
  ) async {
    final value = pin(next);
    if (value != pin(confirmation)) {
      throw const ParentsFailure(
        'pin_mismatch',
        'تأكيد الرمز الجديد غير مطابق.',
      );
    }
    return repository.changePin(pin(current), value);
  }

  Future<void> lock() => repository.lock();
  Future<void> dispose() => repository.dispose();
}
