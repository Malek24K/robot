import 'package:flutter_bloc/flutter_bloc.dart';

class NavigationCubit extends Cubit<int> {
  NavigationCubit() : super(0);
  void select(int index) {
    if (index >= 0 && index < 4 && state != index) emit(index);
  }
}
