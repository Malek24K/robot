import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/features/parents/domain/entities/parents_models.dart';
import 'package:vimo/features/parents/domain/usecases/parents_usecases.dart';

import 'parents_test_support.dart';

void main() {
  late FakeParentsRepository repository;
  late ParentsUseCases usecases;
  setUp(() {
    repository = FakeParentsRepository();
    usecases = ParentsUseCases(repository);
  });
  tearDown(() => repository.dispose());

  test(
    'parent PIN preserves leading zero and normalizes Arabic digits',
    () async {
      await usecases.login(' ٠١٢٣٤٥ ');
      expect(repository.loginPin, '012345');
      await usecases.login('۰۱۲۳۴۵');
      expect(repository.loginPin, '012345');
    },
  );

  test('invalid six digit PIN never reaches repository', () async {
    for (final value in ['12345', '1234567', '12345678', '12 345', 'abcdef']) {
      await expectLater(
        usecases.login(value),
        failsWith('six_digit_pin_required'),
      );
    }
    expect(repository.calls, isEmpty);
  });

  test(
    'first enrollment checks confirmation before sending physical code',
    () async {
      await expectLater(
        usecases.enroll(
          profile: const ChildProfile(name: 'ليان', age: 7),
          code: '123456',
          newPin: '012345',
          confirmation: '012346',
        ),
        failsWith('pin_mismatch'),
      );
      expect(repository.calls, isEmpty);
      await usecases.enroll(
        profile: const ChildProfile(name: '  ليان  ', age: 7),
        code: '٦٥٤٣٢١',
        newPin: '٠١٢٣٤٥',
        confirmation: '012345',
      );
      expect(repository.enrollmentCode, '654321');
      expect(repository.enrollmentPin, '012345');
      expect(repository.enrolledProfile?.name, 'ليان');
    },
  );

  test('child name limit uses UTF8 bytes and rejects control characters', () {
    final boundary = List.filled(24, 'م').join();
    expect(
      ParentsUseCases.validateProfile(
        ChildProfile(name: boundary, age: 1),
      ).name,
      boundary,
    );
    for (final name in ['${boundary}م', '', '  ', 'A\nB', 'A\u0000B']) {
      expect(
        () => ParentsUseCases.validateProfile(ChildProfile(name: name, age: 7)),
        failsWith('invalid_name'),
      );
    }
  });

  test(
    'unsupported ages and languages are rejected before remote writes',
    () async {
      for (final profile in [
        const ChildProfile(name: 'Child', age: 0),
        const ChildProfile(name: 'Child', age: 15),
        const ChildProfile(name: 'Child', age: 8, language: 'fr'),
      ]) {
        await expectLater(
          usecases.save(KidsSettings(profile: profile)),
          failsWith('invalid_profile'),
        );
      }
      expect(repository.calls, isEmpty);
    },
  );

  test('settings accept 24 hour limit and bedtime crossing midnight', () async {
    const value = KidsSettings(
      profile: ChildProfile(name: 'Child', age: 14, language: 'en'),
      dailyMinutes: 1440,
      breakMinutes: 45,
      bedtimeStart: 23 * 60,
      bedtimeEnd: 6 * 60,
      soundLevel: 2,
    );
    await usecases.save(value);
    expect(repository.savedSettings, value);
  });

  test(
    'settings reject numeric bounds and identical enabled bedtime',
    () async {
      const profile = ChildProfile(name: 'Child', age: 5);
      for (final value in [
        const KidsSettings(profile: profile, dailyMinutes: 14),
        const KidsSettings(profile: profile, dailyMinutes: 1441),
        const KidsSettings(profile: profile, breakMinutes: 29),
        const KidsSettings(profile: profile, breakMinutes: 46),
        const KidsSettings(profile: profile, bedtimeStart: -1),
        const KidsSettings(profile: profile, bedtimeEnd: 1440),
        const KidsSettings(profile: profile, soundLevel: 3),
      ]) {
        await expectLater(usecases.save(value), failsWith('invalid_settings'));
      }
      await expectLater(
        usecases.save(
          const KidsSettings(
            profile: profile,
            bedtimeStart: 600,
            bedtimeEnd: 600,
          ),
        ),
        failsWith('invalid_bedtime'),
      );
      expect(repository.calls, isEmpty);
    },
  );

  test(
    'PIN change validates both current and matching replacement PIN',
    () async {
      await expectLater(
        usecases.changePin('000000', '012345', '012346'),
        failsWith('pin_mismatch'),
      );
      await expectLater(
        usecases.changePin('12345', '012345', '012345'),
        failsWith('six_digit_pin_required'),
      );
      expect(repository.calls, isEmpty);
      await usecases.changePin('٠٠٠٠٠٠', '٠١٢٣٤٥', '012345');
      expect(repository.currentPin, '000000');
      expect(repository.newPin, '012345');
    },
  );
}
