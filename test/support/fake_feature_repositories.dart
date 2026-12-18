import 'package:vimo/core/domain/entities/robot_models.dart';
import 'feature_harness.dart';
import 'dart:async';

import 'package:vimo/core/utils.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';
import 'package:vimo/features/firmware/domain/entities/firmware_models.dart';
import 'package:vimo/features/pairing/domain/entities/pairing_session.dart';
import 'package:vimo/features/pairing/domain/entities/setup_models.dart';
import 'package:vimo/features/firmware/domain/repositories/firmware_repository.dart';
import 'package:vimo/features/pairing/domain/repositories/pairing_repository.dart';

class FakeFeatureAppRepository implements AllTestRepositories {
  FakeFeatureAppRepository({AppSession? session})
    : value = session ?? AppSession(loading: false);
  AppSession value;
  final changes = StreamController<AppSession>.broadcast(sync: true);
  bool verifySucceeds = false, provisioning = false;
  int checkpoints = 0,
      savedPairings = 0,
      expressionCalls = 0,
      manualConnections = 0;
  String? expressionError;
  Completer<void>? expressionPending;
  @override
  AppSession get current => value;
  @override
  Stream<AppSession> get sessions => changes.stream;
  @override
  List<Routine> get currentRoutines => current.routines;
  void publish(AppSession session) {
    value = session;
    changes.add(session);
  }

  @override
  Future<void> initialize() async {}
  @override
  void setForeground(bool value) {}
  @override
  void setProvisioning(bool value, {bool notify = true}) {
    provisioning = value;
  }

  @override
  Future<void> rememberPendingPairing(PairedRobot value) async {
    checkpoints++;
  }

  @override
  Future<void> rememberPairing(PairedRobot value) async {
    savedPairings++;
  }

  @override
  Future<void> completePairing() async {
    publish(AppSession(loading: false, connected: verifySucceeds));
  }

  @override
  Future<void> recoverPendingPairing() => completePairing();
  @override
  Future<void> openPairing() async {}
  @override
  Future<void> connect(String address, String key) async {
    manualConnections++;
  }

  @override
  Future<void> forgetRobot() async {}
  @override
  Future<void> showExpression(String expression) async {
    expressionCalls++;
    if (expressionError != null) throw AppFailure(expressionError!);
    if (expressionPending != null) await expressionPending!.future;
  }

  @override
  Future<void> sendLocalMessage(String text) async {}
  @override
  Future<void> dispose() => changes.close();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePairingRepository implements PairingRepository {
  PairingSession value = PairingSession();
  final changes = StreamController<PairingSession>.broadcast(sync: true);
  int authenticates = 0, writes = 0;
  String? receivedPin;
  bool failJoin = false, disposed = false;
  @override
  PairingSession get current => value;
  @override
  Stream<PairingSession> get sessions => changes.stream;
  @override
  PairedRobot? get identity =>
      const PairedRobot(id: '1234', key: 'test-key', host: '192.168.1.9');
  void publish(PairingSession session) {
    value = session;
    changes.add(session);
  }

  @override
  Future<void> connect({bool manual = false}) async {
    publish(PairingSession(phase: PairingPhase.code));
  }

  @override
  Future<void> connectIfAlreadyJoined() async {}
  @override
  Future<void> authenticate(String pin) async {
    authenticates++;
    receivedPin = pin;
    publish(PairingSession(phase: PairingPhase.network));
  }

  @override
  Future<void> refreshNetworks() async {}
  @override
  Future<PairedRobot?> join(
    String ssid,
    String password, {
    bool keepNetwork = false,
  }) async {
    writes++;
    if (failJoin) {
      publish(
        PairingSession(
          phase: PairingPhase.network,
          error: 'lost setup network',
        ),
      );
      return null;
    }
    return identity;
  }

  @override
  Future<void> openPhoneSettings() async {}
  @override
  Future<void> finish() async {}
  @override
  Future<void> release() async {}
  @override
  Future<void> dispose() async {
    disposed = true;
    await changes.close();
  }
}

const readyFirmware = FirmwareDeviceStatus(
  firmware: '1.7.9',
  hardwareId: 'abc',
  available: true,
  layoutReady: true,
  signingReady: true,
  busy: false,
  robotBusy: false,
);
const pickedFirmware = SelectedFirmware(
  id: 'verified-selection',
  fileName: 'test.vimo',
  version: '1.8.0',
  imageSize: 4096,
);

class FakeFirmwareRepository implements FirmwareRepository {
  FirmwareDeviceStatus device = readyFirmware;
  final busyController = StreamController<bool>.broadcast(sync: true);
  bool busy = false, disposed = false;
  int installs = 0;
  Completer<FirmwareDeviceStatus?>? installCompletion;
  void Function(FirmwareProgress)? progress;
  bool Function()? cancelled;
  @override
  bool get feedConfigured => false;
  @override
  bool get appBusy => busy;
  @override
  Stream<bool> get busyChanges => busyController.stream;
  void setBusy(bool value) {
    busy = value;
    busyController.add(value);
  }

  @override
  Future<FirmwareDeviceStatus> loadStatus() async => device;
  @override
  Future<FirmwareRelease> checkOnline() async => const FirmwareRelease(
    version: '1.8.0',
    file: 'test.vimo',
    fileSize: 4096,
    notes: '',
    newer: true,
  );
  @override
  Future<SelectedFirmware> download({
    required void Function(int, int) onProgress,
  }) async => pickedFirmware;
  @override
  void cancelDownload() {}
  @override
  Future<SelectedFirmware?> pickPackage() async => pickedFirmware;
  @override
  Future<FirmwareDeviceStatus?> install(
    SelectedFirmware selected, {
    required String expectedHardwareId,
    required void Function(FirmwareProgress) onProgress,
    required bool Function() cancelled,
  }) async {
    installs++;
    progress = onProgress;
    this.cancelled = cancelled;
    return await installCompletion!.future;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await busyController.close();
  }
}
