import 'package:flutter_test/flutter_test.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/features/pairing/data/datasources/wifi_network_scanner.dart';

Future<void> noDelay(Duration _) async {}

void main() {
  test(
    'robot scan de-duplicates by strongest RSSI and filters setup SSIDs',
    () async {
      final items = [
        {'ssid': 'Home', 'rssi': -80, 'open': false},
        {'ssid': 'Home', 'rssi': -40, 'open': false},
        {'ssid': 'Guest', 'rssi': -60, 'open': true},
        {'ssid': 'VIMO-SETUP-abcdef', 'rssi': -10, 'open': true},
        {'ssid': '', 'rssi': -20, 'open': false},
      ];
      final scanner = WifiNetworkScanner(
        delay: noDelay,
        rpc: (request) async {
          return switch (request['op']) {
            'scan' => {'scan_id': 8},
            'scan_status' => {
              'scan_id': 8,
              'running': false,
              'count': items.length,
            },
            'scan_item' => {'scan_id': 8, ...items[request['index'] as int]},
            _ => throw StateError('Unexpected operation'),
          };
        },
      );
      final result = await scanner.scan();
      expect(result.map((n) => n.ssid).toList(), ['Home', 'Guest']);
      expect(result.first.rssi, -40);
      expect(result.last.open, isTrue);
      expect(() => result.clear(), throwsUnsupportedError);
    },
  );

  test(
    'one automatic retry after an empty scan; supports old firmware',
    () async {
      var attempts = 0;
      final scanner = WifiNetworkScanner(
        delay: noDelay,
        rpc: (request) async {
          switch (request['op']) {
            case 'scan':
              attempts++;
              return {'ok': true};
            case 'scan_status':
              return {'count': attempts == 1 ? 0 : 1};
            case 'scan_item':
              return {'ssid': 'Home', 'rssi': -51, 'open': false};
            default:
              throw StateError('unexpected operation');
          }
        },
      );
      expect((await scanner.scan()).single.ssid, 'Home');
      expect(attempts, 2);
    },
  );

  test('failed driver scan is retried once then reported', () async {
    var attempts = 0;
    final scanner = WifiNetworkScanner(
      delay: noDelay,
      rpc: (request) async {
        if (request['op'] == 'scan') {
          attempts++;
          return {};
        }
        return {'failed': true};
      },
    );
    await expectLater(scanner.scan(), throwsA(isA<AppFailure>()));
    expect(attempts, 2);
  });

  test('generation mismatch never displays stale entries', () async {
    var itemCalls = 0;
    final scanner = WifiNetworkScanner(
      delay: noDelay,
      rpc: (request) async {
        if (request['op'] == 'scan') return {'scan_id': 4};
        if (request['op'] == 'scan_item') itemCalls++;
        return {'scan_id': 5, 'count': 1};
      },
    );
    await expectLater(scanner.scan(), throwsA(isA<AppFailure>()));
    expect(itemCalls, 0);
  });

  test(
    'polling has a bounded deadline rather than spinning indefinitely',
    () async {
      var polls = 0;
      final scanner = WifiNetworkScanner(
        delay: noDelay,
        maxPolls: 3,
        maxAttempts: 1,
        rpc: (request) async {
          if (request['op'] == 'scan') return {};
          polls++;
          return {'running': true};
        },
      );
      await expectLater(scanner.scan(), throwsA(isA<AppFailure>()));
      expect(polls, 3);
    },
  );

  test('cancellation prevents further RPC calls', () async {
    var calls = 0;
    final scanner = WifiNetworkScanner(
      delay: noDelay,
      rpc: (_) async {
        calls++;
        return {};
      },
    );
    await expectLater(
      scanner.scan(cancelled: () => true),
      throwsA(isA<WifiScanCancelled>()),
    );
    expect(calls, 0);
  });
}
