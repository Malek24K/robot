import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class FocusDraftState extends Equatable {
  const FocusDraftState({
    this.title = '',
    this.minutes = '25',
    this.breakMinutes = '5',
  });
  final String title, minutes, breakMinutes;
  int? get focusValue => int.tryParse(minutes);
  int? get breakValue => int.tryParse(breakMinutes);
  bool get validDuration =>
      focusValue != null && focusValue! >= 1 && focusValue! <= 120;
  bool get valid =>
      validDuration &&
      breakValue != null &&
      breakValue! >= 0 &&
      breakValue! <= 60 &&
      title.trim().runes.length <= 40;
  FocusDraftState copyWith({
    String? title,
    String? minutes,
    String? breakMinutes,
  }) => FocusDraftState(
    title: title ?? this.title,
    minutes: minutes ?? this.minutes,
    breakMinutes: breakMinutes ?? this.breakMinutes,
  );
  @override
  List<Object?> get props => [title, minutes, breakMinutes];
}

class FocusDraftCubit extends Cubit<FocusDraftState> {
  FocusDraftCubit() : super(const FocusDraftState());
  void changeTitle(String value) => emit(state.copyWith(title: value));
  void changeMinutes(String value) =>
      emit(state.copyWith(minutes: _digits(value)));
  void changeBreak(String value) =>
      emit(state.copyWith(breakMinutes: _digits(value)));
  static String _digits(String text) => String.fromCharCodes(
    text.runes.map(
      (r) => r >= 0x660 && r <= 0x669
          ? r - 0x660 + 48
          : r >= 0x6f0 && r <= 0x6f9
          ? r - 0x6f0 + 48
          : r,
    ),
  );
}
