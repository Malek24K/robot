"""Behavior tests for the actual shop replacement and failure/restore paths."""
from pathlib import Path
import importlib.util
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import apply_shop_fix as repair

PUBSPEC = b'''name: nuno_original
version: 4.8.2+93
environment:
  sdk: ">=3.9.0 <4.0.0"
dependencies:
  flutter:
    sdk: flutter
  flutter_bloc: ^9.0.0
  equatable: ^2.0.7
  file_picker: ^10.3.10
  another_package: ^2.4.0
flutter:
  assets:
    - assets/keep/
'''


class MergeTests(unittest.TestCase):
    def test_adds_missing_two_plugins_without_altering_identity_or_existing_constraints(self):
        merged, name, added = repair.merge_pubspec(PUBSPEC)
        self.assertEqual(name,'nuno_original')
        self.assertEqual(added,['url_launcher','share_plus'])
        self.assertIn(b'flutter_bloc: ^9.0.0',merged)
        self.assertIn(b'url_launcher: 6.3.2',merged)
        self.assertIn(b'share_plus: 10.1.4',merged)
        self.assertIn(b'version: 4.8.2+93',merged)
        self.assertIn(b'    - assets/keep/',merged)
        self.assertEqual(repair.merge_pubspec(merged)[0],merged)

    def test_existing_custom_dependency_is_preserved_byte_for_byte(self):
        value=PUBSPEC.replace(b'  another_package:',b'  share_plus:\n    path: ../custom_share\n  url_launcher: ^6.3.2\n  another_package:')
        merged,_,added=repair.merge_pubspec(value)
        self.assertEqual(merged,value)
        self.assertEqual(added,[])

    def test_utf8_bom_crlf_and_trailing_comments_survive(self):
        value=b'\xef\xbb\xbf'+PUBSPEC.replace(b'flutter_bloc: ^9.0.0',b'flutter_bloc: ^9.0.0 # preserve this').replace(b'\n',b'\r\n')
        merged,_,_=repair.merge_pubspec(value)
        self.assertTrue(merged.startswith(b'\xef\xbb\xbf'))
        self.assertIn(b'^9.0.0 # preserve this\r\n',merged)
        self.assertNotIn(b'\n',merged.replace(b'\r\n',b''))

    def test_duplicate_or_inline_dependency_yaml_refused(self):
        for value in [PUBSPEC+b'\ndependencies:\n  foo: 1.0.0\n',PUBSPEC.replace(b'dependencies:\n',b'dependencies: {flutter: sdk}\n'),PUBSPEC.replace(b'  equatable:',b'  flutter_bloc: ^9.1.1\n  equatable:')]:
            with self.subTest(value=value),self.assertRaises(repair.RepairError): repair.merge_pubspec(value)

    def test_dev_or_override_conflicts_refused_before_mutation(self):
        for tail in [b'\ndev_dependencies:\n  share_plus: 10.1.4\n',b'\ndependency_overrides:\n  share_plus: 11.0.0\n']:
            with self.subTest(tail=tail),self.assertRaises(repair.RepairError):repair.merge_pubspec(PUBSPEC+tail)
        with self.assertRaises(repair.RepairError):repair.merge_pubspec(PUBSPEC,b'dependency_overrides:\n  share_plus: 11.0.0\n')

    def test_imports_and_exports_adapt_without_rewriting_ui_strings_or_third_party_imports(self):
        source=b'''import 'package:vimo/features/shop/domain/entities/shop_models.dart';
export "package:vimo/core/theme/app_theme.dart";
import 'package:equatable/equatable.dart';
const note = "package:vimo is only a label";
'''
        result=repair.adapt_dart(source,'vimo','nuno_original')
        self.assertIn(b"import 'package:nuno_original/features/shop/",result)
        self.assertIn(b'export "package:nuno_original/core/',result)
        self.assertIn(b"import 'package:equatable/",result)
        self.assertIn(b'"package:vimo is only a label"',result)


