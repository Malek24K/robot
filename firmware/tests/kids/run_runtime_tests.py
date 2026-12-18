#!/usr/bin/env python3
"""Compile the real KidsRuntime with controlled adapters; no device/network use."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

ROOT=Path(__file__).resolve().parents[2]
TESTS=Path(__file__).resolve().parent

def function(source,signature):
    start=source.index(signature)
    brace=source.index('{',start)
    depth=1;pos=brace+1;quote=None;escape=False
    while depth and pos<len(source):
        char=source[pos]
        if quote:
            if escape:escape=False
            elif char=='\\':escape=True
            elif char==quote:quote=None
        elif char in ('"',"'"):quote=char
        elif char=='{':depth+=1
        elif char=='}':depth-=1
        pos+=1
    if depth:raise ValueError('Unbalanced source for '+signature)
    return source[start:pos]

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--arduino-json',type=Path,required=True,help='Directory containing the real ArduinoJson.h')
    p.add_argument('--output',type=Path,required=True)
    p.add_argument('--sanitize',action='store_true')
    a=p.parse_args();out=a.output.resolve();out.mkdir(parents=True,exist_ok=True)
    stubs=out/'stubs';(stubs/'mbedtls').mkdir(parents=True,exist_ok=True)
    for name in ['mbedtls/md.h','Adafruit_GFX.h','nvs.h']:
        (stubs/name).write_text('#pragma once\n// API types are supplied by tests/kids/runtime_host.h.\n')
    ino=ROOT/'VIMO_ESP32C3/VIMO_ESP32C3.ino'
    connected=ROOT/'VIMO_ESP32C3/Connected.h'
    runtime=ROOT/'VIMO_ESP32C3/kids/KidsRuntime.h'
    extracted='// Extracted from current production files, not hand-maintained mirrors.\n'
    extracted+=function(ino.read_text(),'bool allowWrite()')+'\n'
    extracted+=function(connected.read_text(),'bool authorizeDevice()')+'\n'
    extracted+=function(connected.read_text(),'bool appAuthorize()')+'\n'
    (out/'runtime_shared.inc').write_text(extracted)
    binary=out/'runtime_host'
    command=['g++','-std=c++11','-Wall','-Wextra','-Wno-misleading-indentation','-Wno-deprecated-declarations','-O1','-g',
             '-I'+str(stubs),'-I'+str(out),'-I'+str(a.arduino_json.resolve()),str(TESTS/'runtime_host.cpp'),'-lcrypto','-o',str(binary)]
    if a.sanitize:command+=['-fsanitize=address,undefined','-fno-omit-frame-pointer']
    with (out/'compile.log').open('w') as log:
        compiled=subprocess.run(command,stdout=log,stderr=subprocess.STDOUT)
    sources=[runtime,ino,connected]+[ROOT/'VIMO_ESP32C3/kids'/name for name in ['KidsPolicy.h','KidsRecords.h','KidsSecurity.h','KidsGames.h']]
    summary={'scope':'Actual KidsRuntime.h and production allowWrite/authorizeDevice; fake HTTP transport/NVS/clock/display; real ArduinoJson/OpenSSL HMAC. Power-cut simulation interrupts after an atomic NVS write; it does not reproduce ESP flash internals.',
             'compile_exit':compiled.returncode,'sanitizers':a.sanitize,'sources':{str(x.relative_to(ROOT)):hashlib.sha256(x.read_bytes()).hexdigest() for x in sources},'results':[]}
    if not compiled.returncode:
        env=os.environ.copy()
        if a.sanitize:env['ASAN_OPTIONS']='detect_leaks=0:halt_on_error=1';env['UBSAN_OPTIONS']='halt_on_error=1:print_stacktrace=1'
        for scenario in ['startup','enroll','throttle','clock','quota','storage','pin_change','logout_pending','physical','power_loss','session']:
            run=subprocess.run([str(binary),scenario],capture_output=True,text=True,env=env)
            (out/(scenario+'.log')).write_text(run.stdout+run.stderr)
            summary['results'].append({'scenario':scenario,'exit_code':run.returncode})
            print((run.stdout+run.stderr).strip(),flush=True)
    else:print((out/'compile.log').read_text(),flush=True)
    (out/'summary.json').write_text(json.dumps(summary,indent=2)+'\n')
    return 1 if compiled.returncode or any(r['exit_code'] for r in summary['results']) else 0

if __name__=='__main__':raise SystemExit(main())
