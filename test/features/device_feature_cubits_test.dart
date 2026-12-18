import 'dart:async';
import 'package:flutter_test/flutter_test.dart';

import 'package:vimo/core/utils.dart';
import 'package:vimo/features/firmware/domain/entities/firmware_models.dart';
import 'package:vimo/features/firmware/domain/usecases/firmware_usecases.dart';
import 'package:vimo/features/pairing/domain/usecases/pairing_usecases.dart';
import 'package:vimo/features/robot/domain/usecases/robot_usecases.dart';
import 'package:vimo/features/firmware/presentation/manager/firmware_cubit.dart';
import 'package:vimo/features/pairing/presentation/manager/pairing_cubit.dart';
import 'package:vimo/features/robot/presentation/manager/robot_cubit.dart';
import '../support/fake_feature_repositories.dart';

void main() {
  test(
    'pairing validates PIN before transport and normalizes Arabic numerals',
    () async {
      final app = FakeFeatureAppRepository();
      final repo = FakePairingRepository();
      final cubit = PairingCubit(
        PairingUseCases(repo, app),
        delay: (_) async {},
      );
      addTearDown(app.dispose);
      addTearDown(cubit.close);
      expect(cubit.state.step, 0);
      await cubit.prepare();
      await cubit.connect();
      expect(cubit.state.step, 2);
      expect(await cubit.authenticate('1234567'), isFalse);
      expect(repo.authenticates, 0);
      await cubit.authenticate('١٢٣٤٥٦٧٨');
      expect(repo.receivedPin, '12345678');
      expect(cubit.state.step, 3);
      expect(cubit.state.pinError, isEmpty);
    },
  );

  test(
    'pairing preserves recovery checkpoint and never infers verified success',
    () async {
      final app = FakeFeatureAppRepository();
      final repo = FakePairingRepository();
      final cubit = PairingCubit(
        PairingUseCases(repo, app),
        delay: (_) async {},
      );
      addTearDown(app.dispose);
      addTearDown(cubit.close);
      await cubit.join('', 'wifi-password');
      expect(repo.writes, 0);
      expect(app.checkpoints, 0);
      await cubit.join('Home', 'wifi-password');
      expect(app.checkpoints, 1);
      expect(app.savedPairings, 1);
      expect(cubit.state.checkpoint, isTrue);
      expect(cubit.state.saved, isTrue);
      expect(cubit.state.ready, isFalse);
      app.verifySucceeds = true;
      expect(await cubit.retry(), isTrue);
      expect(cubit.state.ready, isTrue);
    },
  );

  test(
    'failed Wi-Fi write retains checkpoint and leaves success false',
    () async {
      final app = FakeFeatureAppRepository();
      final repo = FakePairingRepository()..failJoin = true;
      final cubit = PairingCubit(
        PairingUseCases(repo, app),
        delay: (_) async {},
      );
      addTearDown(app.dispose);
      addTearDown(cubit.close);
      expect(await cubit.join('Home', 'wifi-password'), isFalse);
      expect(cubit.state.checkpoint, isTrue);
      expect(cubit.state.saved, isFalse);
      expect(cubit.state.ready, isFalse);
      expect(app.savedPairings, 0);
    },
  );

  test(
    'robot selection remains local; errors do not set last successful expression',
    () async {
      final app = FakeFeatureAppRepository();
      final cubit = RobotCubit(RobotUseCases(app));
      addTearDown(app.dispose);
      addTearDown(cubit.close);
      cubit.selectExpression('smile');
      expect(app.expressionCalls, 0);
      app.expressionError = 'offline';
      expect(await cubit.sendExpression('smile'), isFalse);
      expect(cubit.state.lastSent, isNull);
      app.expressionError = null;
      app.expressionPending = Completer<void>();
      final first = cubit.sendExpression('smile');
      expect(await cubit.sendExpression('sad'), isNull);
      expect(app.expressionCalls, 2);
      app.expressionPending!.complete();
      await first;
      expect(cubit.state.lastSent, 'smile');
    },
  );

  test(
    'OTA manual guards update with device signing and app busy state',
    () async {
      final repo = FakeFirmwareRepository()
        ..device = const FirmwareDeviceStatus(
          firmware: '1.7.9',
          hardwareId: 'abc',
          available: false,
          layoutReady: true,
          signingReady: false,
          busy: false,
          robotBusy: false,
        );
      final cubit = FirmwareCubit(FirmwareUseCases(repo));
      addTearDown(cubit.close);
      await cubit.load();
      await cubit.pick();
      expect(cubit.state.blockedReason, contains('مفتاح التوقيع'));
      await cubit.install();
      expect(repo.installs, 0);
      repo.device = readyFirmware;
      await cubit.load();
      expect(cubit.state.blockedReason, isNull);
      repo.setBusy(true);
      expect(cubit.state.blockedReason, contains('طلب تحكم'));
      repo.setBusy(false);
      expect(cubit.state.blockedReason, isNull);
    },
  );

  test(
    '100 percent upload is not success; cancel is disabled after commit stage',
    () async {
      final repo = FakeFirmwareRepository()
        ..installCompletion = Completer<FirmwareDeviceStatus?>();
      final cubit = FirmwareCubit(FirmwareUseCases(repo));
      addTearDown(cubit.close);
      await cubit.load();
      await cubit.pick();
      final installed = cubit.install();
      repo.progress!(const FirmwareProgress(FirmwareStage.sending, 4096, 4096));
      expect(cubit.state.success, isFalse);
      expect(cubit.state.working, isTrue);
      repo.progress!(
        const FirmwareProgress(FirmwareStage.rebooting, 4096, 4096),
      );
      cubit.cancelInstall();
      expect(cubit.state.canCancel, isFalse);
      expect(repo.cancelled!(), isFalse);
      repo.installCompletion!.completeError(
        const AppFailure('no confirmed reboot'),
      );
      await installed;
      expect(cubit.state.success, isFalse);
      expect(cubit.state.error, contains('no confirmed reboot'));
    },
  );

  test(
    'OTA success is emitted only when repository verifies installation',
    () async {
      final repo = FakeFirmwareRepository()
        ..installCompletion = Completer<FirmwareDeviceStatus?>();
      final cubit = FirmwareCubit(FirmwareUseCases(repo));
      addTearDown(cubit.close);
      await cubit.load();
      await cubit.pick();
      final installed = cubit.install();
      repo.progress!(
        const FirmwareProgress(FirmwareStage.confirmed, 4096, 4096),
      );
      expect(cubit.state.success, isFalse);
      repo.installCompletion!.complete(readyFirmware);
      await installed;
      expect(cubit.state.success, isTrue);
      expect(cubit.state.working, isFalse);
    },
  );
}
