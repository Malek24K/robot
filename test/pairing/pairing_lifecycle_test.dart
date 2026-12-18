import 'dart:async';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/features/connection/domain/repositories/connection_repository.dart';
import 'package:vimo/features/pairing/data/datasources/provisioning_security.dart';
import 'package:vimo/features/pairing/data/datasources/softap_setup.dart';
import 'package:vimo/features/pairing/data/repositories/softap_pairing_repository.dart';
import 'package:vimo/features/pairing/domain/entities/pairing_session.dart';
import 'package:vimo/features/pairing/domain/entities/setup_models.dart';
import 'package:vimo/features/pairing/domain/repositories/pairing_repository.dart';
import 'package:vimo/features/pairing/domain/usecases/pairing_usecases.dart';
import 'package:vimo/features/session/domain/entities/app_session.dart';

class _PendingSecurity extends ProvisioningSecurity {
  final completion = Completer<void>();
  @override
  Future<void> authenticate(
    String pin,
    Future<List<int>> Function(List<int>) exchange, {
    SimpleKeyPair? testKeyPair,
  }) => completion.future;
}

final _identity = PairedRobot(id: 'aabb', key: 'a' * 64, host: '192.168.1.60');

class _Pairing implements PairingRepository {
  final joined = Completer<PairedRobot?>();
  Future<void>? disposing;
  int joins = 0, finishes = 0;
  @override
  PairingSession get current => PairingSession(phase: PairingPhase.network);
  @override
  PairedRobot? get identity => _identity;
  @override
  Stream<PairingSession> get sessions => const Stream.empty();
  @override
  Future<PairedRobot?> join(
    String ssid,
    String password, {
    bool keepNetwork = false,
  }) {
    joins++;
    return joined.future;
  }

  @override
  Future<void> dispose() async => await disposing;
  @override
  Future<void> finish() async {
    finishes++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Connection implements ConnectionRepository {
  final provisioning = <bool>[];
  int committed = 0, checkpoints = 0;
  Future<void>? checkpointPending;
  @override
  AppSession get current => AppSession();
  @override
  void setProvisioning(bool value, {bool notify = true}) {
    provisioning.add(value);
  }

  @override
  Future<void> rememberPendingPairing(PairedRobot value) async {
    checkpoints++;
    await checkpointPending;
  }

  @override
  Future<void> rememberPairing(PairedRobot value) async {
    committed++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'late network permission grant cannot advance a closed setup route',
    () async {
      final selected = Completer<bool>();
      var probes = 0, releases = 0;
      final setup = SoftApSetup(
        joinNetwork: () => selected.future,
        probe: () async {
          probes++;
        },
        releaseNetwork: () async {
          releases++;
        },
      );
      final connecting = setup.connect();
      expect(setup.busy, isTrue);
      await setup.close();
      selected.complete(true);
      await connecting;
      expect(setup.phase, 'connect');
      expect(probes, 0);
      expect(setup.error, isEmpty);
      setup.dispose();
      expect(releases, 1);
    },
  );

  test(
    'reachability completing after disposal cannot open the PIN step',
    () async {
      final reachable = Completer<void>();
      final setup = SoftApSetup(
        joinNetwork: () async => true,
        probe: () => reachable.future,
        releaseNetwork: () async {},
      );
      final connecting = setup.connect();
      await Future<void>.delayed(Duration.zero);
      setup.dispose();
      reachable.complete();
      await connecting;
      expect(setup.phase, 'connect');
    },
  );

  test('late encrypted handshake cannot authenticate after release', () async {
    final security = _PendingSecurity();
    final setup = SoftApSetup(security: security, releaseNetwork: () async {});
    setup.phase = 'code';
    final authenticating = setup.authenticate('12345678');
    await setup.close();
    security.completion.complete();
    await authenticating;
    expect(setup.phase, 'code');
    expect(setup.identity, isNull);
    setup.dispose();
  });

  test(
    'repository dispose waits for actual network release and releases once',
    () async {
      final released = Completer<void>();
      var count = 0, finished = false;
      final setup = SoftApSetup(
        releaseNetwork: () {
          count++;
          return released.future;
        },
      );
      final repo = SoftApPairingRepository(setup: setup);
      final disposing = repo.dispose().then((_) => finished = true);
      await Future<void>.delayed(Duration.zero);
      expect(finished, isFalse);
      released.complete();
      await disposing;
      expect(count, 1);
    },
  );

  test(
    'closing a join keeps its checkpoint but never commits a late result',
    () async {
      final repo = _Pairing();
      final app = _Connection();
      final useCases = PairingUseCases(repo, app)..begin();
      final joining = useCases.join('Home', 'password1', onCheckpoint: () {});
      final failure = expectLater(joining, throwsException);
      await Future<void>.delayed(Duration.zero);
      expect(repo.joins, 1);
      await useCases.dispose();
      repo.joined.complete(_identity);
      await failure;
      expect(app.checkpoints, 1);
      expect(app.committed, 0);
      expect(repo.finishes, 0);
    },
  );

  test(
    'normal polling resumes only after setup-network cleanup finishes',
    () async {
      final released = Completer<void>();
      final repo = _Pairing()..disposing = released.future;
      final app = _Connection();
      final useCases = PairingUseCases(repo, app)..begin();
      final disposing = useCases.dispose();
      expect(app.provisioning, [true]);
      released.complete();
      await disposing;
      expect(app.provisioning, [true, false]);
    },
  );

  test(
    'close while saving checkpoint prevents sending Wi-Fi credentials',
    () async {
      final saved = Completer<void>();
      final repo = _Pairing();
      final app = _Connection()..checkpointPending = saved.future;
      final useCases = PairingUseCases(repo, app)..begin();
      final joining = useCases.join('Home', 'password1', onCheckpoint: () {});
      final failure = expectLater(joining, throwsException);
      await useCases.dispose();
      saved.complete();
      await failure;
      expect(repo.joins, 0);
      expect(app.committed, 0);
    },
  );
}
