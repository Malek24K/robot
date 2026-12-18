#!/usr/bin/env python3
"""Export real KidsRuntime response JSON for Flutter contract regression tests."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
from run_runtime_tests import function

TESTS = Path(__file__).resolve().parent
ROOT = TESTS.parents[1]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--arduino-json', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--fixture', type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    stubs = output / 'stubs'
    (stubs / 'mbedtls').mkdir(parents=True, exist_ok=True)
    for name in ['mbedtls/md.h', 'Adafruit_GFX.h', 'nvs.h']:
        (stubs / name).write_text('#pragma once\n// API adapters are in runtime_host.h.\n')
    ino = ROOT / 'VIMO_ESP32C3/VIMO_ESP32C3.ino'
    connected = ROOT / 'VIMO_ESP32C3/Connected.h'
    extracted = function(ino.read_text(), 'bool allowWrite()') + '\n'
    for signature in ['bool authorizeDevice()', 'bool appAuthorize()']:
        extracted += function(connected.read_text(), signature) + '\n'
    (output / 'runtime_shared.inc').write_text(extracted)
    executable = output / 'export_protocol_fixture'
    command = ['g++', '-std=c++11', '-Wall', '-Wextra', '-Wno-misleading-indentation',
               '-Wno-deprecated-declarations', '-O1', '-I' + str(stubs),
               '-I' + str(output), '-I' + str(args.arduino_json.resolve()),
               str(TESTS / 'export_protocol_fixture.cpp'), '-lcrypto', '-o', str(executable)]
    with (output / 'compile.log').open('w') as log:
        compiled = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT)
    if compiled.returncode:
        print((output / 'compile.log').read_text())
        return compiled.returncode
    run = subprocess.run([str(executable)], capture_output=True, text=True)
    (output / 'runtime.log').write_text(run.stdout + run.stderr)
    if run.returncode:
        print(run.stderr)
        return run.returncode
    payload = json.loads(run.stdout)
    files = [ino, connected, ROOT / 'VIMO_ESP32C3/Config.h',
             ROOT / 'VIMO_ESP32C3/kids/KidsRuntime.h',
             TESTS / 'runtime_host.cpp', TESTS / 'runtime_host.h',
             TESTS / 'export_protocol_fixture.cpp']
    payload['_meta'] = {
        'scope': 'Actual firmware routes; simulated HTTP/NVS/clock/display, real ArduinoJson/OpenSSL. Synthetic test credentials only; no physical radio.',
        'producer': 'tests/kids/export_protocol_fixture.py',
        'source_sha256': {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest() for path in files},
    }
    args.fixture.parent.mkdir(parents=True, exist_ok=True)
    args.fixture.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + '\n')
    (output / 'summary.json').write_text(json.dumps({
        'compile_exit': compiled.returncode, 'run_exit': run.returncode,
        'cases': len(payload['cases']), 'fixture_sha256': hashlib.sha256(args.fixture.read_bytes()).hexdigest(),
        'scope': payload['_meta']['scope'],
    }, indent=2) + '\n')
    print('PASS: exported', len(payload['cases']), 'actual KidsRuntime response cases')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
