import 'dart:io';

import 'android_bridge.dart';

/// Installs only the Wi-Fi bridge/permissions in an existing Android host.
/// Application IDs, SDK levels, signing, iOS and unrelated native code stay put.
AndroidHost installWifiBridge(
  Directory root, {
  bool dryRun = false,
  Directory? bridgeTools,
}) {
  // Resolve and reject unsupported/custom Activities before touching a manifest.
  final host = installAndroidBridge(
    root,
    dryRun: true,
    bridgeTools: bridgeTools,
  );
  final manifest = File(
    '${root.path}/android/app/src/main/AndroidManifest.xml',
  );
  final original = manifest.readAsStringSync();
  var xml = original;
  final permissions = <String, String>{
    'INTERNET': '',
    'ACCESS_NETWORK_STATE': '',
    'ACCESS_WIFI_STATE': '',
    'CHANGE_NETWORK_STATE': '',
    'CHANGE_WIFI_STATE': '',
    'CHANGE_WIFI_MULTICAST_STATE': '',
    'ACCESS_FINE_LOCATION': ' android:maxSdkVersion="32"',
    'NEARBY_WIFI_DEVICES': ' android:usesPermissionFlags="neverForLocation"',
    // Declaring this string is compatible with older compile SDKs. The bridge
    // requests it only on runtime API >=37 AND an existing targetSdk >=37.
    'ACCESS_LOCAL_NETWORK': '',
  };
  final additions = StringBuffer();
  for (final permission in permissions.entries) {
    if (!xml.contains('android.permission.${permission.key}')) {
      additions.writeln(
        '    <uses-permission android:name="android.permission.${permission.key}"${permission.value}/>',
      );
    }
  }
  if (additions.isNotEmpty) {
    final start = RegExp(r'<manifest\b[^>]*>').firstMatch(xml);
    if (start == null) throw StateError('Invalid AndroidManifest.xml');
    xml = xml.replaceRange(start.end, start.end, '\n$additions');
  }
  final application = RegExp(r'<application\b[^>]*>').firstMatch(xml);
  if (application == null)
    throw StateError('Missing Android application element');
  var tag = application.group(0)!;
  if (tag.contains('android:usesCleartextTraffic')) {
    tag = tag.replaceAll(
      RegExp(r'''android:usesCleartextTraffic\s*=\s*["'][^"']*["']'''),
      'android:usesCleartextTraffic="true"',
    );
  } else {
    tag = tag.replaceFirst(
      '<application',
      '<application android:usesCleartextTraffic="true"',
    );
  }
  xml = xml.replaceRange(application.start, application.end, tag);
  // All host, template and manifest checks completed before the first write.
  if (dryRun) return host;
  installAndroidBridge(root, bridgeTools: bridgeTools);
  if (xml != original) {
    final backup = File(
      '${root.path}/.nuno-native-backups/AndroidManifest.before-wifi-fix.xml',
    );
    if (!backup.existsSync()) {
      backup.parent.createSync(recursive: true);
      backup.writeAsStringSync(original);
    }
    manifest.writeAsStringSync(xml);
  }
  return host;
}

void main(List<String> arguments) {
  final dryRun = arguments.contains('--check');
  final paths = arguments.where((item) => item != '--check').toList();
  final root = paths.isEmpty ? Directory.current : Directory(paths.single);
  try {
    final host = installWifiBridge(
      root,
      dryRun: dryRun,
      bridgeTools: File.fromUri(Platform.script).parent,
    );
    if (dryRun) {
      stdout.writeln(
        'Wi-Fi native preflight passed for ${host.qualifiedName}. No files changed.',
      );
      return;
    }
    stdout.writeln('Wi-Fi bridge 179 installed in ${host.qualifiedName}.');
    stdout.writeln(
      'SDK levels, application ID and signing settings were preserved. Rebuild the Android app.',
    );
    final xml = File(
      '${root.path}/android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    if (xml.contains('android:networkSecurityConfig')) {
      stdout.writeln(
        'An existing networkSecurityConfig is present; keep its local HTTP allowance for the robot.',
      );
    }
  } on Object catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  }
}
