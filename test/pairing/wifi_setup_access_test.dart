import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/pairing/data/datasources/wifi_setup_access.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const local = MethodChannel('nuno/local_network');
  const wifi = MethodChannel('nuno/wifi_setup');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(local, null);
    messenger.setMockMethodCallHandler(wifi, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'missing settings handler becomes actionable AppFailure, not raw exception',
    () async {
      await expectLater(
        WifiSetupAccess.openSettings(),
        throwsA(
          isA<AppFailure>().having(
            (e) => e.message,
            'message',
            contains('BUILD_ANDROID.cmd'),
          ),
        ),
      );
    },
  );
  test(
    'manual network join fails closed when local bridge was not built',
    () async {
      await expectLater(
        WifiSetupAccess.useConnectedNetwork(),
        throwsA(
          isA<AppFailure>().having(
            (e) => e.message,
            'message',
            contains('BUILD_ANDROID.cmd'),
          ),
        ),
      );
    },
  );
  test(
    'manual network join calls permission guard then Wi-Fi binding',
    () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(local, (call) async {
        calls.add(call.method);
        return true;
      });
      messenger.setMockMethodCallHandler(wifi, (call) async {
        calls.add(call.method);
        return true;
      });
      await WifiSetupAccess.useConnectedNetwork();
      expect(calls, ['ensure', 'useConnected']);
    },
  );
  test('no connected VIMO Wi-Fi is not reported as success', () async {
    messenger.setMockMethodCallHandler(local, (_) async => true);
    messenger.setMockMethodCallHandler(wifi, (_) async => false);
    await expectLater(
      WifiSetupAccess.useConnectedNetwork(),
      throwsA(isA<AppFailure>()),
    );
  });
  test('permission failure cannot be bypassed by manual connection', () async {
    var reachedWifi = false;
    messenger.setMockMethodCallHandler(local, (_) async => false);
    messenger.setMockMethodCallHandler(wifi, (_) async {
      reachedWifi = true;
      return true;
    });
    await expectLater(
      WifiSetupAccess.useConnectedNetwork(),
      throwsA(isA<AppFailure>()),
    );
    expect(reachedWifi, false);
  });
  test('bridge version distinguishes a rebuilt native host', () async {
    expect(await WifiSetupAccess.bridgeVersion(), isNull);
    messenger.setMockMethodCallHandler(
      wifi,
      (_) async => {'version': 142, 'activity': 'com.test.MainActivity'},
    );
    expect(await WifiSetupAccess.bridgeVersion(), 142);
  });
}
