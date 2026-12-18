import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/features/appearance/domain/entities/theme_preference.dart';
import 'package:vimo/features/appearance/domain/usecases/appearance_usecases.dart';

export 'package:vimo/features/appearance/domain/entities/theme_preference.dart';

class AppearanceState extends Equatable {
  const AppearanceState({
    this.preference = ThemePreference.system,
    this.isLoaded = false,
    this.isSaving = false,
    this.saveError = '',
  });
  final ThemePreference preference;
  final bool isLoaded, isSaving;
  final String saveError;

  ThemeMode get themeMode => switch (preference) {
    ThemePreference.light => ThemeMode.light,
    ThemePreference.dark => ThemeMode.dark,
    ThemePreference.system => ThemeMode.system,
  };

  @override
  List<Object?> get props => [preference, isLoaded, isSaving, saveError];
}

class AppearanceCubit extends Cubit<AppearanceState> {
  AppearanceCubit(this._useCases) : super(const AppearanceState());
  final AppearanceUseCases _useCases;
  Future<void> _pendingWrite = Future<void>.value();
  int _selectionRevision = 0;

  Future<void> load() async {
    final revision = _selectionRevision;
    try {
      final preference = await _useCases.readTheme();
      if (isClosed || revision != _selectionRevision) return;
      emit(AppearanceState(preference: preference, isLoaded: true));
    } catch (_) {
      if (isClosed || revision != _selectionRevision) return;
      // Missing optional preferences must not block connection to the robot.
      emit(AppearanceState(preference: state.preference, isLoaded: true));
    }
  }

  /// Apply immediately, then serialize disk writes so the last choice wins.
  /// The result belongs to this selection; stale writes never replace new UI.
  Future<bool> select(ThemePreference preference) async {
    if (isClosed) return false;
    final revision = ++_selectionRevision;
    emit(
      AppearanceState(preference: preference, isLoaded: true, isSaving: true),
    );
    var saved = true;
    final write = _pendingWrite.then((_) async {
      try {
        await _useCases.saveTheme(preference);
      } catch (_) {
        saved = false;
      }
    });
    _pendingWrite = write;
    await write;
    if (!isClosed && revision == _selectionRevision) {
      emit(
        AppearanceState(
          preference: preference,
          isLoaded: true,
          saveError: saved
              ? ''
              : 'تغيّر المظهر الآن، لكن تعذّر حفظه للمرة القادمة.',
        ),
      );
    }
    return saved;
  }
}
