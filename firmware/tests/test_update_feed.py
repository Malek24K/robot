"""Local feed publisher tests using a non-flashable synthetic signed fixture."""
from pathlib import Path
import json, sys, tempfile, unittest
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_ota_release import fixture
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives import serialization
from ota_release import pack_image, ReleaseError
from publish_update_feed import prepare

class FeedTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.key = rsa.generate_private_key(public_exponent=65537,key_size=2048)
        self.pub = self.root/'publisher.pem'
        self.pub.write_bytes(self.key.public_key().public_bytes(serialization.Encoding.PEM,
            serialization.PublicFormat.SubjectPublicKeyInfo))
        self.out = self.root/'updates'
    def package(self, version):
        f = self.root / f'VIMO-{version}-ESP32C3.vimo'
        f.write_bytes(pack_image(fixture(self.key, version),version,self.key))
        return f
    def test_publish_verified_and_newer_version_only(self):
        p = self.package('1.6.1')
        result = prepare(p,self.pub,self.out,'أول تحديث')
        feed = json.loads(result.read_text())
        self.assertEqual(feed['version'],'1.6.1')
        self.assertEqual((self.out/feed['file']).read_bytes(),p.read_bytes())
        with self.assertRaises(ReleaseError):prepare(p,self.pub,self.out,'إعادة نشر')
        p2 = self.package('1.6.2')
        prepare(p2,self.pub,self.out,'إصلاحات')
        self.assertEqual(json.loads(result.read_text())['version'],'1.6.2')
    def test_different_publisher_key_rejected(self):
        other = rsa.generate_private_key(public_exponent=65537,key_size=2048)
        p = self.root/'VIMO-1.6.1-ESP32C3.vimo'
        p.write_bytes(pack_image(fixture(other,'1.6.1'),'1.6.1',other))
        with self.assertRaises(ReleaseError):prepare(p,self.pub,self.out,'')
    def test_modified_data_rejected(self):
        p=self.package('1.6.1')
        corrupted=bytearray(p.read_bytes());corrupted[-2]^=4;p.write_bytes(corrupted)
        with self.assertRaises(ReleaseError):prepare(p,self.pub,self.out,'')
    def test_oversized_notes_rejected(self):
        with self.assertRaises(ReleaseError):prepare(self.package('1.6.1'),self.pub,self.out,'a'*401)
    def test_wrong_filename_rejected(self):
        p=self.package('1.6.1')
        wrong=self.root/'wrong.vimo';wrong.write_bytes(p.read_bytes())
        with self.assertRaises(ReleaseError):prepare(wrong,self.pub,self.out,'')

if __name__=='__main__':unittest.main(verbosity=2)
