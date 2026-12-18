#!/usr/bin/env python3
"""Host-only parental policy/record/PBKDF2 tests; no flash, board, or network."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[2]
TESTS=Path(__file__).resolve().parent

def main():
 parser=argparse.ArgumentParser(description=__doc__)
 parser.add_argument('--output',type=Path,required=True)
 parser.add_argument('--sanitize',action='store_true',help='Compile with AddressSanitizer and UndefinedBehaviorSanitizer.')
 args=parser.parse_args();output=args.output.resolve();output.mkdir(parents=True,exist_ok=True)
 vector_path=output/'pbkdf2_synthetic_vectors.txt'
 pairs=[('123456',bytes(range(16)),n) for n in [1,2,31,32,33,64,1000,12000]]
 pairs += [('000000',bytes(16),1000),('987654',bytes([255])*16,33)]
 vector_path.write_text(''.join('%s %s %d %s\n'%(pin,salt.hex(),iterations,hashlib.pbkdf2_hmac('sha256',pin.encode(),salt,iterations,32).hex()) for pin,salt,iterations in pairs))
 results=[]
 for name in ['policy','records','security']:
  binary=output/('test_'+name)
  command=['g++','-std=c++11','-Wall','-Wextra','-pedantic','-O1','-g','-I'+str(ROOT/'VIMO_ESP32C3'),str(TESTS/('test_'+name+'.cpp')),'-o',str(binary)]
  if args.sanitize:command+=['-fsanitize=address,undefined','-fno-omit-frame-pointer']
  if name=='security':command+=['-lcrypto']
  with (output/(name+'_compile.log')).open('w') as log:compiled=subprocess.run(command,stdout=log,stderr=subprocess.STDOUT)
  status={'name':name,'compile_exit':compiled.returncode,'run_exit':None}
  if compiled.returncode==0:
   env=os.environ.copy()
   # LeakSanitizer cannot inspect processes in traced/sandboxed runners.
   # Address/undefined-behavior checks remain enabled; no leak claim is made.
   if args.sanitize:env['ASAN_OPTIONS']='detect_leaks=0:halt_on_error=1';env['UBSAN_OPTIONS']='halt_on_error=1:print_stacktrace=1'
   run=[str(binary)]+([str(vector_path)] if name=='security' else [])
   with (output/(name+'.log')).open('w') as log:executed=subprocess.run(run,stdout=log,stderr=subprocess.STDOUT,env=env)
   status['run_exit']=executed.returncode
  results.append(status)
  print(name+': '+('PASS' if status['compile_exit']==0 and status['run_exit']==0 else 'FAIL'),flush=True)
 summary={'scope':'Host-only; 4-hour policy scenario simulated in code; no physical-device/FPS/flash-endurance claim.', 'independent_vectors':'Python hashlib.pbkdf2_hmac and OpenSSL PKCS5_PBKDF2_HMAC', 'address_undefined_sanitizers':args.sanitize,'leak_sanitizer':False,'results':results}
 (output/'summary.json').write_text(json.dumps(summary,indent=2)+'\n')
 return 0 if all(r['compile_exit']==0 and r['run_exit']==0 for r in results) else 1
if __name__=='__main__':raise SystemExit(main())
