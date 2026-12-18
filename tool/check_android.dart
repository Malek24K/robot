import 'dart:io';
import 'android_bridge.dart';

void main() {
  try {
    final root = File.fromUri(Platform.script).parent.parent.absolute;
    final host = verifyAndroidBridge(root);
    stdout.writeln('PASS: active Activity ${host.qualifiedName} has VIMO Android bridge v141.');
    stdout.writeln(host.source.path);
    stdout.writeln('This is a source check, not proof that the APK on your phone has been rebuilt.');
  } catch (e) {
    stderr.writeln('FAIL: $e');
    exitCode = 1;
  }
}
