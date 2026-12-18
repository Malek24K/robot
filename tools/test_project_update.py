"""Regression tests for the installer; Python standard library only.

Run: python tools/test_project_update.py
PyYAML, when installed, supplies an additional independent syntax assertion.
"""
import contextlib
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import project_update as ui
import pubspec_merge as merge

PUBSPEC = b"""name: my_existing_vimo
version: 9.8.7+123
publish_to: none
environment:
  sdk: '>=3.9.0 <4.0.0'
dependencies:
  flutter:
    sdk: flutter
  shared_preferences: ^2.3.0
  http: ^1.5.0 # original constraint
  my_private_package:
    path: ../my_private_package
dev_dependencies:
  flutter_test:
    sdk: flutter
flutter:
  uses-material-design: true
  assets:
    - assets/user_images/
  fonts:
    - family: UserFont
      fonts:
        - asset: assets/user_fonts/Original.ttf
          weight: 400
"""

FONT_NAMES = ['NotoSansArabic-Regular.ttf', 'NotoSansArabic-Bold.ttf',
              'NotoSans-Regular.ttf', 'NotoSans-Bold.ttf', 'OFL.txt']


def snapshot(root):
    return {p.relative_to(root).as_posix(): p.read_bytes()
            for p in root.rglob('*') if p.is_file()}


def write(root, relative, data):
    path = root / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


class InstallerTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp.name).resolve()
        self.target = self.base / 'existing project with spaces'
        write(self.target, 'pubspec.yaml', PUBSPEC)
        write(self.target, 'pubspec.lock', b'original dependency lock')
        write(self.target, 'lib/main.dart', b'original main')
        write(self.target, 'lib/services/legacy.dart', b'old service removed by migration')
        write(self.target, 'lib/features/parents/retired.dart', b'old Parents feature')
        write(self.target, 'lib/data/custom_table.json', b'{"preserve_in_backup":true}')
        write(self.target, 'assets/fonts/NotoSansArabic-Regular.ttf', b'previous font')
        write(self.target, 'assets/user_images/photo.jpg', b'user image sentinel')
        write(self.target, 'assets/user_fonts/Original.ttf', b'user font sentinel')
        write(self.target, 'test/original_test.dart', b'existing test preserved')
        write(self.target, 'android/native_bridge.kt', b'native bridge sentinel')
        write(self.target, 'ios/Runner/NativeBridge.swift', b'iOS native bridge sentinel')
        write(self.target, 'android/key.properties', b'TEST-ONLY-NOT-A-REAL-KEY')
        self.before = snapshot(self.target)
        self.package = self.base / 'new source package'
        write(self.package, 'lib/main.dart', b"import 'package:vimo/app.dart';\nvoid main() {}\n")
        write(self.package, 'lib/app.dart', b'class App {}\n')
        write(self.package, 'test/presentation/sample_test.dart',
              b"import '../../lib/app.dart';\nimport 'package:vimo/main.dart';\nimport '../support.dart';\n")
        write(self.package, 'test/support.dart', b'final fixture = 1;\n')
        for name in FONT_NAMES:
            write(self.package, 'assets/fonts/' + name, ('new ' + name).encode())
        write(self.package, 'assets/branding/vimo_mark.png', b'PNG fixture')
        write(self.package, 'assets/branding/vimo_mark.svg', b'<svg/>')
        for name in ['normalbag.png', 'pinkboots.png', 'blackboots.png']:
            write(self.package, 'assets/shop/' + name, ('shop fixture ' + name).encode())
        write(self.package, 'VERIFY_AND_BUILD.cmd', b'build fixture')
        self.write_manifest()

    def tearDown(self):
        self.tmp.cleanup()

    def write_manifest(self):
        entries = [{'path': p.relative_to(self.package).as_posix(), 'sha256': ui.sha(p.read_bytes())}
                   for p in sorted(self.package.rglob('*'))
                   if p.is_file() and p.name != 'project_manifest.json']
        write(self.package, 'project_manifest.json', json.dumps({
            'schema': 1, 'operation': 'replace_lib_merge_assets', 'files': entries}).encode())

    def do_apply(self):
        with contextlib.redirect_stdout(io.StringIO()):
            return ui.apply(self.target, self.package)

    def do_restore(self):
        with contextlib.redirect_stdout(io.StringIO()):
            return ui.restore(self.target)

    def test_replace_entire_lib_and_preserve_native_identity(self):
        backup = self.do_apply()
        pubspec = (self.target / 'pubspec.yaml').read_text()
        self.assertIn('name: my_existing_vimo', pubspec)
        self.assertIn('version: 9.8.7+123', pubspec)
        self.assertIn('http: ^1.5.0 # original constraint', pubspec)
        self.assertIn('shared_preferences: ^2.3.0', pubspec)
        self.assertIn('    path: ../my_private_package', pubspec)
        self.assertFalse((self.target / 'lib/services/legacy.dart').exists())
        self.assertFalse((self.target / 'lib/features/parents').exists())
        self.assertEqual(snapshot(backup / 'original_lib'),
                         {p[4:]: data for p, data in self.before.items() if p.startswith('lib/')})
        for relative in ['android/native_bridge.kt', 'ios/Runner/NativeBridge.swift',
                         'android/key.properties', 'assets/user_images/photo.jpg',
                         'assets/user_fonts/Original.ttf', 'test/original_test.dart', 'pubspec.lock']:
            self.assertEqual((self.target / relative).read_bytes(), self.before[relative])
        self.assertFalse(ui.inside(backup, self.target))

    def test_round_trip_restores_exact_file_set_and_bytes(self):
        self.do_apply()
        self.do_restore()
        self.assertEqual(snapshot(self.target), self.before)

    def test_retired_parents_tests_are_replaced_and_restored_with_owned_bundle(self):
        write(self.target, 'test/vimo_wifi_fix/parents/old_test.dart', b'old generated Parents test')
        write(self.target, 'test/vimo_wifi_fix/parents/fixtures/old.json', b'{"retired":true}')
        write(self.target, 'test/vimo_wifi_fix/user_addition.dart', b'preserve in managed bundle backup')
        before = snapshot(self.target)
        backup = self.do_apply()
        self.assertFalse((self.target / 'test/vimo_wifi_fix/parents').exists())
        self.assertFalse((self.target / 'test/vimo_wifi_fix/user_addition.dart').exists())
        self.assertEqual((backup / 'original_tests/user_addition.dart').read_bytes(),
                         b'preserve in managed bundle backup')
        self.assertTrue((self.target / 'test/vimo_wifi_fix/presentation/sample_test.dart').is_file())
        self.assertEqual((self.target / 'test/original_test.dart').read_bytes(), b'existing test preserved')
        self.do_restore()
        self.assertEqual(snapshot(self.target), before)

    def test_shop_assets_are_merged_registered_and_restored(self):
        write(self.target, 'assets/shop/normalbag.png', b'owner previous image')
        write(self.target, 'assets/shop/owner_unrelated.png', b'owner unrelated image')
        before = snapshot(self.target)
        self.do_apply()
        for name in ['normalbag.png', 'pinkboots.png', 'blackboots.png']:
            self.assertEqual((self.target / ('assets/shop/' + name)).read_bytes(),
                             (self.package / ('assets/shop/' + name)).read_bytes())
        self.assertEqual((self.target / 'assets/shop/owner_unrelated.png').read_bytes(), b'owner unrelated image')
        self.assertEqual((self.target / 'pubspec.yaml').read_text().count('- assets/shop/'), 1)
        self.do_restore()
        self.assertEqual(snapshot(self.target), before)

    def test_whatsapp_dependencies_are_pinned_and_restored(self):
        self.do_apply()
        pubspec = (self.target / 'pubspec.yaml').read_text()
        self.assertIn('  url_launcher: 6.3.2\n', pubspec)
        self.assertIn('  share_plus: 10.1.4\n', pubspec)
        self.assertEqual(pubspec.count('  url_launcher:'), 1)
        self.assertEqual(pubspec.count('  share_plus:'), 1)
        self.do_restore()
        self.assertEqual(snapshot(self.target), self.before)

    def test_whatsapp_existing_constraints_are_reconciled_without_native_edits(self):
        raw = PUBSPEC.replace(b'  http:', b'  url_launcher: ^6.1.0 # previous\n  share_plus: ^7.0.0\n  http:')
        write(self.target, 'pubspec.yaml', raw)
        self.do_apply()
        pubspec = (self.target / 'pubspec.yaml').read_text()
        self.assertIn('url_launcher: 6.3.2  # previous', pubspec)
        self.assertIn('share_plus: 10.1.4', pubspec)
        self.assertEqual((self.target / 'android/native_bridge.kt').read_bytes(), b'native bridge sentinel')

    def test_whatsapp_dependency_override_requires_explicit_reconciliation(self):
        raw = PUBSPEC + b'\ndependency_overrides:\n  share_plus: ^13.0.0\n'
        write(self.target, 'pubspec.yaml', raw)
        before = snapshot(self.target)
        with self.assertRaises(merge.UpdateError):
            self.do_apply()
        self.assertEqual(snapshot(self.target), before)

    def test_preserved_package_name_rewrites_new_test_imports(self):
        self.do_apply()
        test = (self.target / 'test/vimo_wifi_fix/presentation/sample_test.dart').read_text()
        self.assertIn("import 'package:my_existing_vimo/app.dart';", test)
        self.assertIn("import 'package:my_existing_vimo/main.dart';", test)
        self.assertIn("import '../support.dart';", test)
        self.assertIn("'package:my_existing_vimo/app.dart'", (self.target / 'lib/main.dart').read_text())

    def test_apply_is_idempotent(self):
        self.do_apply()
        self.assertIsNone(self.do_apply())
        self.assertEqual(len(list(ui.backups_root(self.target).iterdir())), 1)

    def test_native_helpers_and_security_fixture_install_and_restore(self):
        write(self.target, 'tool/install_wifi_bridge.dart', b'previous helper')
        self.before = snapshot(self.target)
        write(self.package, 'tool/install_wifi_bridge.dart', b'new helper')
        write(self.package, 'tool/native/MainActivity.kt', b'new native template')
        write(self.package, 'test/pairing/fixtures/security1.json', b'{"fixture":true}')
        self.write_manifest()
        self.do_apply()
        self.assertEqual((self.target / 'tool/install_wifi_bridge.dart').read_bytes(), b'new helper')
        self.assertEqual((self.target / 'tool/native/MainActivity.kt').read_bytes(), b'new native template')
        self.assertEqual((self.target / 'test/vimo_wifi_fix/pairing/fixtures/security1.json').read_bytes(), b'{"fixture":true}')
        self.assertEqual((self.target / 'android/native_bridge.kt').read_bytes(), b'native bridge sentinel')
        self.do_restore()
        self.assertEqual(snapshot(self.target), self.before)

    def test_checksum_rejected_before_any_mutation(self):
        write(self.package, 'lib/app.dart', b'tampered source')
        with self.assertRaisesRegex(ui.UpdateError, 'checksum'):
            self.do_apply()
        self.assertEqual(snapshot(self.target), self.before)
        self.assertFalse(ui.backups_root(self.target).exists())

    def test_incomplete_font_payload_rejected(self):
        (self.package / 'assets/fonts/NotoSans-Bold.ttf').unlink()
        self.write_manifest()
        with self.assertRaisesRegex(ui.UpdateError, 'complete'):
            self.do_apply()
        self.assertEqual(snapshot(self.target), self.before)

    def test_custom_required_dependency_and_overrides_refused(self):
        for source in [
            PUBSPEC.replace(b'  http:', b'  flutter_bloc:\n    path: ../custom_bloc\n  http:'),
            PUBSPEC + b'dependency_overrides:\n  easy_stepper: 0.9.1\n',
            PUBSPEC.replace(b'  flutter_test:', b'  easy_stepper: 0.9.1\n  flutter_test:'),
        ]:
            with self.subTest(source=source):
                write(self.target, 'pubspec.yaml', source)
                before = snapshot(self.target)
                with self.assertRaises(ui.UpdateError):
                    self.do_apply()
                self.assertEqual(snapshot(self.target), before)

    def test_separate_override_file_refused(self):
        write(self.target, 'pubspec_overrides.yaml', b'dependency_overrides:\n  flutter_bloc:\n    path: ../custom\n')
        before = snapshot(self.target)
        with self.assertRaisesRegex(ui.UpdateError, 'pubspec_overrides'):
            self.do_apply()
        self.assertEqual(snapshot(self.target), before)

    def test_rolls_back_after_full_lib_swap_and_partial_file_writes(self):
        real_write = ui.atomic_write
        failed = False
        def fail_once(path, data):
            nonlocal failed
            if path == self.target / 'assets/fonts/NotoSans-Bold.ttf' and not failed:
                failed = True
                raise OSError('Simulated disk write failure')
            return real_write(path, data)
        with patch.object(ui, 'atomic_write', fail_once):
            with self.assertRaisesRegex(OSError, 'Simulated'):
                self.do_apply()
        self.assertTrue(failed)
        self.assertEqual(snapshot(self.target), self.before)
        journals = list(ui.backups_root(self.target).glob('*/restore.json'))
        self.assertEqual(json.loads(journals[0].read_text())['state'], 'rolled_back')

    def test_restore_rolls_back_if_a_file_write_fails(self):
        self.do_apply()
        installed = snapshot(self.target)
        real_write = ui.atomic_write
        failed = False
        def fail_once(path, data):
            nonlocal failed
            if path == self.target / 'assets/fonts/NotoSansArabic-Regular.ttf' and not failed:
                failed = True
                raise OSError('Simulated restore write failure')
            return real_write(path, data)
        with patch.object(ui, 'atomic_write', fail_once):
            with self.assertRaisesRegex(OSError, 'Simulated'):
                self.do_restore()
        self.assertTrue(failed)
        self.assertEqual(snapshot(self.target), installed)
        self.do_restore()
        self.assertEqual(snapshot(self.target), self.before)

    def test_restore_refuses_later_lib_edits(self):
        self.do_apply()
        write(self.target, 'lib/user_new_file.dart', b'new user work')
        installed = snapshot(self.target)
        with self.assertRaisesRegex(ui.UpdateError, 'changed after'):
            self.do_restore()
        self.assertEqual(snapshot(self.target), installed)

    def test_restore_refuses_later_managed_test_edits(self):
        self.do_apply()
        write(self.target, 'test/vimo_wifi_fix/user_new_test.dart', b'later test work')
        installed = snapshot(self.target)
        with self.assertRaisesRegex(ui.UpdateError, 'Managed tests changed after'):
            self.do_restore()
        self.assertEqual(snapshot(self.target), installed)

    def test_restore_refuses_corrupted_managed_test_backup(self):
        write(self.target, 'test/vimo_wifi_fix/parents/old_test.dart', b'old Parents test')
        backup = self.do_apply()
        write(backup, 'original_tests/parents/old_test.dart', b'corrupted test backup')
        installed = snapshot(self.target)
        with self.assertRaisesRegex(ui.UpdateError, 'test backup failed'):
            self.do_restore()
        self.assertEqual(snapshot(self.target), installed)

    def test_failed_managed_test_swap_rolls_back_lib_and_tests(self):
        write(self.target, 'test/vimo_wifi_fix/parents/old_test.dart', b'old Parents test')
        before = snapshot(self.target)
        real_rename = Path.rename
        def fail_staged_tests(source, destination):
            if source.name == 'staging_tests':
                raise OSError('Simulated test directory swap failure')
            return real_rename(source, destination)
        with patch.object(Path, 'rename', fail_staged_tests):
            with self.assertRaisesRegex(OSError, 'test directory swap'):
                self.do_apply()
        self.assertEqual(snapshot(self.target), before)

    def test_missing_test_bundle_is_rejected_before_deleting_old_namespace(self):
        for path in (self.package / 'test').rglob('*'):
            if path.is_file():
                path.unlink()
        self.write_manifest()
        write(self.target, 'test/vimo_wifi_fix/parents/old_test.dart', b'old Parents test')
        before = snapshot(self.target)
        with self.assertRaisesRegex(ui.UpdateError, 'test bundle is missing'):
            self.do_apply()
        self.assertEqual(snapshot(self.target), before)

    def test_restore_refuses_later_asset_or_pubspec_edits(self):
        self.do_apply()
        for relative in ['pubspec.yaml', 'assets/branding/vimo_mark.png']:
            with self.subTest(relative=relative):
                previous = (self.target / relative).read_bytes()
                write(self.target, relative, b'later user edit')
                installed = snapshot(self.target)
                with self.assertRaisesRegex(ui.UpdateError, 'changed after'):
                    self.do_restore()
                self.assertEqual(snapshot(self.target), installed)
                write(self.target, relative, previous)

    def test_restore_refuses_corrupted_original_backup(self):
        backup = self.do_apply()
        write(backup, 'original_lib/main.dart', b'corruption')
        installed = snapshot(self.target)
        with self.assertRaisesRegex(ui.UpdateError, 'verification'):
            self.do_restore()
        self.assertEqual(snapshot(self.target), installed)

    def test_unsafe_paths_rejected(self):
        for relative in ['../lib/x.dart', '/lib/x.dart', 'lib/../x.dart',
                         r'lib\x.dart', 'C:/lib/x.dart', 'android/bridge.kt',
                         'assets/unrelated/new.png', 'pubspec.yaml']:
            with self.subTest(relative=relative):
                with self.assertRaises(ui.UpdateError):
                    ui.relative_path(relative)

    @unittest.skipIf(sys.platform == 'win32', 'Windows symlink capability varies')
    def test_symlink_in_lib_refused_without_touching_external_file(self):
        outside = self.base / 'outside.dart'
        outside.write_bytes(b'do not change')
        (self.target / 'lib/linked.dart').symlink_to(outside)
        with self.assertRaisesRegex(ui.UpdateError, 'symlink'):
            self.do_apply()
        self.assertEqual(outside.read_bytes(), b'do not change')

    @unittest.skipIf(sys.platform == 'win32', 'Windows symlink capability varies')
    def test_symlink_asset_folder_refused(self):
        outside = self.base / 'outside assets'
        outside.mkdir()
        (self.target / 'assets/branding').symlink_to(outside, target_is_directory=True)
        with self.assertRaisesRegex(ui.UpdateError, 'symlink'):
            self.do_apply()
        self.assertEqual(list(outside.iterdir()), [])

    @unittest.skipIf(sys.platform == 'win32', 'Windows symlink capability varies')
    def test_symlink_owned_test_namespace_refused(self):
        outside = self.base / 'outside tests'
        outside.mkdir()
        (self.target / 'test/vimo_wifi_fix').symlink_to(outside, target_is_directory=True)
        with self.assertRaisesRegex(ui.UpdateError, 'symlink test namespace'):
            self.do_apply()
        self.assertEqual(list(outside.iterdir()), [])

    @unittest.skipIf(sys.platform == 'win32', 'Windows symlink capability varies')
    def test_symlink_shop_asset_folder_refused(self):
        outside = self.base / 'outside shop'
        outside.mkdir()
        (self.target / 'assets/shop').symlink_to(outside, target_is_directory=True)
        with self.assertRaisesRegex(ui.UpdateError, 'symlink'):
            self.do_apply()
        self.assertEqual(list(outside.iterdir()), [])

    def test_missing_native_project_shape_rejected(self):
        with self.assertRaisesRegex(ui.UpdateError, 'existing Flutter'):
            ui.project_root(str(self.base))


