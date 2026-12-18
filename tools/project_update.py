#!/usr/bin/env python3
"""Transactional full-lib upgrade for VIMO clean architecture.

The existing project's name, version, platform bridges and signing files remain
in place. lib and this package's own test namespace are replaced with backups;
selected assets/helpers are merged. Other user tests remain in place.
"""
from __future__ import annotations
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import sys
import tempfile
import uuid

from pubspec_merge import UpdateError, REQUIRED, DEV_REQUIRED, merge_pubspec

PACKAGE = Path(__file__).resolve().parent.parent
MANAGED_TESTS = 'test/vimo_wifi_fix'


def sha(data):
    return hashlib.sha256(data).hexdigest()


def inside(path, root):
    try:
        path.relative_to(root)
        return True
    except ValueError:
        return False


def relative_path(value):
    if not isinstance(value, str) or '\\' in value or ':' in value:
        raise UpdateError('Invalid package path.')
    path = PurePosixPath(value)
    if path.is_absolute() or '..' in path.parts or not path.parts:
        raise UpdateError('Invalid package path.')
    value = path.as_posix()
    allowed = (value.startswith('lib/') and value.endswith('.dart')) or value.startswith('assets/fonts/') or value.startswith('assets/branding/') or value.startswith('assets/shop/') or (value.startswith('test/') and (value.endswith('.dart') or value.endswith('.json'))) or value == 'VERIFY_AND_BUILD.cmd' or (value.startswith('tool/') and (value.endswith('.dart') or value.endswith('.kt') or value.endswith('.kt.txt')))
    if not allowed:
        raise UpdateError('Package contains an unrelated target: ' + value)
    return value


def checked_file(root, relative):
    if root.is_symlink():
        raise UpdateError('Refusing a symlink root.')
    path = root / relative
    current = path
    while current != root:
        if current.is_symlink():
            raise UpdateError('Refusing a symlink path: ' + relative)
        current = current.parent
    if not inside(path.resolve(), root.resolve()):
        raise UpdateError('Path leaves the selected project: ' + relative)
    if path.exists() and not path.is_file():
        raise UpdateError('Expected a file: ' + relative)
    return path


def tree_hash(root):
    if root.is_symlink() or not root.is_dir():
        raise UpdateError('Expected a real lib directory, not a symlink.')
    result = {}
    for path in sorted(root.rglob('*')):
        if path.is_symlink():
            raise UpdateError('lib contains a symlink; merge manually to preserve your linked code.')
        if path.is_file():
            result[path.relative_to(root).as_posix()] = sha(path.read_bytes())
    return result


def managed_test_root(target):
    """Validate every directory component before a transactional tree swap."""
    path = target / MANAGED_TESTS
    current = path
    while current != target:
        if current.is_symlink():
            raise UpdateError('Refusing a symlink test namespace.')
        if current.exists() and not current.is_dir():
            raise UpdateError('Expected a directory for ' + MANAGED_TESTS)
        current = current.parent
    if not inside(path.resolve(), target.resolve()):
        raise UpdateError('Test namespace leaves the selected project.')
    return path


