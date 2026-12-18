"""Compile actual OtaUpdate.h with a simulated ESP driver/JSON adapter.
Real cryptographic checks run through an OpenSSL host adapter, NOT mbedTLS on C3.
Requires g++, OpenSSL dev headers, Python cryptography. Never produces firmware.
"""
from pathlib import Path
import json,shutil,subprocess,sys,tempfile
sys.path.insert(0,str(Path(__file__).resolve().parent))
from test_ota_release import fixture
import ota_release as o
from cryptography.hazmat.primitives.asymmetric import rsa
root=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    d=Path(tmp);key=o.prepare_key(d/'.private/test.pem',d/'OtaSigningKey.h',initialize=True)
    image=fixture(key);package=o.pack_image(image,'1.6.1',key);m,_=o.verify_package(package,key.public_key())
    for name in ['OtaUpdate.h','OtaFormat.h']:shutil.copy(root/'VIMO_ESP32C3'/name,d/name)
    for name in ['runtime.h','routes.cpp']:shutil.copy(root/'tests/ota_host'/name,d/name)
    for name in ['esp_ota_ops.h','esp_partition.h','esp_app_format.h','mbedtls/md.h','mbedtls/pk.h']:
        p=d/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text('#pragma once\n#include "runtime.h"\n')
    def cpp(v):return json.dumps(v) if isinstance(v,str) else str(v)
    fields=''.join(f'j[{json.dumps(k)}]={cpp(v)};\n' for k,v in m.items())
    (d/'fixture.h').write_text('static const uint8_t fixtureImage[]={'+','.join(map(str,image))+'};\nJsonDocument manifest(){JsonDocument j;\n'+fields+'return j;}\n')
    exe=d/'ota_test'
    subprocess.run(['g++','-std=c++17','-Wall','-Wextra','-Wno-misleading-indentation','-I'+str(d),str(d/'routes.cpp'),'-lcrypto','-o',str(exe)],check=True)
    subprocess.run([str(exe)],check=True)
