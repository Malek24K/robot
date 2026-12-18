import 'dart:io';
import 'android_bridge.dart';
import 'branding.dart';

Future<void> run(String executable, List<String> args) async {
  stdout.writeln('> $executable ${args.join(' ')}');
  final process = await Process.start(executable, args,
      runInShell: Platform.isWindows, mode: ProcessStartMode.inheritStdio);
  final code = await process.exitCode;
  if (code != 0) throw ProcessException(executable, args, 'Command failed', code);
}
void copyTree(Directory source, Directory target) {
  target.createSync(recursive: true);
  for (final item in source.listSync(followLinks: false)) {
    final name = item.uri.pathSegments.where((p) => p.isNotEmpty).last;
    final path = '${target.path}${Platform.pathSeparator}$name';
    if (item is Directory) copyTree(item, Directory(path));
    if (item is File) item.copySync(path);
    if (item is Link) Link(path).createSync(item.targetSync());
  }
}

/// Generates platform scaffolding with the user's installed Flutter, then
/// applies the VIMO Wi-Fi permissions/native bridge. Safe to rerun in THIS app.
Future<void> main(List<String> args) async {
  Directory? temp;
  try {
    final root = File.fromUri(Platform.script).parent.parent.absolute;
    if (!File('${root.path}/lib/main.dart').existsSync()) throw StateError('Missing VIMO app source');
    var target = 36;
    for (final arg in args) {
      if (arg.startsWith('--android-target=')) target = int.parse(arg.split('=').last);
      else throw ArgumentError('Unknown option: $arg');
    }
    if (target != 36 && target != 37) throw ArgumentError('Supported targets: 36 or 37');
    if (!Directory('${root.path}/android').existsSync() || !Directory('${root.path}/ios').existsSync()) {
      // Keep the historical application ID so an in-place signed update retains data.
      temp = Directory.systemTemp.createTempSync('vimo_wifi_native_');
      final generated = Directory('${temp.path}/nuno_companion');
      await run('flutter', ['create', '--no-pub', '--project-name', 'nuno_companion',
        '--org', 'dev.nuno', '--platforms=android,ios', '--android-language', 'kotlin', generated.path]);
      for (final platform in ['android', 'ios']) {
        final destination = Directory('${root.path}/$platform');
        if (!destination.existsSync()) copyTree(Directory('${generated.path}/$platform'), destination);
      }
      final metadata = File('${generated.path}/.metadata');
      if (metadata.existsSync() && !File('${root.path}/.metadata').existsSync()) {
        metadata.copySync('${root.path}/.metadata');
      }
    }
    final android = '${root.path}/android/app';
    final manifest = File('$android/src/main/AndroidManifest.xml');
    // Fail safely on custom Activities before modifying their Android manifest.
    final host = installAndroidBridge(root);
    stdout.writeln('VIMO native bridge installed in ACTIVE Activity: ${host.qualifiedName}');
    stdout.writeln('Native source: ${host.source.path}');
    var xml = manifest.readAsStringSync();
    // This is a Wi-Fi-only build, including upgrades from the old bootstrap.
    xml = xml.replaceAll(RegExp(r'\s*<uses-permission\b[^>]*android:name="android\.permission\.(?:BLUETOOTH[^"\s]*|ACCESS_FINE_LOCATION|NEARBY_WIFI_DEVICES|ACCESS_LOCAL_NETWORK|INTERNET|ACCESS_NETWORK_STATE|CHANGE_NETWORK_STATE|ACCESS_WIFI_STATE|CHANGE_WIFI_STATE|CHANGE_WIFI_MULTICAST_STATE)"[^>]*/>'), '');
    xml = xml.replaceAll(RegExp(r'\s*<uses-feature\b[^>]*android:name="android\.hardware\.bluetooth_le"[^>]*/>'), '');
    final permissions = '''
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
    <uses-permission android:name="android.permission.CHANGE_NETWORK_STATE" />
    <uses-permission android:name="android.permission.ACCESS_WIFI_STATE" />
    <uses-permission android:name="android.permission.CHANGE_WIFI_STATE" />
    <uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE" />
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" android:maxSdkVersion="32" />
    <uses-permission android:name="android.permission.NEARBY_WIFI_DEVICES" android:usesPermissionFlags="neverForLocation" />
    ${target >= 37 ? '<uses-permission android:name="android.permission.ACCESS_LOCAL_NETWORK" />' : ''}
''';
    xml = xml.replaceFirst('<application', '$permissions    <application');
    xml = xml.replaceAll(RegExp(r'\sandroid:allowBackup="[^"]*"'), '')
        .replaceAll(RegExp(r'\sandroid:usesCleartextTraffic="[^"]*"'), '');
    xml = xml.replaceFirst('<application', '<application android:allowBackup="false" android:usesCleartextTraffic="true"');
    xml = applyAndroidBranding(xml);
    manifest.writeAsStringSync(xml);
    final kts = File('$android/build.gradle.kts');
    final groovy = File('$android/build.gradle');
    if (kts.existsSync()) {
      var text = kts.readAsStringSync();
      text = text.replaceFirst(RegExp(r'compileSdk\s*=\s*[^\r\n]+'), 'compileSdk = $target')
          .replaceFirst(RegExp(r'minSdk\s*=\s*[^\r\n]+'), 'minSdk = 23')
          .replaceFirst(RegExp(r'targetSdk\s*=\s*[^\r\n]+'), 'targetSdk = $target');
      kts.writeAsStringSync(text);
    } else if (groovy.existsSync()) {
      var text = groovy.readAsStringSync();
      text = text.replaceFirst(RegExp(r'compileSdk(?:Version)?\s+[^\r\n]+'), 'compileSdk $target')
          .replaceFirst(RegExp(r'minSdk(?:Version)?\s+[^\r\n]+'), 'minSdk 23')
          .replaceFirst(RegExp(r'targetSdk(?:Version)?\s+[^\r\n]+'), 'targetSdk $target');
      groovy.writeAsStringSync(text);
    } else { throw StateError('Unrecognized Gradle template'); }
    final plist = File('${root.path}/ios/Runner/Info.plist');
    var info = plist.readAsStringSync();
    for (final key in ['NSBluetoothAlwaysUsageDescription', 'NSBluetoothPeripheralUsageDescription', 'NSLocalNetworkUsageDescription']) {
      info = info.replaceAll(RegExp('<key>$key</key>\\s*<string>[\\s\\S]*?</string>'), '');
    }
    info = info.replaceAll(RegExp(r'<key>NSBonjourServices</key>\s*<array>[\s\S]*?</array>'), '');
    info = info.replaceAll(RegExp(r'<key>NSAppTransportSecurity</key>\s*<dict>[\s\S]*?</dict>'), '');
    final end = info.lastIndexOf('</dict>');
    if (end < 0) throw StateError('Invalid Info.plist');
    info = '${info.substring(0, end)}\n'
      '<key>NSBonjourServices</key><array><string>_nuno._tcp</string></array>\n'
      '<key>NSLocalNetworkUsageDescription</key>\n'
      '<string>يستخدم فيمو الشبكة المحلية لإعداد روبوتك والتواصل معه عبر شبكة البيت.</string>\n'
      '<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>\n'
      '${info.substring(end)}';
    info = applyIosBranding(info);
    plist.writeAsStringSync(info);
    final podfile = File('${root.path}/ios/Podfile');
    if (podfile.existsSync()) {
      var pod = podfile.readAsStringSync();
      if (RegExp(r'^#?\s*platform :ios', multiLine: true).hasMatch(pod)) {
        pod = pod.replaceFirst(RegExp(r'^#?\s*platform :ios[^\r\n]*', multiLine: true), "platform :ios, '13.0'");
      } else { pod = "platform :ios, '13.0'\n$pod"; }
      podfile.writeAsStringSync(pod);
    }
    final pbx = File('${root.path}/ios/Runner.xcodeproj/project.pbxproj');
    if (pbx.existsSync()) pbx.writeAsStringSync(pbx.readAsStringSync().replaceAll(
        RegExp(r'IPHONEOS_DEPLOYMENT_TARGET = (?:1[0-2](?:\.\d+)?);'), 'IPHONEOS_DEPLOYMENT_TARGET = 13.0;'));
    stdout.writeln('VIMO Wi-Fi native setup complete. Android target=$target, minSdk=23.');
    stdout.writeln('Next: flutter pub get && flutter analyze && flutter test && flutter build apk --debug');
  } catch (e) {
    stderr.writeln('Native setup failed: $e');
    exitCode = 1;
  } finally {
    if (temp?.existsSync() == true) temp!.deleteSync(recursive: true);
  }
}