def atomic_write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix='.vimo_write_', dir=path.parent)
    try:
        with os.fdopen(fd, 'wb') as output:
            output.write(data)
        if path.exists():
            shutil.copymode(path, temporary)
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def load_payload(package):
    try:
        manifest = json.loads((package / 'project_manifest.json').read_text(encoding='utf-8'))
    except (OSError, ValueError) as error:
        raise UpdateError('The package manifest is missing or invalid.') from error
    if manifest.get('schema') != 1 or manifest.get('operation') != 'replace_lib_merge_assets':
        raise UpdateError('Unsupported project manifest.')
    payload = {}
    for entry in manifest.get('files', []):
        if not isinstance(entry, dict):
            raise UpdateError('Invalid manifest entry.')
        relative = relative_path(entry.get('path'))
        if relative in payload:
            raise UpdateError('Duplicate manifest path.')
        source = checked_file(package, relative)
        data = source.read_bytes()
        if sha(data) != entry.get('sha256'):
            raise UpdateError('Package checksum failed: ' + relative)
        payload[relative] = data
    expected = {
        'lib/main.dart', 'assets/branding/vimo_mark.png',
        'assets/fonts/NotoSansArabic-Regular.ttf',
        'assets/fonts/NotoSansArabic-Bold.ttf',
        'assets/fonts/NotoSans-Regular.ttf',
        'assets/fonts/NotoSans-Bold.ttf', 'assets/fonts/OFL.txt',
        'VERIFY_AND_BUILD.cmd',
    }
    if not expected.issubset(payload):
        raise UpdateError('This is not the complete clean architecture package.')
    if not any(path.startswith('test/') and path.endswith('.dart') for path in payload):
        raise UpdateError('The package test bundle is missing.')
    return payload


def adapt_dart(data, source_relative, package_name, package):
    text = data.decode('utf-8')
    pattern = re.compile(r"(\b(?:import|export|part)\s+)(['\"])([^'\"]+)(['\"])")
    def rewrite(match):
        uri = match.group(3)
        if uri.startswith('package:vimo/'):
            uri = 'package:' + package_name + '/' + uri[len('package:vimo/'):]
        elif not ':' in uri and source_relative.startswith('test/'):
            destination = ((package / source_relative).parent / uri).resolve()
            library = (package / 'lib').resolve()
            if inside(destination, library):
                uri = 'package:' + package_name + '/' + destination.relative_to(library).as_posix()
        return match.group(1) + match.group(2) + uri + match.group(4)
    return pattern.sub(rewrite, text).encode('utf-8')


def project_root(value):
    target = Path(value.strip().strip('"')).expanduser().resolve()
    if target == PACKAGE:
        raise UpdateError('Choose your EXISTING native project, not this source package.')
    if not (target / 'pubspec.yaml').is_file() or not (target / 'lib').is_dir():
        raise UpdateError('Select the existing Flutter root containing pubspec.yaml and lib.')
    checked_file(target, 'pubspec.yaml')
    return target


def backups_root(target):
    return target.parent / (target.name + '_VIMO_WIFI_BACKUPS')


