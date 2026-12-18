"""Independent Python check of the existing Security1 known-answer fixture.
Checks cryptographic test data; this does NOT execute or compile Dart/ESP code.
"""
from pathlib import Path
import json,hashlib
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey,X25519PublicKey
from cryptography.hazmat.primitives.serialization import Encoding,PublicFormat
from cryptography.hazmat.primitives.ciphers import Cipher,algorithms,modes
root=Path(__file__).resolve().parents[1]
f=json.loads((root/'test/fixtures/security1.json').read_text())
def varint(data,index):
    value=0
    for shift in range(0,70,7):
        b=data[index];index+=1;value|=(b&127)<<shift
        if not b&128:return value,index
    raise ValueError('Oversized varint')
def fields(data):
    result={};i=0
    while i<len(data):
        tag,i=varint(data,i);kind=tag&7
        if kind==0:value,i=varint(data,i)
        elif kind==2:
            size,i=varint(data,i);value=data[i:i+size];i+=size
            assert len(value)==size
        else:raise ValueError('Unsupported fixture field')
        result[tag>>3]=value
    return result
def packet(name,kind,field):
    msg=fields(bytes.fromhex(f[name]));assert msg[2]==1
    inner=fields(msg[11]);assert inner[1]==kind
    return fields(inner[field])
priv=X25519PrivateKey.from_private_bytes(bytes.fromhex(f['client_seed']))
pub=priv.public_key().public_bytes(Encoding.Raw,PublicFormat.Raw)
assert packet('client_hello',0,20)[1]==pub
hello=packet('server_hello',1,21);server=hello[2];iv=hello[3]
shared=priv.exchange(X25519PublicKey.from_public_bytes(server))
key=bytes(a^b for a,b in zip(shared,hashlib.sha256(f['pin'].encode()).digest()))
stream=Cipher(algorithms.AES(key),modes.CTR(iv)).encryptor()
assert stream.update(server)==packet('client_verify',2,22)[2]
assert stream.update(packet('server_verify',3,23)[3])==pub
assert stream.update(f['request_plain'].encode()).hex()==f['request_cipher']
assert stream.update(bytes.fromhex(f['response_cipher'])).decode()==f['response_plain']
print('PASS: known-answer X25519/PoP/AES-CTR fixture, including continuous bidirectional stream')
print('Scope: independent Python fixture validation, NOT a Dart runtime or ESP integration test.')
