import 'dart:io';

/// Deliberately supports ordinary Flutter Android hosts, not arbitrary flavors
/// or a custom Activity. Never replaces custom native logic silently.
class AndroidHost {
  const AndroidHost({
    required this.packageName,
    required this.className,
    required this.source,
  });
  final String packageName;
  final String className;
  final File source;
  String get qualifiedName => '$packageName.$className';
}

String? _attribute(String text, String name) =>
    RegExp('$name\\s*=\\s*["\']([^"\']+)["\']').firstMatch(text)?.group(1);

AndroidHost resolveAndroidHost(Directory root) {
  final app = '${root.path}/android/app';
  final manifest = File('$app/src/main/AndroidManifest.xml');
  if (!manifest.existsSync())
    throw StateError(
      'Missing AndroidManifest.xml. Select the existing Flutter project with its android folder.',
    );
  final xml = manifest.readAsStringSync();
  final gradle = [
    File('$app/build.gradle.kts'),
    File('$app/build.gradle'),
  ].where((f) => f.existsSync()).toList();
  if (gradle.length != 1)
    throw StateError('Expected exactly one Android app Gradle file.');
  final namespace =
      RegExp(
        r'''^\s*namespace\s*(?:=\s*)?["']([A-Za-z_][\w.]*)["']''',
        multiLine: true,
      ).firstMatch(gradle.single.readAsStringSync())?.group(1) ??
      _attribute(
        RegExp(r'<manifest\b[^>]*>').firstMatch(xml)?.group(0) ?? '',
        'package',
      );
  final launchers = RegExp(r'<activity\s+([^>]*?)>([\s\S]*?)</activity\s*>')
      .allMatches(xml)
      .where(
        (m) =>
            m.group(2)!.contains('android.intent.action.MAIN') &&
            m.group(2)!.contains('android.intent.category.LAUNCHER'),
      )
      .toList();
  if (launchers.length != 1 || xml.contains('<activity-alias')) {
    throw StateError(
      'Cannot safely identify one launcher Activity. Custom/alias hosts need manual integration.',
    );
  }
  final declared = _attribute(launchers.single.group(1)!, 'android:name');
  if (declared == null || declared.contains(r'$')) {
    throw StateError('Launcher Activity must have a literal android:name.');
  }
  String qualified;
  if (declared.startsWith('.') || !declared.contains('.')) {
    if (namespace == null)
      throw StateError(
        'Cannot resolve launcher: Android namespace must be a literal string.',
      );
    qualified = '$namespace${declared.startsWith('.') ? '' : '.'}$declared';
  } else {
    qualified = declared;
  }
  if (!RegExp(r'^[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)+$').hasMatch(qualified)) {
    throw StateError('Unsupported Activity name: $qualified');
  }
  final split = qualified.lastIndexOf('.');
  final packageName = qualified.substring(0, split);
  final className = qualified.substring(split + 1);
  final matches = <File>[];
  for (final language in ['kotlin', 'java']) {
    final dir = Directory('$app/src/main/$language');
    if (!dir.existsSync()) continue;
    for (final item
        in dir
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()) {
      if (!item.path.endsWith('.kt') && !item.path.endsWith('.java')) continue;
      final source = item.readAsStringSync();
      final pkg = RegExp(
        r'^\s*package\s+([\w.]+)',
        multiLine: true,
      ).firstMatch(source)?.group(1);
      if (pkg == packageName &&
          RegExp('\\bclass\\s+$className\\b').hasMatch(source))
        matches.add(item);
    }
  }
  if (matches.length != 1) {
    throw StateError(
      'Expected one source for $qualified; found ${matches.length}. '
      'No native files were replaced. Check the manifest and source-set configuration.',
    );
  }
  if (!matches.single.path.endsWith('.kt')) {
    throw StateError(
      'This host is Java. Merge the supplied native bridge manually into your Activity. '
      'Your Java Activity has NOT been overwritten.',
    );
  }
  return AndroidHost(
    packageName: packageName,
    className: className,
    source: matches.single,
  );
}

String _normalized(String source, String className) => source
    .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
    .replaceAll(RegExp(r'//[^\r\n]*'), '')
    .replaceAll(RegExp(r'^\s*package\s+[\w.]+\s*;?', multiLine: true), '')
    .replaceAll(RegExp('\\b$className\\b'), 'MainActivity')
    .replaceAll(RegExp(r'\s+'), '');

bool _plainFlutterHost(String text, String className) {
  final body = text
      .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
      .replaceAll(RegExp(r'//[^\r\n]*'), '')
      .replaceAll(
        RegExp(r'^\s*(?:package|import)\s+[^\r\n]+', multiLine: true),
        '',
      )
      .trim();
  return RegExp(
    '^(?:public\\s+)?class\\s+$className\\s*:\\s*'
    r'(?:io\.flutter\.embedding\.android\.)?FlutterActivity\s*\(\s*\)\s*(?:\{\s*\})?\s*$',
  ).hasMatch(body);
}

/// Resolve the Activity Android actually launches, rather than copying an
/// unreferenced MainActivity to a hard-coded dev/nuno/... directory.
AndroidHost installAndroidBridge(
  Directory root, {
  bool dryRun = false,
  Directory? bridgeTools,
}) {
  final host = resolveAndroidHost(root);
  final old = host.source.readAsStringSync();
  final toolRoot = bridgeTools ?? Directory('${root.path}/tool');
  final template = File(
    '${toolRoot.path}/native/MainActivity.kt',
  ).readAsStringSync();
  final legacy = ['140', '141', '142', '178'].map(
    (version) =>
        File('${toolRoot.path}/native/legacy/MainActivity_v$version.kt.txt'),
  );
  final known =
      _plainFlutterHost(old, host.className) ||
      _normalized(old, host.className) ==
          _normalized(template, 'MainActivity') ||
      legacy.any(
        (file) =>
            file.existsSync() &&
            _normalized(old, host.className) ==
                _normalized(file.readAsStringSync(), 'MainActivity'),
      );
  if (!known) {
    throw StateError(
      'Custom native Activity detected at ${host.source.path}. '
      'It has NOT been overwritten. Merge tool/native/MainActivity.kt into this Activity, '
      'keeping its package and class name, then rebuild; or use a clean folder from this release.',
    );
  }
  final replacement = template
      .replaceFirst(
        RegExp(r'^package\s+[\w.]+', multiLine: true),
        'package ${host.packageName}',
      )
      .replaceFirst('class MainActivity :', 'class ${host.className} :');
  _verifyBridgeText(replacement);
  if (dryRun) return host;
  if (old != replacement) {
    final backup = File(
      '${root.path}/.nuno-native-backups/${host.qualifiedName}.before-wifi-fix-v179.kt.txt',
    );
    if (!backup.existsSync()) {
      backup.parent.createSync(recursive: true);
      backup.writeAsStringSync(old);
    }
    host.source.writeAsStringSync(replacement);
  }
  verifyAndroidBridge(root);
  return host;
}

AndroidHost verifyAndroidBridge(Directory root) {
  final host = resolveAndroidHost(root);
  final text = host.source.readAsStringSync();
  _verifyBridgeText(text);
  return host;
}

void _verifyBridgeText(String text) {
  for (final token in [
    '"nuno/wifi_setup"',
    '"nuno/local_network"',
    '"useConnected"',
    '"settings"',
    '"bridgeInfo"',
    'bindProcessToNetwork',
    'releaseSetupRoute',
    'VIMO_NATIVE_BRIDGE_VERSION = 179',
  ]) {
    if (!text.contains(token))
      throw StateError('Native bridge missing from active Activity: $token');
  }
}
