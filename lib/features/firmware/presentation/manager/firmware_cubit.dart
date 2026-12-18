import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/firmware/domain/usecases/firmware_usecases.dart';
import 'package:vimo/features/firmware/presentation/manager/firmware_state.dart';
export 'package:vimo/features/firmware/presentation/manager/firmware_state.dart';

class FirmwareCubit extends Cubit<FirmwareState> {
  FirmwareCubit(this._useCases)
    : super(
        FirmwareState(
          feedConfigured: _useCases.feedConfigured,
          appBusy: _useCases.appBusy,
        ),
      ) {
    _busy = _useCases.busyChanges.listen((busy) {
      if (!_closing) emit(state.copyWith(appBusy: busy));
    });
  }
  final FirmwareUseCases _useCases;
  late final StreamSubscription<bool> _busy;
  bool _closing = false;

  Future<void> load() async {
    if (_closing || state.locked) return;
    emit(state.copyWith(loading: true, error: ''));
    try {
      final status = await _useCases.loadStatus();
      if (!_closing) emit(state.copyWith(status: status));
    } catch (e) {
      if (!_closing)
        emit(state.copyWith(clearStatus: true, error: errorText(e)));
    } finally {
      if (!_closing) emit(state.copyWith(loading: false));
    }
    if (!_closing &&
        state.status != null &&
        state.feedConfigured &&
        !state.onlineChecked) {
      await checkOnline(quiet: true);
    }
  }

  Future<void> checkOnline({bool quiet = false}) async {
    if (_closing || state.locked) return;
    emit(
      state.copyWith(
        checkingOnline: true,
        onlineError: '',
        onlineChecked: true,
      ),
    );
    try {
      final release = await _useCases.checkOnline();
      if (!_closing) emit(state.copyWith(release: release));
    } catch (e) {
      if (!_closing)
        emit(
          state.copyWith(
            clearRelease: true,
            onlineError: quiet ? '' : errorText(e),
          ),
        );
    } finally {
      if (!_closing) emit(state.copyWith(checkingOnline: false));
    }
  }

  Future<void> download() async {
    if (_closing ||
        state.locked ||
        state.release == null ||
        state.status == null)
      return;
    emit(
      state.copyWith(
        downloading: true,
        downloadCancelled: false,
        downloadedBytes: 0,
        onlineError: '',
        success: false,
      ),
    );
    try {
      final selected = await _useCases.download((bytes, total) {
        if (!_closing) emit(state.copyWith(downloadedBytes: bytes));
      });
      if (!_closing && !state.downloadCancelled)
        emit(state.copyWith(selected: selected, error: ''));
    } catch (e) {
      if (!_closing)
        emit(
          state.copyWith(
            onlineError: state.downloadCancelled
                ? 'تم إلغاء تنزيل التحديث.'
                : errorText(e),
          ),
        );
    } finally {
      if (!_closing) emit(state.copyWith(downloading: false));
    }
  }

  void cancelDownload() {
    if (_closing || !state.downloading) return;
    _useCases.cancelDownload();
    emit(
      state.copyWith(
        downloadCancelled: true,
        onlineError: 'تم إلغاء تنزيل التحديث.',
      ),
    );
  }

  Future<void> pick() async {
    if (_closing || state.locked) return;
    emit(
      state.copyWith(
        picking: true,
        error: '',
        success: false,
        clearSelected: true,
      ),
    );
    try {
      final selected = await _useCases.pick();
      if (!_closing)
        emit(
          state.copyWith(selected: selected, clearSelected: selected == null),
        );
    } catch (e) {
      if (!_closing) emit(state.copyWith(error: errorText(e)));
    } finally {
      if (!_closing) emit(state.copyWith(picking: false));
    }
  }

  Future<void> install() async {
    if (_closing ||
        state.blockedReason != null ||
        state.selected == null ||
        state.status == null)
      return;
    final selected = state.selected!, status = state.status!;
    emit(
      state.copyWith(
        working: true,
        cancelRequested: false,
        success: false,
        error: '',
        clearProgress: true,
      ),
    );
    try {
      final refreshed = await _useCases.install(
        selected,
        status,
        onProgress: (progress) {
          if (!_closing) emit(state.copyWith(progress: progress));
        },
        cancelled: () => _closing || state.cancelRequested,
      );
      // install returns only after same-device version/ELF confirmation.
      if (!_closing) emit(state.copyWith(status: refreshed, success: true));
    } catch (e) {
      if (!_closing) emit(state.copyWith(error: errorText(e), success: false));
    } finally {
      if (!_closing) emit(state.copyWith(working: false));
    }
  }

  void cancelInstall() {
    if (!_closing && state.canCancel)
      emit(state.copyWith(cancelRequested: true));
  }

  @override
  Future<void> close() async {
    _closing = true;
    await _busy.cancel();
    await _useCases.dispose();
    return super.close();
  }
}
