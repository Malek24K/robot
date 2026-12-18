import '../../domain/entities/parents_models.dart';

const _invalid = ParentsFailure(
  'invalid_response',
  'وصل رد غير متوافق من لوحة الأهل على فيمو.',
);

Map<String, dynamic> _object(Object? value) {
  if (value is! Map<String, dynamic>) throw _invalid;
  return value;
}

String _string(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value is! String) throw _invalid;
  return value;
}

int _integer(Map<String, dynamic> map, String key, int min, int max) {
  final value = map[key];
  if (value is! int || value < min || value > max) throw _invalid;
  return value;
}

bool _boolean(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value is! bool) throw _invalid;
  return value;
}

abstract final class ParentsMapper {
  static ParentsStatus status(Map<String, dynamic> value) => ParentsStatus(
    configured: _boolean(value, 'configured'),
    active: _boolean(value, 'active'),
    parentWindow: _boolean(value, 'parent_window'),
    lockedReason: _string(value, 'locked_reason'),
  );

  static ParentsSnapshot snapshot(Map<String, dynamic> value) {
    final s = _object(value['settings']), p = _object(value['progress']);
    final language = _string(s, 'language');
    if (!const ['ar', 'en'].contains(language)) throw _invalid;
    return ParentsSnapshot(
      settings: KidsSettings(
        profile: ChildProfile(
          name: _string(s, 'name'),
          age: _integer(s, 'age', 1, 14),
          language: language,
        ),
        dailyMinutes: _integer(s, 'daily_minutes', 15, 1440),
        breakMinutes: _integer(s, 'break_minutes', 30, 45),
        bedtimeEnabled: _boolean(s, 'bedtime_enabled'),
        bedtimeStart: _integer(s, 'bedtime_start', 0, 1439),
        bedtimeEnd: _integer(s, 'bedtime_end', 0, 1439),
        soundLevel: _integer(s, 'sound_level', 0, 2),
      ),
      active: _boolean(value, 'active'),
      lockedReason: _string(value, 'locked_reason'),
      remainingSeconds: _integer(value, 'remaining_seconds', 0, 86400),
      passiveBuzzer: _boolean(value, 'passive_buzzer'),
      breakDurationSeconds: _integer(value, 'break_duration_seconds', 1, 86400),
      progress: KidsProgress(
        xp: _integer(p, 'xp', 0, 0xffffffff),
        level: _integer(p, 'level', 0, 65535),
        badges: _integer(p, 'badges', 0, 0xffffffff),
        chapter: _integer(p, 'chapter', 0, 65535),
      ),
    );
  }

  static Map<String, Object> profile(ChildProfile value, String bitmap) => {
    'name': value.name,
    'age': value.age,
    'language': value.language,
    'name_bitmap': bitmap,
  };
  static Map<String, Object> settings(KidsSettings value, String bitmap) => {
    ...profile(value.profile, bitmap),
    'daily_minutes': value.dailyMinutes,
    'break_minutes': value.breakMinutes,
    'bedtime_enabled': value.bedtimeEnabled,
    'bedtime_start': value.bedtimeStart,
    'bedtime_end': value.bedtimeEnd,
    'sound_level': value.soundLevel,
  };
}

ParentsFailure parentsApiFailure(String code, {int retryAfterSeconds = 0}) {
  final message = switch (code) {
    'unsupported' =>
      'نسخة فيمو المتصلة لا تحتوي وضع KIDS. ثبّت فيرموير KIDS المرفق ثم أعد المحاولة.',
    'parent_login_required' =>
      'انتهت جلسة الأهل أو فُتحت جلسة أخرى. أدخل رمز الأهل مجددًا.',
    'incorrect_pin' => 'رمز الأهل غير صحيح.',
    'incorrect_setup_code' =>
      'رمز الشاشة غير صحيح. استخدم رمز KIDS الظاهر حاليًا.',
    'physical_setup_required' =>
      'افتح إعداد KIDS من الروبوت أولًا، ثم أدخل رمز الشاشة الجديد.',
    'already_configured' =>
      'تم إعداد الأهل سابقًا. حدّث الحالة ثم سجّل الدخول برمز الأهل.',
    'not_configured' =>
      'لم يُنشأ ملف الأهل بعد. حدّث الحالة وابدأ الإعداد الأول.',
    'home_network_only' =>
      'ارجع إلى شبكة البيت بعد إتمام ربط فيمو؛ إعدادات الأهل تعمل عليها فقط.',
    'authentication_in_progress' =>
      'يجري فيمو التحقق من طلب سابق. انتظر قليلًا ثم حاول مجددًا.',
    'robot_busy' =>
      'أوقف جلسة التركيز وأكمل إعداد الشبكة أو التحديث قبل تشغيل KIDS.',
    'try_later' =>
      'توقّف التحقق مؤقتًا لحماية رمز الأهل. حاول بعد $retryAfterSeconds ثانية.',
    'storage_unavailable' =>
      'تعذّر حفظ الإعدادات في ذاكرة فيمو. لم نؤكد نجاح العملية.',
    'crypto_unavailable' => 'تعذّر إكمال التحقق على فيمو. أعد المحاولة لاحقًا.',
    'authentication_timeout' =>
      'انتهت مهلة تحقق فيمو. حدّث الحالة قبل محاولة أخرى.',
    'request_not_found' =>
      'لم تعد نتيجة التحقق متاحة. حدّث الحالة ثم سجّل الدخول.',
    'six_digit_pin_required' => 'رمز الأهل يجب أن يكون ستة أرقام.',
    'invalid_input' => 'رفض فيمو إحدى القيم. راجع الحقول وحدودها.',
    'invalid_response' => 'وصل رد غير متوافق من لوحة الأهل على فيمو.',
    'cancelled' => 'أُغلقت جلسة الأهل.',
    'disconnected' => 'اربط فيمو على شبكة البيت لفتح لوحة الأهل.',
    'network' =>
      'تعذّر الوصول إلى فيمو. تأكد من وجود الهاتف والروبوت على الشبكة نفسها.',
    'timeout' =>
      'لم يصل تأكيد فيمو. قد يكون نفّذ الطلب؛ حدّث الحالة قبل إعادة المحاولة.',
    _ => 'لم يؤكد فيمو تنفيذ العملية. حدّث الحالة ثم حاول مجددًا.',
  };
  return ParentsFailure(code, message, retryAfterSeconds: retryAfterSeconds);
}
