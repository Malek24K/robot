import 'package:vimo/features/appearance/domain/usecases/appearance_usecases.dart';
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vimo/features/appearance/domain/entities/theme_preference.dart';
import 'package:vimo/features/appearance/domain/repositories/preferences_repository.dart';
import 'package:vimo/features/appearance/presentation/manager/appearance_cubit.dart';

class MemoryPreferences implements PreferencesRepository {
  ThemePreference value = ThemePreference.system;
  bool failWrites = false;
  Completer<ThemePreference>? delayedRead;
  Completer<void>? writeGate;
  final writes = <ThemePreference>[];

  @override
  Future<ThemePreference> readTheme() async =>
      delayedRead == null ? value : await delayedRead!.future;
  @override
  Future<void> saveTheme(ThemePreference preference) async {
    writes.add(preference);
    if (writeGate != null) await writeGate!.future;
    if (failWrites) throw StateError('test-only write failure');
    value = preference;
  }
}

void main() {
  blocTest<AppearanceCubit, AppearanceState>(
    'selection applies immediately, then records successful persistence',
    build: () => AppearanceCubit(AppearanceUseCases(MemoryPreferences())),
    act: (cubit) => cubit.select(ThemePreference.dark),
    expect: () => [
      const AppearanceState(
        preference: ThemePreference.dark,
        isLoaded: true,
        isSaving: true,
      ),
      const AppearanceState(preference: ThemePreference.dark, isLoaded: true),
    ],
  );

  test('late stored preference cannot overwrite a user selection', () async {
    final repository = MemoryPreferences()
      ..delayedRead = Completer<ThemePreference>();
    final cubit = AppearanceCubit(AppearanceUseCases(repository));
    final loading = cubit.load();
    await cubit.select(ThemePreference.light);
    repository.delayedRead!.complete(ThemePreference.dark);
    await loading;
    expect(cubit.state.preference, ThemePreference.light);
    expect(repository.value, ThemePreference.light);
    await cubit.close();
  });

  test(
    'rapid choices serialize writes and preserve the final preference',
    () async {
      final repository = MemoryPreferences()..writeGate = Completer<void>();
      final cubit = AppearanceCubit(AppearanceUseCases(repository));
      final first = cubit.select(ThemePreference.dark);
      final second = cubit.select(ThemePreference.light);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.preference, ThemePreference.light);
      expect(repository.writes, [ThemePreference.dark]);
      repository.writeGate!.complete();
      expect(await first, isTrue);
      expect(await second, isTrue);
      expect(repository.writes, [ThemePreference.dark, ThemePreference.light]);
      expect(repository.value, ThemePreference.light);
      expect(cubit.state.isSaving, isFalse);
      await cubit.close();
    },
  );

  test(
    'failed persistence keeps immediate appearance and reports failure',
    () async {
      final repository = MemoryPreferences()..failWrites = true;
      final cubit = AppearanceCubit(AppearanceUseCases(repository));
      expect(await cubit.select(ThemePreference.dark), isFalse);
      expect(cubit.state.preference, ThemePreference.dark);
      expect(cubit.state.saveError, isNotEmpty);
      expect(cubit.state.isSaving, isFalse);
      await cubit.close();
    },
  );

  test('a pending load does not emit after the cubit closes', () async {
    final repository = MemoryPreferences()
      ..delayedRead = Completer<ThemePreference>();
    final cubit = AppearanceCubit(AppearanceUseCases(repository));
    final loading = cubit.load();
    await cubit.close();
    repository.delayedRead!.complete(ThemePreference.dark);
    await expectLater(loading, completes);
  });
}
