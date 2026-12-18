#!/usr/bin/env python3
"""Regenerate only after the corrected shop payload is final."""
from pathlib import Path
import hashlib
import json
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from apply_shop_fix import load_payload
root=Path(__file__).resolve().parent.parent
files=[{'path':p.relative_to(root/'shop').as_posix(),'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in sorted((root/'shop').rglob('*.dart'))]
(root/'shop_manifest.json').write_text(json.dumps({'schema':1,'operation':'replace_shop_only','source_package':'vimo','files':files},indent=2)+'\n',encoding='utf-8')
load_payload(root)
print('Verified shop manifest:',len(files),'files')
