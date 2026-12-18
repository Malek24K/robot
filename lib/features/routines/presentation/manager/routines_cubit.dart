import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class RoutinesViewState extends Equatable {
  const RoutinesViewState({this.enabledOnly = false, this.sheetOpen = false});
  final bool enabledOnly, sheetOpen;
  RoutinesViewState copyWith({bool? enabledOnly, bool? sheetOpen}) =>
      RoutinesViewState(
        enabledOnly: enabledOnly ?? this.enabledOnly,
        sheetOpen: sheetOpen ?? this.sheetOpen,
      );
  @override
  List<Object?> get props => [enabledOnly, sheetOpen];
}

class RoutinesCubit extends Cubit<RoutinesViewState> {
  RoutinesCubit() : super(const RoutinesViewState());
  void filterEnabled(bool enabled) =>
      emit(state.copyWith(enabledOnly: enabled));
  bool beginEditing() {
    if (state.sheetOpen) return false;
    emit(state.copyWith(sheetOpen: true));
    return true;
  }

  void endEditing() {
    if (!isClosed) emit(state.copyWith(sheetOpen: false));
  }
}
