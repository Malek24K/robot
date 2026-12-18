"""Reproduce host-only checks. Requires Python3, g++ and Node.js on PATH.
Does not compile the ESP SDK, exercise radios, or run real OLED-driver/Flutter tests.
"""
from pathlib import Path
import subprocess, sys, tempfile, json
root=Path(__file__).resolve().parents[1]
logs=root/'validation';logs.mkdir(exist_ok=True)
results=[]
def run(name,args):
    try:
        p=subprocess.run(args,capture_output=True,text=True,timeout=45,cwd=root)
        text=p.stdout+p.stderr;status='PASS' if p.returncode==0 else 'FAIL'
    except (OSError,subprocess.TimeoutExpired) as e:
        text=str(e);status='FAIL'
    (logs/(name+'.txt')).write_text(text,encoding='utf-8')
    results.append({'name':name,'status':status});print(status,name,flush=True)
    return status=='PASS'
for name in ['test_wifi_timing','test_startup','test_pairing_gesture','test_setup_teardown',
             'test_personality_storage','test_digital_touch','test_sleep_flow','test_interaction_flow']:
    run(name,[sys.executable,str(root/'tests'/f'{name}.py')])
with tempfile.TemporaryDirectory() as folder:
    for name in ['button','buzzer','logic','companion','inbox','faces']:
        exe=str(Path(folder)/(name+('.exe' if sys.platform=='win32' else '')))
        if run(name+'_compile',['g++','-std=c++11','-Wall','-Wextra',str(root/'tests'/f'test_{name}.cpp'),'-o',exe]):
            run(name,[exe])
run('web_ui',['node',str(root/'tests/test_web_ui.js')])
(logs/'host_results.json').write_text(json.dumps({'scope':'Host-only; NOT an ESP32 build or radio test','results':results},indent=2)+'\n')
sys.exit(0 if all(x['status']=='PASS' for x in results) else 1)
