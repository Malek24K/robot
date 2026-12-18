/// Display branding only. Application IDs, persistent keys and wire protocol
/// names deliberately remain stable so a rename does not erase pairing data.
const vimoLauncherLabel = 'VIMO | فيمو';

String _androidLabel(String tag, {required bool addIfMissing}) {
  final label = RegExp(r'''\sandroid:label\s*=\s*(?:"[^"]*"|'[^']*')''');
  if (label.hasMatch(tag)) {
    return tag.replaceFirst(label, ' android:label="$vimoLauncherLabel"');
  }
  if (!addIfMissing) return tag;
  return tag.replaceFirst('<application', '<application android:label="$vimoLauncherLabel"');
}

String applyAndroidBranding(String manifest) {
  final application = RegExp(r'<application\b[^>]*>');
  if (application.allMatches(manifest).length != 1) {
    throw StateError('Expected one Android application element for VIMO branding.');
  }
  var result = manifest.replaceFirstMapped(application,
      (match) => _androidLabel(match.group(0)!, addIfMissing: true));
  // An explicitly labelled Activity overrides the application launcher label.
  result = result.replaceAllMapped(RegExp(r'<activity\b[^>]*>'),
      (match) => _androidLabel(match.group(0)!, addIfMissing: false));
  return result;
}

String applyIosBranding(String plist) {
  var result = plist;
  for (final entry in {
    'CFBundleDisplayName': vimoLauncherLabel,
    'CFBundleName': 'VIMO',
  }.entries) {
    final existing = RegExp('<key>${entry.key}</key>\\s*<string>[\\s\\S]*?</string>');
    final replacement = '<key>${entry.key}</key><string>${entry.value}</string>';
    if (existing.hasMatch(result)) {
      result = result.replaceAll(existing, replacement);
    } else {
      final end = result.lastIndexOf('</dict>');
      if (end < 0) throw StateError('Invalid iOS Info.plist for VIMO branding.');
      result = '${result.substring(0, end)}$replacement\n${result.substring(end)}';
    }
  }
  return result;
}
