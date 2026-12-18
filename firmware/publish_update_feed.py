"""Prepare a static HTTPS catalog for the VIMO Flutter app.

No private keys are read. The signed .vimo is VERIFIED using the public key
already installed on deployed robots, then copied beside latest.json.
Uploads/hosting are deliberately a separate explicit owner action.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
from cryptography.hazmat.primitives import serialization
from ota_release import version_code, verify_package, ReleaseError

ROOT = Path(__file__).resolve().parent
DEFAULT_PUB = ROOT / 'VIMO_ESP32C3' / 'ota_release_public.pem'

def prepare(package: Path, public_key: Path, out_dir: Path, notes: str) -> Path:
    if len(notes) > 400:
        raise ReleaseError('Release notes must be 400 characters or less.')
    data = package.read_bytes()
    public = serialization.load_pem_public_key(public_key.read_bytes())
    signed, _ = verify_package(data, public)
    version = signed['version']
    filename = f'VIMO-{version}-ESP32C3.vimo'
    if package.name != filename:
        raise ReleaseError(f'The signed package filename must be {filename}')
    out_dir.mkdir(parents=True, exist_ok=True)
    index_file = out_dir / 'latest.json'
    if index_file.exists():
        old = json.loads(index_file.read_text(encoding='utf-8'))
        if version_code(version) <= version_code(old['version']):
            raise ReleaseError('The new published version must be STRICTLY newer than latest.json.')
        if old.get('key_id') != signed['key_id']:
            raise ReleaseError('Publisher key changed. Do not rotate keys silently.')
    content = {
        'schema': 1,
        'product': 'VIMO',
        'board': signed['board'],
        'layout': signed['layout'],
        'version': version,
        'key_id': signed['key_id'],
        'file': filename,
        'file_size': len(data),
        'file_sha256': hashlib.sha256(data).hexdigest(),
        'notes': notes,
    }
    # Verify all bytes before changing the advertised latest.json.
    copied = out_dir / filename
    temp_image = out_dir / (filename + '.tmp')
    try:
        temp_image.write_bytes(data)
        if hashlib.sha256(temp_image.read_bytes()).hexdigest() != content['file_sha256']:
            raise ReleaseError('Copy hash mismatch.')
        temp_image.replace(copied)
        # Publishing latest.json last avoids pointing to an absent binary locally.
        temp_index = out_dir / 'latest.json.tmp'
        temp_index.write_text(json.dumps(content, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        temp_index.replace(index_file)
    finally:
        if temp_image.exists(): temp_image.unlink()
        tmp = out_dir / 'latest.json.tmp'
        if tmp.exists(): tmp.unlink()
    return index_file

def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--package', type=Path, required=True, help='Existing, signed .vimo (higher version).')
    p.add_argument('--public-key', type=Path, default=DEFAULT_PUB)
    p.add_argument('--out-dir', type=Path, default=ROOT.parent / 'update_site' / 'updates')
    p.add_argument('--notes', type=str, default='تحسينات وتحديثات فيمو.')
    args = p.parse_args()
    index = prepare(args.package, args.public_key, args.out_dir, args.notes)
    print('Verified signed release and created:', index)
    print('Host both latest.json and the .vimo beside it on HTTPS, then rebuild the app with VIMO_UPDATE_FEED_URL.')

if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, TypeError, KeyError) as exc:
        print('Publish stopped:', exc, file=sys.stderr)
        sys.exit(1)
