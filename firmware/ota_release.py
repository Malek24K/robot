"""VIMO OTA publisher tools. Private keys are generated locally, NEVER shipped.
Python 3.10+ and cryptography are required. See OTA_OWNER_AR.md.
The .vimo signature is an application-level release signature, not ESP Secure Boot.
"""
from __future__ import annotations
import argparse, base64, hashlib, json, os, pathlib, re, struct, sys
from typing import Any
from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa

ROOT = pathlib.Path(__file__).resolve().parent
BOARD = 'esp32c3-supermini-4mb'
LAYOUT = 'esp32c3-4m-min-spiffs-v1'
MAX_IMAGE = 0x1E0000
MAGIC = b'VIMOOTA1'
FIELDS = {'format','product','board','layout','version','image_size','sha256','elf_sha256','key_id','signature'}
VERSION_RE = re.compile(r'(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\Z')

class ReleaseError(ValueError):
    pass

def version_code(value: str) -> int:
    if not isinstance(value, str) or not VERSION_RE.fullmatch(value):
        raise ReleaseError('Version must be MAJOR.MINOR.PATCH, 0..999 each, no leading zeros.')
    a,b,c=map(int,value.split('.')); return a*1000000+b*1000+c

def key_id(key: rsa.RSAPublicKey) -> str:
    der=key.public_bytes(serialization.Encoding.DER,serialization.PublicFormat.SubjectPublicKeyInfo)
    return hashlib.sha256(der).hexdigest()[:16]

def load_private(path: pathlib.Path) -> rsa.RSAPrivateKey:
    key=serialization.load_pem_private_key(path.read_bytes(),password=None)
    if not isinstance(key,rsa.RSAPrivateKey) or key.key_size!=2048 or key.public_key().public_numbers().e!=65537:
        raise ReleaseError('Use an RSA-2048 private key with public exponent 65537.')
    return key

def installed_key_id(header: pathlib.Path) -> str:
    if not header.exists(): return ''
    match=re.search(r'VIMO_OTA_KEY_ID\[\]\s*=\s*"([a-f0-9]*)"',header.read_text())
    if not match: raise ReleaseError('Unrecognized OtaSigningKey.h; refusing to replace it.')
    return match.group(1)

def prepare_key(path: pathlib.Path, header: pathlib.Path, *, initialize: bool=False) -> rsa.RSAPrivateKey:
    pinned=installed_key_id(header)
    if not path.exists():
        if pinned: raise ReleaseError('The pinned key already exists but its PRIVATE key is missing. Restore the backup; NEVER silently rotate a deployed fleet key.')
        if not initialize: raise ReleaseError('First build: add --init-signing to generate the owner key locally.')
        key=rsa.generate_private_key(public_exponent=65537,key_size=2048)
        path.parent.mkdir(parents=True,exist_ok=True)
        private=key.private_bytes(serialization.Encoding.PEM,serialization.PrivateFormat.PKCS8,serialization.NoEncryption())
        fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
        with os.fdopen(fd,'wb') as out: out.write(private)
        print('Owner key created locally. BACK UP this private file; NEVER send it to users:',path)
    key=load_private(path); public=key.public_key(); identity=key_id(public)
    if pinned and pinned!=identity:
        raise ReleaseError('Private key does not match the pinned publisher key. Refusing key rotation.')
    pem=public.public_bytes(serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo).decode('ascii')
    header.parent.mkdir(parents=True,exist_ok=True)
    header.write_text('#pragma once\n// PUBLIC release-verification key. Never put a private key here.\n'
        f'constexpr char VIMO_OTA_KEY_ID[] = "{identity}";\n'
        'constexpr char VIMO_OTA_PUBLIC_KEY_PEM[] = R"VIMO_KEY('+pem+')VIMO_KEY";\n',encoding='utf-8')
    # Safe to distribute; useful for independently checking a release.
    header.with_name('ota_release_public.pem').write_text(pem,encoding='ascii')
    return key

