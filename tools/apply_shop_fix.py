#!/usr/bin/env python3
"""Narrow, reversible replacement of lib/features/shop and missing dependencies.

Python 3.9+, standard library only. Does not alter bootstrap, other features,
assets, Android/iOS, app identity, signing, or existing dependency constraints.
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

PACKAGE = Path(__file__).resolve().parent.parent
SHOP_RELATIVE = 'lib/features/shop'
DEPENDENCIES = {
    'flutter_bloc': '^9.1.1',
    'equatable': '^2.0.7',
    'file_picker': '^10.3.10',
    'url_launcher': '6.3.2',
    'share_plus': '10.1.4',
}
REQUIRED_FILES = {
    'domain/entities/shop_models.dart',
    'domain/repositories/shop_repository.dart',
    'domain/usecases/shop_usecases.dart',
    'data/datasources/platform_shop_gateway.dart',
    'data/repositories/shop_repository_impl.dart',
    'presentation/manager/shop_cubit.dart',
    'presentation/screens/shop_screen.dart',
    'presentation/shop_route.dart',
}


class RepairError(Exception):
    pass


def digest(data):
    return hashlib.sha256(data).hexdigest()


def _plain_path(path):
    """Check the entered path before resolve(), which would erase symlinks."""
    path = Path(os.path.abspath(path))
    for part in (path, *path.parents):
        if part.is_symlink():
            raise RepairError('Refusing a linked path: ' + str(part))
    return path


def checked(root, relative, kind=None):
    root = _plain_path(root)
    path = _plain_path(root / relative)
    try:
        path.relative_to(root)
    except ValueError as error:
        raise RepairError('Path leaves the project.') from error
    if path.exists() and kind == 'file' and not path.is_file():
        raise RepairError('Expected a regular file: ' + str(path))
    if path.exists() and kind == 'directory' and not path.is_dir():
        raise RepairError('Expected a directory: ' + str(path))
    return path


def relative_payload(value):
    if not isinstance(value, str) or '\\' in value or ':' in value:
        raise RepairError('Invalid manifest path.')
    p = PurePosixPath(value)
    if p.is_absolute() or '..' in p.parts or not p.parts or p.as_posix() != value:
        raise RepairError('Invalid manifest path.')
    if not value.endswith('.dart'):
        raise RepairError('Only shop Dart source files are allowed.')
    return value


def tree_hash(root):
    root = _plain_path(root)
    if not root.exists():
        return None
    if not root.is_dir():
        raise RepairError('Expected a shop directory.')
    result = {}
    for p in sorted(root.rglob('*')):
        if p.is_symlink():
            raise RepairError('The shop folder contains a linked path; no files changed.')
        if p.is_file():
            result[p.relative_to(root).as_posix()] = digest(p.read_bytes())
    return result


def load_payload(package=PACKAGE):
    manifest_path = checked(package, 'shop_manifest.json', 'file')
    try:
        manifest = json.loads(manifest_path.read_text(encoding='utf-8'))
    except (OSError, ValueError) as error:
        raise RepairError('shop_manifest.json is missing or invalid.') from error
    if not isinstance(manifest, dict) or manifest.get('schema') != 1 or manifest.get('operation') != 'replace_shop_only':
        raise RepairError('This is not a supported shop repair package.')
    source_package = manifest.get('source_package')
    if not isinstance(source_package, str) or not re.fullmatch(r'[a-z][a-z0-9_]*', source_package):
        raise RepairError('Invalid source package name in manifest.')
    entries = manifest.get('files')
    if not isinstance(entries, list):
        raise RepairError('Manifest files must be a list.')
    payload = {}
    for entry in entries:
        if not isinstance(entry, dict):
            raise RepairError('Invalid manifest entry.')
        rel = relative_payload(entry.get('path'))
        if rel in payload:
            raise RepairError('Duplicate manifest path: ' + rel)
        p = checked(package, 'shop/' + rel, 'file')
        try:
            data = p.read_bytes()
            data.decode('utf-8')
        except (OSError, UnicodeDecodeError) as error:
            raise RepairError('Missing or invalid UTF-8 source: ' + rel) from error
        if digest(data) != entry.get('sha256'):
            raise RepairError('Package checksum failed: ' + rel)
        payload[rel] = data
    if not REQUIRED_FILES.issubset(payload):
        raise RepairError('The shop source is incomplete.')
    actual = tree_hash(checked(package, 'shop', 'directory'))
    if actual is None or set(actual) != set(payload):
        raise RepairError('The package shop folder contains unlisted or missing files. Extract a fresh copy.')
    return payload, source_package


def _section(lines, key):
    # Refuse alternate spellings instead of introducing a second YAML key.
    if any(re.match(r'^[\'\"]' + re.escape(key) + r'[\'\"]\s*:', line) for line in lines):
        raise RepairError('Quoted YAML keys require a manual dependency merge.')
    matches = [i for i, line in enumerate(lines) if re.match(r'^' + re.escape(key) + r'\s*:', line)]
    if len(matches) > 1:
        raise RepairError('Duplicate YAML section: ' + key)
    if not matches:
        return None
    start = matches[0]
    rest = lines[start].split(':', 1)[1].split('#', 1)[0].strip()
    if rest not in ('', '{}'):
        raise RepairError('Inline or aliased YAML for ' + key + ' requires a manual merge.')
    end = start + 1
    while end < len(lines):
        line = lines[end]
        if line.strip() and not line.lstrip().startswith('#') and not line.startswith((' ', '\t')):
            break
        end += 1
    return start, end


def _direct_names(body):
    found = []
    for i, line in enumerate(body):
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        match = re.match(r'^( +)([A-Za-z_][\w-]*)\s*:', line)
        if match:
            found.append((i, len(match.group(1)), match.group(2)))
        elif re.match(r'^ +(?:[\'\"]|<<\s*:)', line):
            raise RepairError('Quoted or merged YAML dependency mappings need a manual merge.')
    if not found:
        return set(), 2
    indent = min(item[1] for item in found)
    names = [name for _, spaces, name in found if spaces == indent]
    if len(names) != len(set(names)):
        raise RepairError('Duplicate dependency in pubspec.yaml.')
    return set(names), indent


def merge_pubspec(raw, overrides=None):
    try:
        text = raw.decode('utf-8-sig')
    except UnicodeDecodeError as error:
        raise RepairError('pubspec.yaml must be UTF-8.') from error
    lines = text.splitlines(keepends=True)
    if any('\t' in line[:len(line) - len(line.lstrip())] for line in lines):
        raise RepairError('YAML indentation contains tabs.')
    names = re.findall(r'^name:\s*[\'\"]?([a-z][a-z0-9_]*)[\'\"]?\s*(?:#.*)?$', text, re.MULTILINE)
    if len(names) != 1:
        raise RepairError('A single valid package name is required.')
    section = _section(lines, 'dependencies')
    if section is None:
        raise RepairError('Select the existing Flutter project containing its dependencies section.')
    start, end = section
    body = lines[start + 1:end]
    declared, indent = _direct_names(body)
    if 'flutter' not in declared or not re.search(r'^\s+sdk:\s*flutter\s*(?:#.*)?$', ''.join(body), re.MULTILINE):
        raise RepairError('Select a Flutter project with flutter: sdk: flutter in dependencies.')
    additions = [name for name in DEPENDENCIES if name not in declared]
    for key in ['dev_dependencies', 'dependency_overrides']:
        other = _section(lines, key)
        if other:
            other_names, _ = _direct_names(lines[other[0]+1:other[1]])
            conflicts = set(additions).intersection(other_names)
            if conflicts:
                raise RepairError('Required dependency already in ' + key + ': ' + ', '.join(sorted(conflicts)) + '. Move/merge it manually first.')
    if overrides:
        try:
            extra = overrides.decode('utf-8-sig')
        except UnicodeDecodeError as error:
            raise RepairError('pubspec_overrides.yaml must be UTF-8.') from error
        if any(re.search(r'^\s*' + re.escape(name) + r'\s*:', extra, re.MULTILINE) for name in additions):
            raise RepairError('A missing required dependency is overridden in pubspec_overrides.yaml; reconcile it first.')
    if not additions:
        return raw, names[0], []
    newline = '\r\n' if '\r\n' in text else '\n'
    if body and not body[-1].endswith(('\r', '\n')):
        body[-1] += newline
    body += [(' ' * indent) + name + ': ' + DEPENDENCIES[name] + newline for name in additions]
    if not lines[start].endswith(('\r', '\n')):
        lines[start] += newline
    lines[start + 1:end] = body
    prefix = b'\xef\xbb\xbf' if raw.startswith(b'\xef\xbb\xbf') else b''
    return prefix + ''.join(lines).encode('utf-8'), names[0], additions


def adapt_dart(data, source_package, target_package):
    text = data.decode('utf-8')
    pattern = re.compile(r"(^[ \t]*(?:import|export|part)\s+)(['\"])([^'\"]+)(\2)", re.MULTILINE)
    prefix = 'package:' + source_package + '/'
    def replace(match):
        uri = match.group(3)
        if uri.startswith(prefix):
            uri = 'package:' + target_package + '/' + uri[len(prefix):]
        return match.group(1) + match.group(2) + uri + match.group(4)
    return pattern.sub(replace, text).encode('utf-8')


def project_root(value):
    root = _plain_path(Path(value).expanduser())
    if root == PACKAGE or root == PACKAGE.parent:
        raise RepairError('Choose the existing Flutter project, not the repair package.')
    if not checked(root, 'pubspec.yaml', 'file').is_file() or not checked(root, 'lib', 'directory').is_dir():
        raise RepairError('Project must contain pubspec.yaml and lib/.')
    checked(root, 'lib/features', 'directory')
    checked(root, SHOP_RELATIVE, 'directory')
    return root


def integration_notes(root):
    notes = []
    blocking = []
    old = re.compile(r'cloud_shop_gateway\.dart|shop_request_identity_store\.dart|\bCloudShopGateway\b|\bStoredShopRequestIdentityStore\b|\bShopScreen\s*\(\s*onAccount\s*:')
    for p in sorted((root / 'lib').rglob('*.dart')):
        if p.is_symlink() or p.relative_to(root).as_posix().startswith(SHOP_RELATIVE + '/'):
            continue
        try:
            if old.search(p.read_text(encoding='utf-8')):
                blocking.append(p.relative_to(root).as_posix())
        except (UnicodeDecodeError, OSError):
            pass
    for rel in ['assets/shop/vimo_front.png', 'assets/shop/vimo_back.png']:
        if not (root / rel).is_file():
            notes.append('Missing existing image ' + rel + '. Keep the assets from the complete shop update.')
    if blocking:
        raise RepairError('Old shop integration outside the shop folder must be updated first: ' + ', '.join(blocking) + '. No files changed. Provide these files with the error log; this repair does not replace other features.')
    pubspec_text = (root/'pubspec.yaml').read_text(encoding='utf-8-sig')
    for name, version in DEPENDENCIES.items():
        existing = re.search(r'^ +'+re.escape(name)+r'\s*:(.*)$',pubspec_text,re.MULTILINE)
        if existing:
            declared = existing.group(1).split('#',1)[0].strip().strip("\"'")
            if declared not in (version, '^'+version.lstrip('^'), version.lstrip('^')):
                notes.append('Existing '+name+' constraint is preserved: '+(declared or '(nested/custom source)')+'. Verified repair baseline: '+version+'. Run flutter pub get and analyze to confirm your resolved version.')
    return notes


def _atomic_write(path, data):
    fd, temporary = tempfile.mkstemp(prefix='.shop_write_', dir=path.parent)
    try:
        with os.fdopen(fd, 'wb') as output:
            output.write(data)
        if path.exists():
            shutil.copymode(path, temporary)
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def backup_root(project):
    return checked(project.parent, project.name + '_VIMO_SHOP_BACKUPS', 'directory')


def _plan(project, package):
    source, source_package = load_payload(package)
    before_pubspec = checked(project, 'pubspec.yaml', 'file').read_bytes()
    override_path = checked(project, 'pubspec_overrides.yaml', 'file')
    overrides = override_path.read_bytes() if override_path.exists() else None
    after_pubspec, name, added = merge_pubspec(before_pubspec, overrides)
    payload = {path: adapt_dart(data, source_package, name) for path, data in source.items()}
    before_shop = tree_hash(checked(project, SHOP_RELATIVE, 'directory'))
    after_shop = {path: digest(data) for path, data in payload.items()}
    return payload, before_shop, after_shop, before_pubspec, after_pubspec, added


def apply(project, package=PACKAGE, check=False):
    project = project_root(str(project))
    payload, before_shop, after_shop, before_pubspec, after_pubspec, added = _plan(project, package)
    notes = integration_notes(project)
    changed = before_shop != after_shop or before_pubspec != after_pubspec
    result = {'status': 'check' if check else 'unchanged', 'project': str(project), 'changed': changed,
              'shop_files': len(payload), 'removed_shop_files': sorted(set(before_shop or {}) - set(after_shop)),
              'dependencies_added': added, 'notes': notes}
    if check or not changed:
        return result
    base = backup_root(project)
    base.mkdir(parents=True, exist_ok=True)
    lock = base / 'apply.lock'
    try:
        lock_fd = os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
    except FileExistsError as error:
        raise RepairError('Another shop installer is active, or a previous run left apply.lock. Do not run two copies together.') from error
    os.close(lock_fd)
    stamp = datetime.now(timezone.utc).strftime('%Y%m%d_%H%M%S_%f') + '_' + uuid.uuid4().hex[:8]
    backup = base / stamp
    shop = project / SHOP_RELATIVE
    moved = installed = pubspec_written = False
    try:
        # Re-check while holding the lock; refuse concurrent source changes.
        if tree_hash(shop) != before_shop or (project/'pubspec.yaml').read_bytes() != before_pubspec:
            raise RepairError('The project changed during preparation. Run the check again.')
        backup.mkdir()
        (backup / 'pubspec.before').write_bytes(before_pubspec)
        staged = backup / 'staged_shop'
        staged.mkdir()
        for rel, data in payload.items():
            target = staged / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
        journal = {'schema': 1, 'project': str(project), 'state': 'prepared',
                   'shop_before': before_shop, 'shop_after': after_shop,
                   'pubspec_before': digest(before_pubspec), 'pubspec_after': digest(after_pubspec)}
        _atomic_write(backup/'restore.json', json.dumps(journal, indent=2).encode('utf-8'))
        if shop.exists():
            shop.rename(backup / 'original_shop')
            moved = True
        shop.parent.mkdir(parents=True, exist_ok=True)
        staged.rename(shop)
        installed = True
        if after_pubspec != before_pubspec:
            _atomic_write(project / 'pubspec.yaml', after_pubspec)
            pubspec_written = True
        journal['state'] = 'applied'
        _atomic_write(backup/'restore.json', json.dumps(journal, indent=2).encode('utf-8'))
        result.update(status='applied', backup=str(backup))
        return result
    except BaseException:
        if pubspec_written:
            _atomic_write(project/'pubspec.yaml', before_pubspec)
        if installed and shop.exists():
            shutil.rmtree(shop)
        if moved:
            (backup/'original_shop').rename(shop)
        if backup.exists():
            (backup/'failed.txt').write_text('Application failed; original shop/pubspec restored.\n',encoding='utf-8')
        raise
    finally:
        lock.unlink(missing_ok=True)


def restore(project, backup=None):
    project = project_root(str(project))
    base = backup_root(project)
    if not base.is_dir():
        raise RepairError('No shop repair backup exists for this project.')
    lock = base / 'apply.lock'
    try:
        lock_fd = os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
    except FileExistsError as error:
        raise RepairError('Another shop installer is active, or a previous run left apply.lock. No restore started.') from error
    os.close(lock_fd)
    try:
        return _restore_unlocked(project, backup)
    finally:
        lock.unlink(missing_ok=True)


def _restore_unlocked(project, backup=None):
    project = project_root(str(project))
    base = backup_root(project)
    if not base.is_dir():
        raise RepairError('No shop repair backup exists for this project.')
    candidates = sorted(base.iterdir(), reverse=True) if backup is None else [Path(backup)]
    chosen = journal = None
    for candidate in candidates:
        candidate = _plain_path(candidate)
        if candidate.parent != base or not candidate.is_dir():
            if backup is not None:
                raise RepairError('Select a backup directly inside ' + str(base))
            continue
        receipt = checked(candidate, 'restore.json', 'file')
        if not receipt.is_file():
            continue
        try:
            record = json.loads(receipt.read_text(encoding='utf-8'))
        except (ValueError, OSError) as error:
            if backup is not None:
                raise RepairError('Invalid restore receipt.') from error
            continue
        if isinstance(record, dict) and record.get('schema') == 1 and record.get('project') == str(project) and record.get('state') == 'applied':
            chosen, journal = candidate, record
            break
    if chosen is None:
        raise RepairError('No applied backup matches this project.')
    shop = checked(project, SHOP_RELATIVE, 'directory')
    if tree_hash(shop) != journal.get('shop_after') or digest((project/'pubspec.yaml').read_bytes()) != journal.get('pubspec_after'):
        raise RepairError('Shop or pubspec changed after installation. No files restored; review the backup manually.')
    current_pubspec = (project/'pubspec.yaml').read_bytes()
    old_pubspec = checked(chosen, 'pubspec.before', 'file').read_bytes()
    if digest(old_pubspec) != journal.get('pubspec_before'):
        raise RepairError('Backup pubspec checksum failed.')
    old_shop = checked(chosen, 'original_shop', 'directory')
    if tree_hash(old_shop) != journal.get('shop_before'):
        raise RepairError('Backup shop checksum failed.')
    displaced = chosen / ('replaced_shop_' + uuid.uuid4().hex[:8])
    shop.rename(displaced)
    moved_old = False
    try:
        if old_shop.exists():
            old_shop.rename(shop)
            moved_old = True
        _atomic_write(project/'pubspec.yaml', old_pubspec)
        journal['state'] = 'restored'
        _atomic_write(chosen/'restore.json',json.dumps(journal,indent=2).encode('utf-8'))
    except BaseException:
        _atomic_write(project/'pubspec.yaml', current_pubspec)
        if moved_old:
            shop.rename(old_shop)
        displaced.rename(shop)
        raise
    return {'status':'restored','project':str(project),'backup':str(chosen)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project',required=True,help='Existing Flutter project root')
    parser.add_argument('--check',action='store_true',help='Read-only plan; no project files are changed')
    parser.add_argument('--restore',action='store_true',help='Restore the latest matching backup')
    parser.add_argument('--backup',help='Explicit backup directory for --restore')
    args = parser.parse_args()
    if args.check and args.restore or args.backup and not args.restore:
        parser.error('--check cannot be used with --restore; --backup requires --restore')
    try:
        result = restore(args.project,args.backup) if args.restore else apply(args.project,check=args.check)
        print(json.dumps(result,ensure_ascii=False,indent=2))
        if not args.restore:
            print('Next: flutter pub get, then flutter analyze --no-fatal-infos lib/features/shop. Stop the old app and rebuild it completely.')
        return 0
    except (RepairError, OSError, ValueError) as error:
        print('Shop repair stopped: ' + str(error), file=sys.stderr)
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
