"""Build VIMO with two OTA slots, verify outputs, sign a single end-user .vimo.
No Arduino IDE is needed. Owner needs Python3 + Arduino CLI; users only need the app.
First setup: python build_firmware.py --install --init-signing --port COM5
Later release: python build_firmware.py --version 1.6.1
USB upload occurs ONLY when --port is explicitly supplied. Never erases all flash.
"""
from __future__ import annotations
import argparse, json, os, pathlib, re, shutil, subprocess, sys
try:
    import ota_release as release
except ImportError as exc:
    raise SystemExit('Install publisher dependency: python -m pip install -r requirements-ota.txt') from exc
ROOT=pathlib.Path(__file__).resolve().parent
INDEX='https://espressif.github.io/arduino-esp32/package_esp32_index.json'
FQBN='esp32:esp32:esp32c3:CDCOnBoot=cdc,FlashMode=dio,FlashFreq=40,FlashSize=4M,PartitionScheme=min_spiffs,EraseFlash=none'
CORE='2.0.17'
LIBRARIES=['ArduinoJson@7.4.3','Adafruit BusIO@1.17.4','Adafruit GFX Library@1.12.6','Adafruit SSD1306@2.5.17']

def main() -> None:
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--install',action='store_true');p.add_argument('--init-signing',action='store_true')
    p.add_argument('--signing-key',type=pathlib.Path,default=pathlib.Path(os.environ.get('VIMO_OTA_SIGNING_KEY',str(ROOT/'.private/ota_release_private.pem'))))
    p.add_argument('--version',help='Set firmware MAJOR.MINOR.PATCH before compiling, e.g. 1.6.1')
    p.add_argument('--port',help='USB installation/migration only, e.g. COM5 or /dev/ttyACM0')
    args=p.parse_args();cli=shutil.which('arduino-cli')
    if not cli: raise RuntimeError('Install Arduino CLI and add it to PATH. Arduino IDE is NOT required.')
    def run(*a: str) -> None:
        print('>', ' '.join((cli,*a)),flush=True);subprocess.run([cli,*a],check=True)
    if args.install:
        run('core','update-index','--additional-urls',INDEX)
        run('core','install','esp32:esp32@'+CORE,'--additional-urls',INDEX)
        run('lib','update-index')
        for library in LIBRARIES: run('lib','install',library)
    # Fail on a different installed core rather than claiming it is the pinned SDK.
    installed=json.loads(subprocess.check_output([cli,'core','list','--json'],text=True))
    platforms=installed.get('platforms',[]) if isinstance(installed,dict) else installed
    candidates=[v for v in platforms if v.get('id')=='esp32:esp32']
    def installed_version(entry):
        value=entry.get('installed') or entry.get('installed_version')
        if isinstance(value,dict): return value.get('version')
        return value
    if not any(installed_version(v)==CORE for v in candidates):
        raise RuntimeError('This source is pinned to ESP32 core '+CORE+'. Run with --install; do not silently compile with a different core.')
    sketch=ROOT/'VIMO_ESP32C3'; config=sketch/'Config.h'
    source=config.read_text(encoding='utf-8')
    if args.version:
        release.version_code(args.version)
        source,count=re.subn(r'#define VIMO_FW_VERSION "[^"]+"','#define VIMO_FW_VERSION "'+args.version+'"',source)
        if count!=1: raise RuntimeError('Missing unique VIMO_FW_VERSION define.')
        config.write_text(source,encoding='utf-8')
    found=re.search(r'#define VIMO_FW_VERSION "([^"]+)"',source)
    if not found: raise RuntimeError('No firmware version in Config.h.')
    version=found.group(1);release.version_code(version)
    key=release.prepare_key(args.signing_key,sketch/'OtaSigningKey.h',initialize=args.init_signing)
    build=ROOT/'build_ota'
    # Stale binaries can never be confused with a successful new build.
    if build.exists(): shutil.rmtree(build)
    build.mkdir()
    run('compile','--fqbn',FQBN,'--output-dir',str(build),str(sketch))
    binary=build/'VIMO_ESP32C3.ino.bin'; partitions=build/'VIMO_ESP32C3.ino.partitions.bin'
    if not binary.is_file() or not partitions.is_file(): raise RuntimeError('Compiler did not produce the required application/partition files.')
    release.check_partition_binary(partitions.read_bytes())
    output=ROOT/'releases'/('VIMO-'+version+'-ESP32C3.vimo')
    metadata=release.make_release(binary,output,version,key)
    (ROOT/'releases'/('VIMO-'+version+'-release.json')).write_text(json.dumps({
      'version':version,'board':release.BOARD,'layout':release.LAYOUT,'key_id':metadata['key_id'],
      'image_size':metadata['image_size'],'image_sha256':metadata['sha256'],
      'core':CORE,'fqbn':FQBN,'libraries':LIBRARIES,
      'test_status':'Build/package validation only; requires physical-device release testing.'},indent=2)+'\n')
    print('Signed end-user update:',output)
    print('NEVER send .private/, *.pem private keys, merged BIN, bootloader or partitions to users.')
    if args.port:
        print('USB OTA activation: preserving the existing NVS range 0x9000..0xDFFF. Keep stable power.')
        run('upload','--fqbn',FQBN,'--port',args.port,'--input-dir',str(build),str(sketch))
    print('Build and package checks completed. Test this release on a real robot before sharing it.')

if __name__=='__main__':
    try: main()
    except (RuntimeError,ValueError,OSError,subprocess.CalledProcessError) as exc:
        print('Build stopped:',exc,file=sys.stderr);sys.exit(1)
