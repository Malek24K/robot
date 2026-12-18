import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/features/parents/domain/entities/parents_models.dart';
import 'package:vimo/features/parents/domain/usecases/parents_usecases.dart';
import 'package:vimo/features/parents/presentation/manager/parents_cubit.dart';

import 'parents_test_support.dart';

void main() {
  late FakeParentsRepository repository;
  late ParentsCubit cubit;
  setUp(() {
    repository = FakeParentsRepository();
    cubit = ParentsCubit(ParentsUseCases(repository));
  });
  tearDown(() async {
    if (!cubit.isClosed) await cubit.close();
  });

  test(
    'existing firmware without KIDS gets explicit unsupported state and retry',
    () async {
      repository.handlers['status'] = () =>
          throw const ParentsFailure('unsupported', 'KIDS unavailable');
      await cubit.load();
      expect(cubit.state.phase, ParentsPhase.unsupported);
      expect(cubit.state.snapshot, isNull);
      expect(cubit.state.busy, isFalse);
      repository.handlers.remove('status');
      await cubit.load();
      expect(cubit.state.phase, ParentsPhase.login);
    },
  );

  test(
    'unconfigured firmware exposes physical enrollment without pretending ready',
    () async {
      repository.handlers['status'] = () => const ParentsStatus(
        configured: false,
        active: false,
        parentWindow: false,
        lockedReason: 'none',
      );
      await cubit.load();
      expect(cubit.state.phase, ParentsPhase.enrollment);
      expect(cubit.state.status?.parentWindow, isFalse);
      expect(cubit.state.snapshot, isNull);
      expect(repository.calls, ['status']);
    },
  );

  test(
    'pending login stays busy and a second tap cannot start another PIN attempt',
    () async {
      await cubit.load();
      final completion = Completer<ParentsSnapshot>();
      repository.handlers['login'] = () => completion.future;
      final login = cubit.login('012345');
      expect(cubit.state.busy, isTrue);
      expect(cubit.state.phase, ParentsPhase.login);
      expect(cubit.state.snapshot, isNull);
      expect(await cubit.login('012345'), isNull);
      expect(repository.calls.where((call) => call == 'login'), hasLength(1));
      completion.complete(parentsSnapshot);
      expect(await login, isTrue);
      expect(cubit.state.phase, ParentsPhase.ready);
      expect(cubit.state.snapshot, parentsSnapshot);
    },
  );

  test('wrong PIN remains login and successful retry clears error', () async {
    await cubit.load();
    repository.handlers['login'] = () =>
        throw const ParentsFailure('incorrect_pin', 'Wrong PIN');
    expect(await cubit.login('012345'), isFalse);
    expect(cubit.state.phase, ParentsPhase.login);
    expect(cubit.state.errorCode, 'incorrect_pin');
    expect(cubit.state.snapshot, isNull);
    repository.handlers.remove('login');
    expect(await cubit.login('012345'), isTrue);
    expect(cubit.state.errorCode, isEmpty);
    expect(cubit.state.phase, ParentsPhase.ready);
  });

  testWidgets('429 cooldown counts down and suppresses new PIN submissions', (
    tester,
  ) async {
    await cubit.load();
    repository.handlers['login'] = () =>
        throw const ParentsFailure('try_later', 'Wait', retryAfterSeconds: 3);
    expect(await cubit.login('012345'), isFalse);
    expect(cubit.state.cooldownSeconds, 3);
    expect(await cubit.login('012345'), isNull);
    expect(repository.calls.where((call) => call == 'login'), hasLength(1));
    await tester.pump(const Duration(seconds: 2));
    expect(cubit.state.cooldownSeconds, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(cubit.state.cooldownSeconds, 0);
    repository.handlers.remove('login');
    expect(await cubit.login('012345'), isTrue);
  });

  test(
    'expiry erases child data; late pending refresh cannot reopen ready state',
    () async {
      await cubit.load();
      await cubit.login('012345');
      final completion = Completer<ParentsSnapshot>();
      repository.handlers['refresh'] = () => completion.future;
      final refresh = cubit.refresh();
      repository.events.add(ParentsAccessEvent.expired);
      expect(cubit.state.phase, ParentsPhase.login);
      expect(cubit.state.snapshot, isNull);
      expect(cubit.state.busy, isFalse);
      completion.complete(parentsSnapshot);
      await refresh;
      expect(cubit.state.phase, ParentsPhase.login);
      expect(cubit.state.snapshot, isNull);
    },
  );

  test(
    'device change interrupts authentication and never displays previous child profile',
    () async {
      await cubit.load();
      final completion = Completer<ParentsSnapshot>();
      repository.handlers['login'] = () => completion.future;
      final login = cubit.login('012345');
      repository.events.add(ParentsAccessEvent.deviceChanged);
      expect(cubit.state.phase, ParentsPhase.disconnected);
      expect(cubit.state.snapshot, isNull);
      completion.complete(parentsSnapshot);
      await login;
      expect(cubit.state.phase, ParentsPhase.disconnected);
      expect(cubit.state.snapshot, isNull);
    },
  );

  test(
    'locking hides child data immediately even while logout waits',
    () async {
      await cubit.load();
      await cubit.login('012345');
      final completion = Completer<Object>();
      repository.handlers['lock'] = () => completion.future;
      final lock = cubit.lock();
      expect(cubit.state.phase, ParentsPhase.login);
      expect(cubit.state.snapshot, isNull);
      expect(cubit.state.busy, isTrue);
      expect(repository.calls.contains('setActive'), isFalse);
      completion.complete(true);
      await lock;
      expect(cubit.state.busy, isFalse);
    },
  );

  test('storage error cannot report successful saved settings', () async {
    await cubit.load();
    await cubit.login('012345');
    final revision = cubit.state.settingsRevision;
    repository.handlers['save'] = () =>
        throw const ParentsFailure('storage_unavailable', 'Save failed');
    expect(await cubit.save(parentsSnapshot.settings), isFalse);
    expect(cubit.state.phase, ParentsPhase.ready);
    expect(cubit.state.errorCode, 'storage_unavailable');
    expect(cubit.state.settingsRevision, revision);
    expect(cubit.state.message, isEmpty);
  });

  test(
    'closing while authentication is pending disposes credentials and ignores late completion',
    () async {
      await cubit.load();
      final completion = Completer<ParentsSnapshot>();
      repository.handlers['login'] = () => completion.future;
      final login = cubit.login('012345');
      await cubit.close();
      completion.complete(parentsSnapshot);
      await login;
      expect(cubit.isClosed, isTrue);
      expect(repository.disposed, isTrue);
      expect(cubit.state.snapshot, isNull);
    },
  );
}
