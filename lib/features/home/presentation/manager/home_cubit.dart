import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/features/home/domain/entities/home_summary.dart';
import 'package:vimo/features/home/domain/usecases/home_usecases.dart';

/// Home subscribes only to its immutable read model. Individual panels select
/// their own fields, so a timer tick does not rebuild the achievement panel.
class HomeCubit extends Cubit<HomeSummary> {
  HomeCubit(HomeUseCases useCases) : super(useCases.current) {
    _subscription = useCases.summaries.listen((summary) {
      if (!isClosed) emit(summary);
    });
  }

  late final StreamSubscription<HomeSummary> _subscription;

  @override
  Future<void> close() async {
    await _subscription.cancel();
    await super.close();
  }
}