def apply(target, package=PACKAGE):
    payload = load_payload(package)
    pubspec = checked_file(target, 'pubspec.yaml').read_bytes()
    merged, name = merge_pubspec(pubspec)
    overrides = target / 'pubspec_overrides.yaml'
    if overrides.exists():
        text = checked_file(target, 'pubspec_overrides.yaml').read_text(encoding='utf-8-sig')
        for dependency in {**REQUIRED, **DEV_REQUIRED}:
            if re.search(r'^\s*' + re.escape(dependency) + r'\s*:', text, re.MULTILINE):
                raise UpdateError(dependency + ' is overridden in pubspec_overrides.yaml; reconcile it first.')
    before_lib = tree_hash(target / 'lib')
    tests_root = managed_test_root(target)
    before_tests = tree_hash(tests_root) if tests_root.exists() else None
    library, tests, other = {}, {}, {'pubspec.yaml': merged}
    for relative, data in payload.items():
        if relative.endswith('.dart'):
            data = adapt_dart(data, relative, name, package)
        if relative.startswith('lib/'):
            library[relative[4:]] = data
        elif relative.startswith('test/'):
            tests[relative[5:]] = data
        else:
            other[relative] = data
    after_lib = {path: sha(data) for path, data in library.items()}
    after_tests = {path: sha(data) for path, data in tests.items()}
    originals, changes = {}, {}
    for relative, data in other.items():
        path = checked_file(target, relative)
        previous = path.read_bytes() if path.exists() else None
        if previous != data:
            originals[relative] = previous
            changes[relative] = data
    if before_lib == after_lib and before_tests == after_tests and not changes:
        print('This clean architecture update is already applied. Nothing changed.')
        return None
    base = backups_root(target)
    if base.is_symlink():
        raise UpdateError('Backup directory must not be a symlink.')
    stamp = datetime.now(timezone.utc).strftime('%Y%m%d_%H%M%S_%f') + '_' + uuid.uuid4().hex[:6]
    backup = base / stamp
    backup.mkdir(parents=True, exist_ok=False)
    staged = backup / 'staging_lib'
    staged.mkdir()
    for relative, data in library.items():
        path = staged / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    staged_tests = backup / 'staging_tests'
    staged_tests.mkdir()
    for relative, data in tests.items():
        path = staged_tests / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    entries = []
    for relative, data in changes.items():
        previous = originals[relative]
        if previous is not None:
            path = backup / 'files' / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(previous)
        entries.append({'path': relative, 'before': sha(previous) if previous is not None else None, 'after': sha(data)})
    journal = {'schema': 1, 'target': str(target), 'created_utc': stamp,
               'state': 'prepared', 'lib_before': before_lib, 'lib_after': after_lib,
               'test_namespace': {'path': MANAGED_TESTS, 'before': before_tests, 'after': after_tests},
               'files': entries}
    receipt = backup / 'restore.json'
    atomic_write(receipt, json.dumps(journal, ensure_ascii=False, indent=2).encode('utf-8'))
    moved_original, installed, written = False, False, []
    moved_tests, installed_tests = False, False
    try:
        (target / 'lib').rename(backup / 'original_lib')
        moved_original = True
        staged.rename(target / 'lib')
        installed = True
        if before_tests is not None:
            tests_root.rename(backup / 'original_tests')
            moved_tests = True
        tests_root.parent.mkdir(parents=True, exist_ok=True)
        staged_tests.rename(tests_root)
        installed_tests = True
        for relative, data in changes.items():
            atomic_write(checked_file(target, relative), data)
            written.append(relative)
        journal['state'] = 'applied'
        atomic_write(receipt, json.dumps(journal, ensure_ascii=False, indent=2).encode('utf-8'))
    except BaseException:
        for relative in reversed(written):
            path = checked_file(target, relative)
            if originals[relative] is None:
                path.unlink(missing_ok=True)
            else:
                atomic_write(path, originals[relative])
        if installed_tests:
            shutil.rmtree(tests_root)
        if moved_tests:
            (backup / 'original_tests').rename(tests_root)
        if installed:
            shutil.rmtree(target / 'lib')
        if moved_original:
            (backup / 'original_lib').rename(target / 'lib')
        journal['state'] = 'rolled_back'
        atomic_write(receipt, json.dumps(journal, ensure_ascii=False, indent=2).encode('utf-8'))
        raise
    print('Clean architecture installed in existing package: ' + name)
    print('Original lib, managed tests, pubspec and overwritten files backed up to: ' + str(backup))
    print('Replaced the package-owned test/vimo_wifi_fix bundle; other test folders were preserved.')
    print('Native platform folders and signing configuration were not changed.')
    print('Next: run dart tool/install_wifi_bridge.dart in your existing project, then VERIFY_AND_BUILD.cmd.')
    return backup


def _restore_relative(value):
    if value == 'pubspec.yaml':
        return value
    if isinstance(value, str) and value.startswith('test/vimo_wifi_fix/'):
        return relative_path(value)
    value = relative_path(value)
    if value.startswith('lib/') or value.startswith('test/'):
        raise UpdateError('Invalid standalone path in restore record.')
    return value