class PubspecTests(unittest.TestCase):
    def test_dependencies_assets_and_fonts_are_merged_once(self):
        source = PUBSPEC.replace(b'  http:', b'  easy_stepper: ^0.9.1 # old version\n  http:')
        output, name = merge.merge_pubspec(source)
        text = output.decode()
        self.assertEqual(name, 'my_existing_vimo')
        for package, version in {**merge.REQUIRED, **merge.DEV_REQUIRED}.items():
            self.assertEqual(text.count(package + ':'), 1)
            self.assertIn(package + ': ' + version, text)
        self.assertIn('easy_stepper: ^1.2.0  # old version', text)
        self.assertIn('    - assets/user_images/', text)
        self.assertIn('    - family: UserFont', text)
        self.assertEqual(text.count('family: VimoArabic'), 1)
        self.assertEqual(text.count('family: VimoLatin'), 1)
        self.assertEqual(text.count('- assets/shop/'), 1)
        self.assertEqual(merge.merge_pubspec(output)[0], output)
        try:
            import yaml
        except ImportError:
            return
        parsed = yaml.safe_load(output)
        self.assertEqual(parsed['name'], 'my_existing_vimo')
        self.assertEqual(parsed['version'], '9.8.7+123')
        self.assertEqual([f['family'] for f in parsed['flutter']['fonts']], ['UserFont', 'VimoArabic', 'VimoLatin'])

    def test_existing_vimo_families_replaced_and_other_fonts_preserved(self):
        source = PUBSPEC + b'    - family: VimoArabic\n      fonts:\n        - asset: assets/outdated.ttf\n'
        output, _ = merge.merge_pubspec(source)
        self.assertNotIn(b'assets/outdated.ttf', output)
        self.assertIn(b'family: UserFont', output)
        self.assertEqual(output.count(b'family: VimoArabic'), 1)
        self.assertEqual(merge.merge_pubspec(output)[0], output)

    def test_crlf_bom_preserved(self):
        source = b'\xef\xbb\xbf' + PUBSPEC.replace(b'\n', b'\r\n')
        output, _ = merge.merge_pubspec(source)
        self.assertTrue(output.startswith(b'\xef\xbb\xbf'))
        self.assertNotIn(b'\n', output.replace(b'\r\n', b''))

    def test_empty_flutter_header_without_trailing_newline(self):
        source = PUBSPEC.split(b'flutter:\n  uses-material-design:')[0] + b'flutter:'
        output, _ = merge.merge_pubspec(source)
        self.assertIn(b'flutter:\n  uses-material-design: true\n', output)
        self.assertEqual(merge.merge_pubspec(output)[0], output)

    def test_empty_asset_and_font_lists(self):
        source = PUBSPEC.split(b'flutter:\n  uses-material-design:')[0] + b'flutter:\n  assets: []\n  fonts: []\n'
        output, _ = merge.merge_pubspec(source)
        self.assertIn(b'  assets:\n    - assets/branding/\n', output)
        self.assertIn(b'  fonts:\n    - family: VimoArabic\n', output)
        self.assertEqual(merge.merge_pubspec(output)[0], output)

    def test_unsupported_yaml_is_refused_not_corrupted(self):
        for source in [
            PUBSPEC.replace(b'  assets:\n    - assets/user_images/', b'  assets: [assets/user_images/]'),
            PUBSPEC.replace(b'  http:', b'  "flutter_bloc": ^9.1.1\n  http:'),
            PUBSPEC + b'dependencies:\n  other: ^1.0.0\n',
            PUBSPEC.replace(b'    - family: UserFont', b'    - {family: UserFont}'),
        ]:
            with self.subTest(source=source):
                with self.assertRaises(merge.UpdateError):
                    merge.merge_pubspec(source)


if __name__ == '__main__':
    unittest.main(verbosity=2)
