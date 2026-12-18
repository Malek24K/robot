"""Publisher tests use temporary keys + NON-FLASHABLE synthetic application fixtures.
They do not build ESP32 firmware or prove real-device update/recovery behavior.
"""
from pathlib import Path
import base64, hashlib, json, os, struct, sys, tempfile, unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import ota_release as o
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa

def fixture(key,version='1.6.1',size=12288):
    # Structurally valid checksum-bearing image only; NOT executable robot code.
    data=bytearray(size);struct.pack_into('<I',data,0,0xabcd5432)
    data[144:176]=hashlib.sha256(b'VIMO NON-FLASHABLE TEST FIXTURE').digest()
    marker=f'VIMO-FW-META\n{version}\n{o.BOARD}\n{o.LAYOUT}\n'.encode()
    pem=key.public_key().public_bytes(serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo)
    text=marker+pem+o.key_id(key.public_key()).encode();data[256:256+len(text)]=text
    header=bytearray(24);header[0]=0xe9;header[1]=1;header[12]=5;header[23]=1
    b=bytes(header)+struct.pack('<II',0x3c000020,len(data))+bytes(data)
    checksum=0xef
    for x in data: checksum^=x
    where=((len(b)+16)//16)*16-1;b+=b'\0'*(where-len(b))+bytes([checksum]);b+=hashlib.sha256(b).digest()
    return b

def modify_manifest(blob,**changes):
    n=struct.unpack_from('<I',blob,8)[0];m=json.loads(blob[12:12+n]);m.update(changes)
    h=json.dumps(m,separators=(',',':')).encode();return blob[:8]+struct.pack('<I',len(h))+h+blob[12+n:]

class ReleaseTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.key=rsa.generate_private_key(public_exponent=65537,key_size=2048)
        cls.image=fixture(cls.key);cls.blob=o.pack_image(cls.image,'1.6.1',cls.key)
    def test_01_round_trip_signature_hash_checksum(self):
        m,image=o.verify_package(self.blob,self.key.public_key());self.assertEqual(image,self.image);self.assertEqual(m['version'],'1.6.1')
    def test_02_signature_tamper_rejected(self):
        n=struct.unpack_from('<I',self.blob,8)[0];m=json.loads(self.blob[12:12+n]);sig=bytearray(base64.b64decode(m['signature']));sig[7]^=1
        with self.assertRaises(o.ReleaseError):o.verify_package(modify_manifest(self.blob,signature=base64.b64encode(sig).decode()),self.key.public_key())
    def test_03_payload_tamper_rejected(self):
        blob=bytearray(self.blob);blob[-40]^=1
        with self.assertRaises(o.ReleaseError):o.verify_package(bytes(blob),self.key.public_key())
    def test_04_truncation_and_extra_data_rejected(self):
        for blob in [self.blob[:-1],self.blob+b'X',b'',self.blob[:12]]:
            with self.assertRaises(o.ReleaseError):o.verify_package(blob,self.key.public_key())
    def test_05_wrong_publisher_rejected(self):
        other=rsa.generate_private_key(public_exponent=65537,key_size=2048)
        with self.assertRaises(o.ReleaseError):o.verify_package(self.blob,other.public_key())
    def test_06_wrong_board_layout_version_rejected(self):
        for field,value in [('board','esp32s3'),('layout','huge_app'),('version','1.6.2'),('image_size',True),('format',True)]:
            with self.assertRaises(o.ReleaseError):o.verify_package(modify_manifest(self.blob,**{field:value}),self.key.public_key())
    def test_07_bad_esp_header_checksum_rejected_before_signing(self):
        for offset in (0,12,32,len(self.image)-33):
            image=bytearray(self.image);image[offset]^=1
            with self.assertRaises(o.ReleaseError):o.pack_image(bytes(image),'1.6.1',self.key)
    def test_08_marker_version_mismatch_rejected(self):
        with self.assertRaises(o.ReleaseError):o.pack_image(self.image,'1.6.2',self.key)
    def test_09_oversize_rejected(self):
        with self.assertRaises(o.ReleaseError):o.pack_image(self.image+b'\xff'*o.MAX_IMAGE,'1.6.1',self.key)
    def test_10_local_key_initialization_and_no_silent_rotation(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);header=root/'OtaSigningKey.h';keypath=root/'.private/owner.pem'
            key=o.prepare_key(keypath,header,initialize=True);identity=o.installed_key_id(header)
            self.assertEqual(identity,o.key_id(key.public_key()));self.assertNotIn('PRIVATE KEY',header.read_text())
            self.assertEqual(o.key_id(o.prepare_key(keypath,header,initialize=True).public_key()),identity)
            if os.name!='nt':self.assertEqual(keypath.stat().st_mode&0o777,0o600)
            keypath.unlink()
            with self.assertRaises(o.ReleaseError):o.prepare_key(keypath,header,initialize=True)
    def test_11_first_key_requires_explicit_owner_action(self):
        with tempfile.TemporaryDirectory() as d:
            with self.assertRaises(o.ReleaseError):o.prepare_key(Path(d)/'key.pem',Path(d)/'header.h')
    def test_12_versions_numeric_not_lexical(self):
        self.assertGreater(o.version_code('1.10.0'),o.version_code('1.9.999'))
        for v in ['01.6.0','1.6.0-beta','1.6','1000.1.1','1.0.0\n']:
            with self.assertRaises(o.ReleaseError):o.version_code(v)
    def test_13_wrong_compiled_key_rejected(self):
        other=rsa.generate_private_key(public_exponent=65537,key_size=2048)
        with self.assertRaises(o.ReleaseError):o.pack_image(self.image,'1.6.1',other)
    def test_14_partition_table(self):
        rows=[('nvs',1,2,0x9000,0x5000),('otadata',1,0,0xe000,0x2000),('app0',0,0x10,0x10000,o.MAX_IMAGE),
              ('app1',0,0x11,0x1f0000,o.MAX_IMAGE),('spiffs',1,0x82,0x3d0000,0x20000),('coredump',1,3,0x3f0000,0x10000)]
        table=b''.join(struct.pack('<HBBII16sI',0x50aa,t,st,a,n,name.encode(),0) for name,t,st,a,n in rows)+b'\xff'*32
        o.check_partition_binary(table)
        broken=bytearray(table);broken[12]^=1
        with self.assertRaises(o.ReleaseError):o.check_partition_binary(bytes(broken))
    def test_15_duplicate_manifest_key_rejected(self):
        n=struct.unpack_from('<I',self.blob,8)[0];h=self.blob[12:12+n];h=b'{"version":"1.6.1",'+h[1:]
        with self.assertRaises(o.ReleaseError):o.verify_package(o.MAGIC+struct.pack('<I',len(h))+h+self.blob[12+n:],self.key.public_key())
    def test_16_cross_language_canonical_fixture(self):
        m,_=o.verify_package(self.blob,self.key.public_key())
        self.assertTrue(o.canonical(m).startswith(b'VIMO-OTA-1\nVIMO\nesp32c3-supermini-4mb\nesp32c3-4m-min-spiffs-v1\n1.6.1\n'))
        self.assertTrue(o.canonical(m).endswith((m['key_id']+'\n').encode()))

if __name__=='__main__':unittest.main(verbosity=2)