def restore(target):
    base = backups_root(target)
    if base.is_symlink():
        raise UpdateError('Backup directory must not be a symlink.')
    chosen = None
    for receipt in sorted(base.glob('*/restore.json'), reverse=True) if base.exists() else []:
        if receipt.is_symlink() or not inside(receipt.resolve(), base.resolve()):
            raise UpdateError('Invalid backup reference.')
        journal = json.loads(receipt.read_text(encoding='utf-8'))
        if not isinstance(journal, dict) or journal.get('schema') != 1:
            raise UpdateError('Unsupported restore record.')
        if journal.get('state') == 'applied' and journal.get('target') == str(target):
            chosen = receipt, journal
            break
    if chosen is None:
        raise UpdateError('No applied clean architecture backup exists for this project.')
    receipt, journal = chosen
    backup = receipt.parent
    if tree_hash(target / 'lib') != journal.get('lib_after'):
        raise UpdateError('lib changed after installation. Restore stopped to protect later edits; use the backup manually.')
    if tree_hash(backup / 'original_lib') != journal.get('lib_before'):
        raise UpdateError('Original lib backup failed verification.')
    tests_record = journal.get('test_namespace')
    tests_root = None
    saved_tests = backup / 'installed_tests_before_restore'
    if tests_record is not None:
        if not isinstance(tests_record, dict) or tests_record.get('path') != MANAGED_TESTS:
            raise UpdateError('Invalid managed test namespace in restore record.')
        tests_root = managed_test_root(target)
        if not tests_root.exists() or tree_hash(tests_root) != tests_record.get('after'):
            raise UpdateError('Managed tests changed after installation; restore stopped to protect later edits.')
        if tests_record.get('before') is not None:
            if tree_hash(backup / 'original_tests') != tests_record['before']:
                raise UpdateError('Original managed test backup failed verification.')
        if saved_tests.exists():
            raise UpdateError('An earlier test restore attempt needs manual review.')
    plan = []
    for entry in journal.get('files', []):
        relative = _restore_relative(entry.get('path'))
        path = checked_file(target, relative)
        if not path.exists() or sha(path.read_bytes()) != entry.get('after'):
            raise UpdateError(relative + ' changed after installation; restore stopped to protect later edits.')
        previous = None
        if entry.get('before') is not None:
            source = checked_file(backup / 'files', relative)
            previous = source.read_bytes()
            if sha(previous) != entry['before']:
                raise UpdateError('Backup checksum failed: ' + relative)
        plan.append((relative, previous, path.read_bytes()))
    saved_current = backup / 'installed_lib_before_restore'
    if saved_current.exists():
        raise UpdateError('An earlier restore attempt needs manual review.')
    moved_current, restored_lib, restored_files = False, False, []
    moved_current_tests, restored_tests = False, False
    try:
        (target / 'lib').rename(saved_current)
        moved_current = True
        (backup / 'original_lib').rename(target / 'lib')
        restored_lib = True
        if tests_root is not None:
            tests_root.rename(saved_tests)
            moved_current_tests = True
            if tests_record['before'] is not None:
                (backup / 'original_tests').rename(tests_root)
                restored_tests = True
        for relative, previous, current in plan:
            path = checked_file(target, relative)
            if previous is None:
                path.unlink()
            else:
                atomic_write(path, previous)
            restored_files.append((relative, current))
        journal['state'] = 'restored'
        atomic_write(receipt, json.dumps(journal, ensure_ascii=False, indent=2).encode('utf-8'))
    except BaseException:
        for relative, current in reversed(restored_files):
            atomic_write(checked_file(target, relative), current)
        if restored_tests:
            tests_root.rename(backup / 'original_tests')
        if moved_current_tests:
            saved_tests.rename(tests_root)
        if restored_lib:
            (target / 'lib').rename(backup / 'original_lib')
        if moved_current:
            saved_current.rename(target / 'lib')
        raise
    # Preserve the installed revision in the backup as a recovery record.
    print('Restored the previous lib, managed tests and pubspec. Backup: ' + str(backup))
    print('Run flutter pub get to refresh dependency resolution.')
    return backup


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=('apply', 'restore'))
    parser.add_argument('project', help='Existing Flutter project root')
    arguments = parser.parse_args()
    try:
        target = project_root(arguments.project)
        if arguments.action == 'apply':
            apply(target)
        else:
            restore(target)
        return 0
    except (UpdateError, OSError, ValueError) as error:
        print('VIMO update stopped: ' + str(error), file=sys.stderr)
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