class InstallTests(unittest.TestCase):
    def setUp(self):
        self.temporary=tempfile.TemporaryDirectory(prefix='vimo_shop_repair_test_')
        self.addCleanup(self.temporary.cleanup)
        self.base=Path(self.temporary.name)
        self.project=self.base/'project with spaces'
        self.project.mkdir()
        (self.project/'pubspec.yaml').write_bytes(PUBSPEC)
        (self.project/'lib/features/shop').mkdir(parents=True)
        (self.project/'lib/features/shop/legacy.dart').write_text('old code\n')
        (self.project/'lib/main.dart').write_text('void main() {}\n')
        (self.project/'android').mkdir()
        (self.project/'android/identity.txt').write_bytes(b'com.owner.nuno.signing.unchanged')
        self.payload=self.base/'package'
        self.payload.mkdir()
        shutil.copytree(repair.PACKAGE/'shop',self.payload/'shop')
        shutil.copyfile(repair.PACKAGE/'shop_manifest.json',self.payload/'shop_manifest.json')
        self.original=self.snapshot(self.project)

    @staticmethod
    def snapshot(root):
        return {p.relative_to(root).as_posix():p.read_bytes() for p in root.rglob('*') if p.is_file()}

    def test_real_payload_valid_and_old_files_removed_only_inside_shop(self):
        result=repair.apply(self.project,self.payload)
        self.assertEqual(result['status'],'applied')
        self.assertIn('legacy.dart',result['removed_shop_files'])
        self.assertFalse((self.project/'lib/features/shop/legacy.dart').exists())
        self.assertEqual((self.project/'lib/main.dart').read_bytes(),self.original['lib/main.dart'])
        self.assertEqual((self.project/'android/identity.txt').read_bytes(),self.original['android/identity.txt'])
        for p in (self.project/'lib/features/shop').rglob('*.dart'):
            self.assertNotIn("import 'package:vimo/",p.read_text())
        self.assertEqual(Path(result['backup']).parent,self.base/'project with spaces_VIMO_SHOP_BACKUPS')
        self.assertEqual((Path(result['backup'])/'original_shop/legacy.dart').read_text(),'old code\n')

    def test_check_is_read_only_including_no_backup_folder(self):
        result=repair.apply(self.project,self.payload,check=True)
        self.assertEqual(result['status'],'check')
        self.assertTrue(result['changed'])
        self.assertEqual(self.snapshot(self.project),self.original)
        self.assertFalse(repair.backup_root(self.project).exists())

    def test_reapply_idempotent_and_restore_exact_original(self):
        first=repair.apply(self.project,self.payload)
        before=sorted(repair.backup_root(self.project).iterdir())
        second=repair.apply(self.project,self.payload)
        self.assertEqual(second['status'],'unchanged')
        self.assertEqual(before,sorted(repair.backup_root(self.project).iterdir()))
        restored=repair.restore(self.project)
        self.assertEqual(restored['status'],'restored')
        self.assertEqual(self.snapshot(self.project),self.original)
        self.assertTrue((Path(first['backup'])/'restore.json').is_file())

    def test_modified_shop_or_pubspec_blocks_restore(self):
        repair.apply(self.project,self.payload)
        p=self.project/'lib/features/shop/presentation/shop_route.dart'
        p.write_text(p.read_text()+'\n// user edit\n')
        snapshot=self.snapshot(self.project)
        with self.assertRaises(repair.RepairError):repair.restore(self.project)
        self.assertEqual(self.snapshot(self.project),snapshot)

    def test_apply_rolls_back_when_pubspec_write_fails(self):
        original_write=repair._atomic_write
        def fail(path,data):
            if path==self.project/'pubspec.yaml':raise OSError('simulated interrupted write')
            return original_write(path,data)
        with patch.object(repair,'_atomic_write',side_effect=fail):
            with self.assertRaises(OSError):repair.apply(self.project,self.payload)
        self.assertEqual(self.snapshot(self.project),self.original)
        self.assertFalse((repair.backup_root(self.project)/'apply.lock').exists())

    def test_restore_rolls_back_when_receipt_write_fails_after_pubspec(self):
        result=repair.apply(self.project,self.payload)
        applied=self.snapshot(self.project)
        receipt=Path(result['backup'])/'restore.json'
        original_write=repair._atomic_write
        def fail(path,data):
            if path==receipt:raise OSError('simulated receipt failure')
            return original_write(path,data)
        with patch.object(repair,'_atomic_write',side_effect=fail):
            with self.assertRaises(OSError):repair.restore(self.project)
        self.assertEqual(self.snapshot(self.project),applied)
        self.assertEqual(json.loads(receipt.read_text())['state'],'applied')

    def test_legacy_integration_outside_shop_blocks_before_any_write(self):
        p=self.project/'lib/bootstrap.dart'
        p.write_text("import 'package:nuno_original/features/shop/data/datasources/cloud_shop_gateway.dart';\n")
        before=self.snapshot(self.project)
        with self.assertRaisesRegex(repair.RepairError,'bootstrap.dart'):repair.apply(self.project,self.payload)
        self.assertEqual(self.snapshot(self.project),before)
        self.assertFalse(repair.backup_root(self.project).exists())

    def test_old_screen_account_constructor_is_detected(self):
        p=self.project/'lib/robot.dart'
        p.write_text('final screen = ShopScreen(\n onAccount: action);')
        with self.assertRaisesRegex(repair.RepairError,'robot.dart'):repair.apply(self.project,self.payload,check=True)

    def test_missing_assets_are_notes_and_constraints_preserved(self):
        result=repair.apply(self.project,self.payload,check=True)
        self.assertTrue(any('assets/shop/vimo_front.png' in note for note in result['notes']))
        self.assertTrue(any('flutter_bloc' in note and '^9.0.0' in note for note in result['notes']))

    def test_tampered_payload_extra_files_and_traversal_refused(self):
        target=self.payload/'shop/domain/entities/shop_models.dart'
        target.write_text(target.read_text()+'\n// tampered\n')
        with self.assertRaisesRegex(repair.RepairError,'checksum'):repair.apply(self.project,self.payload)
        self.assertEqual(self.snapshot(self.project),self.original)
        shutil.copyfile(repair.PACKAGE/'shop/domain/entities/shop_models.dart',target)
        (self.payload/'shop/obsolete.dart').write_text('old')
        with self.assertRaisesRegex(repair.RepairError,'unlisted'):repair.apply(self.project,self.payload)
        (self.payload/'shop/obsolete.dart').unlink()
        m=json.loads((self.payload/'shop_manifest.json').read_text())
        m['files'][0]['path']='../escaped.dart'
        (self.payload/'shop_manifest.json').write_text(json.dumps(m))
        with self.assertRaisesRegex(repair.RepairError,'Invalid manifest path'):repair.apply(self.project,self.payload)
        self.assertEqual(self.snapshot(self.project),self.original)

    def test_symlink_shop_refused_without_following_it(self):
        external=self.base/'external'
        external.mkdir()
        shutil.rmtree(self.project/'lib/features/shop')
        try:(self.project/'lib/features/shop').symlink_to(external,target_is_directory=True)
        except (OSError,NotImplementedError):self.skipTest('Symlinks unsupported')
        with self.assertRaises(repair.RepairError):repair.apply(self.project,self.payload)
        self.assertEqual(list(external.iterdir()),[])

    def test_non_project_and_foreign_restore_refused(self):
        with self.assertRaises(repair.RepairError):repair.apply(self.base,self.payload)
        repair.apply(self.project,self.payload)
        with self.assertRaises(repair.RepairError):repair.restore(self.project,self.payload)

    def test_restore_cannot_race_an_active_installer(self):
        repair.apply(self.project,self.payload)
        before=self.snapshot(self.project)
        (repair.backup_root(self.project)/'apply.lock').write_text('another run')
        with self.assertRaisesRegex(repair.RepairError,'Another shop installer'):repair.restore(self.project)
        self.assertEqual(self.snapshot(self.project),before)

    def test_locked_project_refused(self):
        backups=repair.backup_root(self.project)
        backups.mkdir()
        (backups/'apply.lock').write_text('another run')
        with self.assertRaisesRegex(repair.RepairError,'Another shop installer'):repair.apply(self.project,self.payload)
        self.assertEqual(self.snapshot(self.project),self.original)


if __name__=='__main__':unittest.main()
