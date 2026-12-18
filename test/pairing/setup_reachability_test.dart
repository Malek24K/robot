import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/pairing/data/datasources/setup_reachability.dart';

void main() {
  test(
    'successful reachability check completes without any authentication data',
    () async {
      var probes = 0;
      await SetupReachability.ensure(
        probe: () async {
          probes++;
        },
      );
      expect(probes, 1);
    },
  );
  test('socket failure is distinct from a missing plugin', () async {
    await expectLater(
      SetupReachability.ensure(
        probe: () async {
          throw const SocketException('unreachable');
        },
      ),
      throwsA(
        isA<AppFailure>().having(
          (e) => e.message,
          'message',
          contains('192.168.4.1:8080'),
        ),
      ),
    );
  });
  test(
    'timeout prompts a fresh setup window rather than retrying credentials',
    () async {
      await expectLater(
        SetupReachability.ensure(
          probe: () async {
            throw TimeoutException('unreachable');
          },
        ),
        throwsA(
          isA<AppFailure>().having(
            (e) => e.message,
            'message',
            contains('وضع الإعداد'),
          ),
        ),
      );
    },
  );
}
