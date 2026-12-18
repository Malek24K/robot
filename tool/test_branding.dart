import 'branding.dart';

void require(bool value, String message) {
  if (!value) throw StateError(message);
}
void main() {
  var passed = 0;
  void test(String name, void Function() check) {
    check(); passed++; print('PASS $name');
  }
  test('Android literal, resource and absent labels become bilingual VIMO', () {
    for (final label in [' android:label="NUNO"', ' android:label="@string/app_name"',
        " android:label='nuno_companion'", '']) {
      final input = '<manifest package="dev.nuno.nuno_companion"><application$label '
          'android:name="some.App"><activity android:name=".MainActivity"/></application></manifest>';
      final output = applyAndroidBranding(input);
      require(output.contains('android:label="VIMO | فيمو"'), 'missing VIMO label');
      require(output.contains('package="dev.nuno.nuno_companion"'), 'package changed');
      require(output.contains('android:name="some.App"'), 'application class changed');
      require(applyAndroidBranding(output) == output, 'not idempotent');
    }
  });
  test('explicit Activity labels cannot override the new launcher label', () {
    final output = applyAndroidBranding('<application android:label="NUNO">'
        '<activity android:name=".MainActivity" android:label="Old name">'
        '</activity></application>');
    require(RegExp('android:label="VIMO \\| فيمو"').allMatches(output).length == 2,
        'Activity label not changed');
    require(output.contains('android:name=".MainActivity"'), 'Activity changed');
  });
  test('malformed Android manifest fails rather than silently omitting branding', () {
    var rejected = false;
    try { applyAndroidBranding('<manifest/>'); } on StateError { rejected = true; }
    require(rejected, 'invalid manifest accepted');
  });
  test('iOS changes display names but preserves bundle ID and networking keys', () {
    final output = applyIosBranding('<plist><dict><key>CFBundleIdentifier</key>'
        '<string>dev.nuno.nunoCompanion</string><key>CFBundleDisplayName</key>'
        '<string>Nuno Companion</string><key>CFBundleName</key><string>nuno_companion</string>'
        '<key>NSBonjourServices</key><array><string>_nuno._tcp</string></array></dict></plist>');
    require(output.contains('<key>CFBundleDisplayName</key><string>VIMO | فيمو</string>'), 'wrong display name');
    require(output.contains('<key>CFBundleName</key><string>VIMO</string>'), 'wrong bundle name');
    require(output.contains('dev.nuno.nunoCompanion'), 'bundle ID changed');
    require(output.contains('_nuno._tcp'), 'discovery contract changed');
    require(applyIosBranding(output) == output, 'iOS branding not idempotent');
  });
  test('iOS missing display names are added once', () {
    final output = applyIosBranding('<plist><dict></dict></plist>');
    require(output.contains('<string>VIMO | فيمو</string>'), 'missing display name');
    require(applyIosBranding(output) == output, 'duplicate iOS names');
  });
  print('$passed platform branding tests passed.');
}