def check_image(data: bytes, version: str, *, require_marker: bool=True) -> str:
    version_code(version)
    if not 1024<=len(data)<=MAX_IMAGE:
        raise ReleaseError(f'Application must fit an OTA slot: 1024..{MAX_IMAGE} bytes. Do not switch back to Huge APP.')
    if data[0]!=0xE9 or not 1<=data[1]<=16 or data[12:14]!=b'\x05\x00':
        raise ReleaseError('Not an ESP32-C3 application image. Use sketch.ino.bin, NEVER merged/bootloader/partitions BIN.')
    if data[32:36]!=b'\x32\x54\xcd\xab':
        raise ReleaseError('No ESP application descriptor at offset 32.')
    if require_marker:
        marker=f'VIMO-FW-META\n{version}\n{BOARD}\n{LAYOUT}\n'.encode('ascii')
        if marker not in data: raise ReleaseError('Firmware identity marker/version does not match this release. Rebuild the matching VIMO source.')
    pos=24; checksum=0xEF
    for _ in range(data[1]):
        if pos+8>len(data): raise ReleaseError('Truncated image segment header.')
        _,length=struct.unpack_from('<II',data,pos); pos+=8
        if length>len(data)-pos: raise ReleaseError('Truncated image segment.')
        for value in data[pos:pos+length]: checksum ^= value
        pos+=length
    checksum_at=((pos+16)//16)*16-1
    if checksum_at>=len(data) or data[checksum_at]!=checksum:
        raise ReleaseError('ESP image checksum failed.')
    end=checksum_at+1
    if data[23] not in (0,1): raise ReleaseError('Unsupported ESP image hash flag.')
    if data[23]==1:
        if data[end:end+32]!=hashlib.sha256(data[:end]).digest():
            raise ReleaseError('ESP appended SHA-256 failed.')
        end+=32
    if any(value!=0xFF for value in data[end:]):
        raise ReleaseError('Unexpected trailing data. This tool accepts ordinary app images, not Secure Boot images or merged flash files.')
    return data[176:208].hex()

def validate_manifest(m: dict[str,Any]) -> None:
    if not isinstance(m,dict) or set(m)!=FIELDS: raise ReleaseError('Unexpected manifest fields.')
    if type(m['format']) is not int or m['format']!=1 or m['product']!='VIMO' or m['board']!=BOARD or m['layout']!=LAYOUT:
        raise ReleaseError('Wrong format/product/board/flash layout.')
    version_code(m['version'])
    if type(m['image_size']) is not int or not 1024<=m['image_size']<=MAX_IMAGE: raise ReleaseError('Invalid image size.')
    for name,n in [('sha256',64),('elf_sha256',64),('key_id',16)]:
        if not isinstance(m[name],str) or not re.fullmatch(f'[a-f0-9]{{{n}}}',m[name]): raise ReleaseError('Invalid digest/key ID.')
    if not isinstance(m['signature'],str) or len(m['signature'])!=344: raise ReleaseError('Invalid signature length.')
    try: signature=base64.b64decode(m['signature'],validate=True)
    except Exception as exc: raise ReleaseError('Invalid signature encoding.') from exc
    if len(signature)!=256: raise ReleaseError('Invalid RSA signature size.')

def canonical(m: dict[str,Any]) -> bytes:
    # These exact ASCII lines, including the FINAL newline, are also constructed
    # in OtaFormat.h. JSON key ordering and whitespace are not signed.
    return (f"VIMO-OTA-1\nVIMO\n{m['board']}\n{m['layout']}\n{m['version']}\n"
            f"{m['image_size']}\n{m['sha256']}\n{m['elf_sha256']}\n{m['key_id']}\n").encode('ascii')

def pack_image(data: bytes, version: str, key: rsa.RSAPrivateKey) -> bytes:
    elf=check_image(data,version)
    public_pem=key.public_key().public_bytes(serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo)
    if public_pem not in data or key_id(key.public_key()).encode('ascii') not in data:
        raise ReleaseError('This application does not contain the matching pinned PUBLIC key. Rebuild after preparing OtaSigningKey.h.')
    m={'format':1,'product':'VIMO','board':BOARD,'layout':LAYOUT,'version':version,
       'image_size':len(data),'sha256':hashlib.sha256(data).hexdigest(),'elf_sha256':elf,'key_id':key_id(key.public_key())}
    signature=key.sign(canonical(m),padding.PKCS1v15(),hashes.SHA256())
    m['signature']=base64.b64encode(signature).decode('ascii');validate_manifest(m)
    header=json.dumps(m,ensure_ascii=True,sort_keys=True,separators=(',',':')).encode('ascii')
    if len(header)>2048: raise ReleaseError('Manifest too large.')
    return MAGIC+struct.pack('<I',len(header))+header+data

def no_duplicates(pairs: list[tuple[str,Any]]) -> dict[str,Any]:
    result={}
    for name,value in pairs:
        if name in result: raise ReleaseError('Duplicate JSON field.')
        result[name]=value
    return result

def verify_package(blob: bytes, public: rsa.RSAPublicKey) -> tuple[dict[str,Any],bytes]:
    if len(blob)<12 or len(blob)>MAX_IMAGE+2060 or blob[:8]!=MAGIC: raise ReleaseError('Not a VIMO OTA package.')
    n=struct.unpack_from('<I',blob,8)[0]
    if not 100<=n<=2048 or 12+n>=len(blob): raise ReleaseError('Invalid manifest length.')
    try: m=json.loads(blob[12:12+n],object_pairs_hook=no_duplicates)
    except (ValueError,UnicodeError) as exc: raise ReleaseError('Invalid manifest JSON.') from exc
    validate_manifest(m);data=blob[12+n:]
    if len(data)!=m['image_size'] or hashlib.sha256(data).hexdigest()!=m['sha256']:
        raise ReleaseError('Image size/SHA-256 mismatch.')
    if check_image(data,m['version'])!=m['elf_sha256']: raise ReleaseError('ELF hash mismatch.')
    if not isinstance(public,rsa.RSAPublicKey) or public.key_size!=2048 or key_id(public)!=m['key_id']:
        raise ReleaseError('Wrong publisher public key.')
    try: public.verify(base64.b64decode(m['signature'],validate=True),canonical(m),padding.PKCS1v15(),hashes.SHA256())
    except InvalidSignature as exc: raise ReleaseError('Publisher signature verification failed.') from exc
    return m,data

def make_release(binary: pathlib.Path, output: pathlib.Path, version: str, key: rsa.RSAPrivateKey) -> dict[str,Any]:
    blob=pack_image(binary.read_bytes(),version,key)
    m,_=verify_package(blob,key.public_key())
    output.parent.mkdir(parents=True,exist_ok=True);output.write_bytes(blob)
    output.with_suffix('.vimo.sha256').write_text(hashlib.sha256(blob).hexdigest()+'  '+output.name+'\n')
    return m

def check_partition_binary(data: bytes) -> None:
    expected={
      'nvs':(1,2,0x9000,0x5000),'otadata':(1,0,0xe000,0x2000),
      'app0':(0,0x10,0x10000,MAX_IMAGE),'app1':(0,0x11,0x1F0000,MAX_IMAGE),
      'spiffs':(1,0x82,0x3D0000,0x20000),'coredump':(1,3,0x3F0000,0x10000)}
    found={}
    for offset in range(0,len(data)-31,32):
        magic,kind,subtype,address,size,label,_=struct.unpack_from('<HBBII16sI',data,offset)
        if magic in (0xFFFF,0xEBEB): break
        if magic!=0x50AA: raise ReleaseError('Invalid partition-table entry.')
        name=label.split(b'\0',1)[0].decode('ascii')
        if name in found: raise ReleaseError('Duplicate partition name.')
        found[name]=(kind,subtype,address,size)
    if found!=expected: raise ReleaseError('Compiled partition table is NOT the required OTA layout. Do not flash it.')

def main() -> None:
    p=argparse.ArgumentParser(description=__doc__);sub=p.add_subparsers(dest='action',required=True)
    init=sub.add_parser('init');init.add_argument('--key',type=pathlib.Path,default=ROOT/'.private/ota_release_private.pem')
    init.add_argument('--header',type=pathlib.Path,default=ROOT/'VIMO_ESP32C3/OtaSigningKey.h')
    pack=sub.add_parser('pack');pack.add_argument('--bin',type=pathlib.Path,required=True);pack.add_argument('--version',required=True)
    pack.add_argument('--key',type=pathlib.Path,required=True);pack.add_argument('--out',type=pathlib.Path,required=True)
    verify=sub.add_parser('verify');verify.add_argument('file',type=pathlib.Path);verify.add_argument('--public-key',type=pathlib.Path,required=True)
    args=p.parse_args()
    if args.action=='init': prepare_key(args.key,args.header,initialize=True);print('Public key ready. Keep the private backup separate from all source/distribution ZIPs.')
    elif args.action=='pack':
        m=make_release(args.bin,args.out,args.version,load_private(args.key));print('Signed update:',args.out,'version',m['version'],'bytes',m['image_size'])
    else:
        pub=serialization.load_pem_public_key(args.public_key.read_bytes());m,_=verify_package(args.file.read_bytes(),pub)
        print('Verified signature, ESP checksum, SHA-256, board and layout:',m['version'])

if __name__=='__main__':
    try: main()
    except (OSError,ValueError,TypeError) as exc:
        print('Release stopped:',exc,file=sys.stderr);sys.exit(1)
