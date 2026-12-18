from pathlib import Path
import json,hashlib
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey
from cryptography.hazmat.primitives.serialization import Encoding,PublicFormat
from cryptography.hazmat.primitives.ciphers import Cipher,algorithms,modes
root=Path(__file__).resolve().parents[1]/'test/fixtures';root.mkdir(exist_ok=True)
def varint(n):
 o=[]
 while n>127:o.append((n&127)|128);n>>=7
 return bytes(o+[n])
def integer(f,n):return varint(f<<3)+varint(n)
def data(f,b):return varint((f<<3)|2)+varint(len(b))+b
def packet(t,f,n):return integer(2,1)+data(11,integer(1,t)+data(f,n))
client_seed=bytes(range(1,33));server_seed=bytes(range(33,65));iv=bytes(range(160,176));pin='12345678'
c=X25519PrivateKey.from_private_bytes(client_seed);s=X25519PrivateKey.from_private_bytes(server_seed)
cp=c.public_key().public_bytes(Encoding.Raw,PublicFormat.Raw);sp=s.public_key().public_bytes(Encoding.Raw,PublicFormat.Raw)
shared=s.exchange(c.public_key());assert shared==c.exchange(s.public_key())
h=hashlib.sha256(pin.encode()).digest();key=bytes(a^b for a,b in zip(shared,h));cipher=Cipher(algorithms.AES(key),modes.CTR(iv)).encryptor()
verify_server=cipher.update(sp);verify_client=cipher.update(cp)
request=b'{"op":"info"}';response=b'{"ok":true,"hardware_id":"aabbccddeeff"}'
f={'pin':pin,'client_seed':client_seed.hex(),'client_hello':packet(0,20,data(1,cp)).hex(),
   'server_hello':packet(1,21,data(2,sp)+data(3,iv)).hex(),
   'client_verify':packet(2,22,data(2,verify_server)).hex(),
   'server_verify':packet(3,23,data(3,verify_client)).hex(),
   'request_plain':request.decode(),'request_cipher':cipher.update(request).hex(),
   'response_plain':response.decode(),'response_cipher':cipher.update(response).hex()}
(root/'security1.json').write_text(json.dumps(f,indent=2)+'\n')
print('Generated deterministic X25519/AES-CTR reference fixture with Python cryptography; no real credentials.')
