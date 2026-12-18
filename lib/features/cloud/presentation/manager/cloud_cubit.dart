import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/features/cloud/domain/usecases/cloud_usecases.dart';
import 'package:vimo/features/cloud/presentation/models/cloud_view_data.dart';

/// The account screen observes only account/robot status relevant to its view.
/// Passwords and one-time codes remain in the existing transient form controls.
class CloudCubit extends Cubit<CloudViewData> {
  CloudCubit(CloudUseCases useCases)
    : super(CloudViewData.fromSession(useCases.current)) {
    _subscription = useCases.sessions
        .map(CloudViewData.fromSession)
        .distinct()
        .listen((view) {
          if (!isClosed) emit(view);
        });
  }

  late final StreamSubscription<CloudViewData> _subscription;

  @override
  Future<void> close() async {
    await _subscription.cancel();
    await super.close();
  }
}
