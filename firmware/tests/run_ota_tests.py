"""Host-only OTA checks. Python cryptography + g++ + OpenSSL development headers.
This is NOT an ESP32, Android or Flutter build. Fixtures are not flashable.
"""
from pathlib import Path
import subprocess,sys,tempfile,json
root=Path(__file__).resolve().parents[1]
logs=root/'validation_ota';logs.mkdir(exist_ok=True)
results=[]
def run(name,args):
 p=subprocess.run(args,cwd=root,capture_output=True,text=True,timeout=90)
 (logs/(name+'.txt')).write_text(p.stdout+p.stderr)
 results.append({'name':name,'passed':p.returncode==0});print(('PASS 'if p.returncode==0 else 'FAIL ')+name)
 return p.returncode==0
run('publisher',[sys.executable,str(root/'tests/test_ota_release.py')])
run('update_feed_publisher',[sys.executable,str(root/'tests/test_update_feed.py')])
with tempfile.TemporaryDirectory()as td:
 exe=str(Path(td)/'format')
 if run('format_compile',['g++','-std=c++11','-Wall','-Wextra',str(root/'tests/test_ota_format.cpp'),'-o',exe]):run('format', [exe])
run('handlers',[sys.executable,str(root/'tests/run_ota_host.py')])
(logs/'summary.json').write_text(json.dumps({'scope':'Host only; simulated platform, real OpenSSL crypto adapter; no ESP/Flutter build','results':results},indent=2)+'\n')
sys.exit(0 if all(v['passed']for v in results)else 1)
