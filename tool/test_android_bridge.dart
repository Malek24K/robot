import 'dart:io';
import 'android_bridge.dart';
import 'install_wifi_bridge.dart';

void require(bool value, String message) {
  if (!value) throw StateError(message);
}

void rejects(void Function() action) {
  var rejected = false;
  try {
    action();
  } on StateError {
    rejected = true;
  }
  require(rejected, 'Expected a safe failure');
}

void main() {
  final tool = File.fromUri(Platform.script).parent;
  final roots = <Directory>[];
  var passed = 0;
  Directory fixture({
    String namespace = 'com.example.nuno',
    String declared = '.MainActivity',
    String packageName = 'com.example.nuno',
    String name = 'MainActivity',
    String? source,
    bool java = false,
    bool groovy = false,
  }) {
    final root = Directory.systemTemp.createTempSync('nuno_bridge_test_');
    roots.add(root);
    void write(String path, String text) {
      final file = File('${root.path}/$path');
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(text);
    }

    write(
      'android/app/build.gradle${groovy ? '' : '.kts'}',
      groovy
          ? "android {\nnamespace '$namespace'\ndefaultConfig { applicationId 'not.the.namespace' }\n}\n"
          : 'android {\nnamespace = "$namespace"\ndefaultConfig { applicationId = "not.the.namespace" }\n}\n',
    );
    write(
      'android/app/src/main/AndroidManifest.xml',
      '''<manifest xmlns:android="http://schemas.android.com/apk/res/android">
<application><activity android:name="$declared"><intent-filter>
<action android:name="android.intent.action.MAIN"/>
<category android:name="android.intent.category.LAUNCHER"/>
</intent-filter></activity></application></manifest>''',
    );
    write(
      'android/app/src/main/${java ? 'java' : 'kotlin'}/${packageName.replaceAll('.', '/')}/$name.${java ? 'java' : 'kt'}',
      source ??
          'package $packageName\nimport io.flutter.embedding.android.FlutterActivity\nclass $name : FlutterActivity()\n',
    );
    for (final file in [
      'MainActivity.kt',
      'legacy/MainActivity_v140.kt.txt',
      'legacy/MainActivity_v141.kt.txt',
      'legacy/MainActivity_v142.kt.txt',
      'legacy/MainActivity_v178.kt.txt',
    ]) {
      write(
        'tool/native/$file',
        File('${tool.path}/native/$file').readAsStringSync(),
      );
    }
    return root;
  }

  void test(String label, void Function() body) {
    body();
    passed++;
    stdout.writeln('PASS $label');
  }

  try {
    test('custom namespace patches the actually launched Activity', () {
      final root = fixture();
      final before = resolveAndroidHost(root).source.readAsStringSync();
      final host = installAndroidBridge(root);
      require(
        host.qualifiedName == 'com.example.nuno.MainActivity',
        'wrong Activity',
      );
      require(
        host.source.readAsStringSync().startsWith('package com.example.nuno'),
        'wrong package',
      );
      require(
        File(
              '${root.path}/.nuno-native-backups/com.example.nuno.MainActivity.before-wifi-fix-v179.kt.txt',
            ).readAsStringSync() ==
            before,
        'backup lost',
      );
      final first = host.source.readAsStringSync();
      installAndroidBridge(root);
      require(
        first == host.source.readAsStringSync(),
        'installer is not idempotent',
      );
    });
    test('VIMO default package remains supported', () {
      final root = fixture(
        namespace: 'dev.nuno.nuno_companion',
        packageName: 'dev.nuno.nuno_companion',
      );
      require(
        installAndroidBridge(root).packageName == 'dev.nuno.nuno_companion',
        'wrong default package',
      );
    });
    test('fully qualified manifest Activity and non-MainActivity class', () {
      final root = fixture(
        namespace: 'com.example.shell',
        declared: 'com.robot.ui.RobotActivity',
        packageName: 'com.robot.ui',
        name: 'RobotActivity',
      );
      final host = installAndroidBridge(root);
      require(
        host.source.readAsStringSync().contains(
          'class RobotActivity : FlutterActivity()',
        ),
        'wrong class',
      );
    });
    test('Groovy namespace and unqualified Activity name', () {
      require(
        installAndroidBridge(
              fixture(groovy: true, declared: 'MainActivity'),
            ).qualifiedName ==
            'com.example.nuno.MainActivity',
        'wrong Groovy resolution',
      );
    });
    test(
      'known 1.4.0 host is upgraded without changing the application ID',
      () {
        final old = File('${tool.path}/native/legacy/MainActivity_v140.kt.txt')
            .readAsStringSync()
            .replaceFirst(
              'package dev.nuno.nuno_companion',
              'package com.example.nuno',
            );
        final root = fixture(source: old);
        installAndroidBridge(root);
        verifyAndroidBridge(root);
        require(
          File(
            '${root.path}/android/app/build.gradle.kts',
          ).readAsStringSync().contains('not.the.namespace'),
          'applicationId changed',
        );
      },
    );
    test(
      'known 1.4.1 host upgrades to VIMO while preserving application ID',
      () {
        final old = File('${tool.path}/native/legacy/MainActivity_v141.kt.txt')
            .readAsStringSync()
            .replaceFirst(
              'package dev.nuno.nuno_companion',
              'package com.example.nuno',
            );
        final root = fixture(source: old);
        installAndroidBridge(root);
        verifyAndroidBridge(root);
        require(
          File(
            '${root.path}/android/app/build.gradle.kts',
          ).readAsStringSync().contains('not.the.namespace'),
          'applicationId changed',
        );
        require(
          resolveAndroidHost(
            root,
          ).source.readAsStringSync().contains('PatternMatcher("VIMO-SETUP-"'),
          'wrong setup SSID prefix',
        );
      },
    );
    test('known 1.4.2 host upgrades to bridge 179', () {
      final old = File('${tool.path}/native/legacy/MainActivity_v142.kt.txt')
          .readAsStringSync()
          .replaceFirst(
            'package dev.nuno.nuno_companion',
            'package com.example.nuno',
          );
      final root = fixture(source: old);
      installAndroidBridge(root);
      verifyAndroidBridge(root);
      require(
        resolveAndroidHost(root).source.readAsStringSync().contains(
          'VIMO_NATIVE_BRIDGE_VERSION = 179',
        ),
        'bridge did not update',
      );
    });
    test('custom native logic is never silently overwritten', () {
      final root = fixture(
        source:
            'package com.example.nuno\n'
            'import io.flutter.embedding.android.FlutterActivity\n'
            'class MainActivity : FlutterActivity() { fun customLogic() = 42 }',
      );
      final host = resolveAndroidHost(root);
      final before = host.source.readAsStringSync();
      rejects(() => installAndroidBridge(root));
      require(
        host.source.readAsStringSync() == before,
        'custom source was modified',
      );
    });
    test('unsupported Java host fails without changing source', () {
      final root = fixture(
        java: true,
        source:
            'package com.example.nuno;\n'
            'public class MainActivity extends FlutterActivity {}',
      );
      rejects(() => installAndroidBridge(root));
    });
    test('a missing channel is detected before building an APK', () {
      rejects(() => verifyAndroidBridge(fixture()));
    });
    test(
      'a stale unused dev.nuno Activity cannot hide a broken active Activity',
      () {
        final root = fixture();
        final unused = File(
          '${root.path}/android/app/src/main/kotlin/dev/nuno/nuno_companion/MainActivity.kt',
        );
        unused.parent.createSync(recursive: true);
        unused.writeAsStringSync(
          File('${tool.path}/native/MainActivity.kt').readAsStringSync(),
        );
        rejects(() => verifyAndroidBridge(root));
        final host = installAndroidBridge(root);
        require(
          host.packageName == 'com.example.nuno',
          'installer picked unused Activity',
        );
      },
    );
    test('exact original178 bridge is recognized and upgraded safely', () {
      final original =
          File(
            '${tool.path}/native/legacy/MainActivity_v178.kt.txt',
          ).readAsStringSync().replaceFirst(
            'package dev.nuno.nuno_companion',
            'package com.example.nuno',
          );
      final root = fixture(source: original);
      final host = installWifiBridge(root);
      require(
        host.source.readAsStringSync().contains('releaseSetupRoute()'),
        'old Flutter release collision retained',
      );
      require(
        !host.source.readAsStringSync().contains('private fun release()'),
        'native release override collision',
      );
      require(
        File(
              '${root.path}/.nuno-native-backups/com.example.nuno.MainActivity.before-wifi-fix-v179.kt.txt',
            ).readAsStringSync() ==
            original,
        'original178 backup lost',
      );
    });
    test(
      'Wi-Fi install preserves SDK/appId/branding and unrelated permissions',
      () {
        final root = fixture();
        final gradle = File('${root.path}/android/app/build.gradle.kts');
        final gradleBefore =
            gradle.readAsStringSync() +
            '\n// targetSdk = 35, minSdk = 23, custom signing\n';
        gradle.writeAsStringSync(gradleBefore);
        final manifest = File(
          '${root.path}/android/app/src/main/AndroidManifest.xml',
        );
        manifest.writeAsStringSync(
          manifest.readAsStringSync().replaceFirst(
            '<application>',
            '<uses-permission android:name="android.permission.CAMERA"/>\n'
                '<uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>\n'
                '<application android:label="My Vimo" android:icon="@mipmap/custom">',
          ),
        );
        installWifiBridge(root);
        final patched = manifest.readAsStringSync();
        require(
          patched.contains('android.permission.CAMERA') &&
              patched.contains('android.permission.BLUETOOTH_CONNECT'),
          'unrelated permissions changed',
        );
        require(
          patched.contains('android:label="My Vimo"') &&
              patched.contains('@mipmap/custom'),
          'branding changed',
        );
        require(
          patched.contains('android.permission.NEARBY_WIFI_DEVICES') &&
              patched.contains('android.permission.ACCESS_LOCAL_NETWORK'),
          'Wi-Fi permissions missing',
        );
        require(
          gradle.readAsStringSync() == gradleBefore,
          'Gradle SDK/appId/signing changed',
        );
        installWifiBridge(root);
        require(
          manifest.readAsStringSync() == patched,
          'manifest merge not idempotent',
        );
      },
    );
    test('native preflight has no side effects', () {
      final root = fixture();
      final host = resolveAndroidHost(root);
      final before = host.source.readAsStringSync();
      final manifest = File(
        '${root.path}/android/app/src/main/AndroidManifest.xml',
      );
      final manifestBefore = manifest.readAsStringSync();
      installWifiBridge(root, dryRun: true);
      require(
        host.source.readAsStringSync() == before &&
            manifest.readAsStringSync() == manifestBefore,
        'preflight changed files',
      );
      require(
        !Directory('${root.path}/.nuno-native-backups').existsSync(),
        'preflight created backup',
      );
    });
    test('invalid manifest fails before replacing a valid Activity', () {
      final root = fixture();
      final host = resolveAndroidHost(root);
      final before = host.source.readAsStringSync();
      final manifest = File(
        '${root.path}/android/app/src/main/AndroidManifest.xml',
      );
      final malformed = manifest
          .readAsStringSync()
          .replaceFirst('<application>', '')
          .replaceFirst('</application>', '');
      manifest.writeAsStringSync(malformed);
      rejects(() => installWifiBridge(root));
      require(
        host.source.readAsStringSync() == before,
        'activity changed before manifest validation',
      );
      require(
        manifest.readAsStringSync() == malformed,
        'invalid manifest mutated',
      );
    });
    test(
      'native cancellation source guard and SDK gate are retained (static)',
      () {
        final source = File(
          '${tool.path}/native/MainActivity.kt',
        ).readAsStringSync();
        require(
          source.contains('val permissionGeneration = generation') &&
              source.contains(
                'if (permissionGeneration == generation) allowed()',
              ),
          'late permission grant can still start cancelled join',
        );
        require(
          source.contains(
            'Build.VERSION.SDK_INT < 37 || applicationInfo.targetSdkVersion < 37',
          ),
          'local permission API/target gate changed',
        );
      },
    );
    test(
      'package templates preflight an existing project before tools are copied',
      () {
        final root = fixture();
        Directory('${root.path}/tool').deleteSync(recursive: true);
        final host = resolveAndroidHost(root);
        final before = host.source.readAsStringSync();
        installWifiBridge(root, dryRun: true, bridgeTools: tool);
        require(
          host.source.readAsStringSync() == before,
          'external-template preflight wrote Activity',
        );
        require(
          !Directory('${root.path}/tool').existsSync(),
          'preflight copied files',
        );
      },
    );
    stdout.writeln('$passed Android installer fixture tests passed.');
  } finally {
    for (final root in roots) {
      if (root.existsSync()) root.deleteSync(recursive: true);
    }
  }
}
