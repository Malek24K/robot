#!/usr/bin/env python3
"""Run after the final source/asset changes and before creating the ZIP."""
import hashlib
import json
from pathlib import Path
from project_update import relative_path, load_payload

root = Path(__file__).resolve().parent.parent
paths = list((root/'lib').rglob('*.dart')) + [p for p in (root/'test').rglob('*') if p.is_file() and p.suffix in {'.dart', '.json'}]
paths += [p for folder in ['fonts', 'branding', 'shop'] for p in (root/'assets'/folder).rglob('*') if p.is_file()]
paths += [root/'VERIFY_AND_BUILD.cmd']
paths += [p for p in (root/'tool').rglob('*')
          if p.is_file() and (p.name.endswith('.dart') or p.name.endswith('.kt') or p.name.endswith('.kt.txt'))]
files = []
for path in sorted(paths):
    relative = relative_path(path.relative_to(root).as_posix())
    files.append({'path': relative, 'sha256': hashlib.sha256(path.read_bytes()).hexdigest()})
(root/'project_manifest.json').write_text(json.dumps({'schema':1,'operation':'replace_lib_merge_assets','files':files},ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
load_payload(root)
print('Verified manifest entries:', len(files))
