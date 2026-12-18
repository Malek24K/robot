"""Source-only rename/compatibility checks; does not compile Dart or ESP32."""
from pathlib import Path
import json,re,sys
r=Path(__file__).resolve().parents[1]
checks=[]
def text(p): return (r/p).read_text(encoding='utf-8')
def check(label,ok):
 checks.append({'check':label,'passed':bool(ok)})
 print(('PASS ' if ok else 'FAIL ')+label)
f='firmware/VIMO_ESP32C3/'
app=text('lib/app.dart');native=text('tool/native/MainActivity.kt');bridge=text('tool/android_bridge.dart')
check('Flutter Arabic and English titles use VIMO / فيمو',"title: 'فيمو | VIMO'" in app and "Text('فيمو'" in app)
check('Firmware sketch and directory names match',(r/(f+'VIMO_ESP32C3.ino')).is_file() and not (r/'firmware/NUNO_ESP32C3').exists())
check('App release version is 1.6.0+10','version: 1.6.0+10' in text('pubspec.yaml'))
check('Firmware version is 1.6.0','#define VIMO_FW_VERSION "1.6.0"' in text(f+'Config.h'))
check('New robot ID and setup SSID prefix are consistent',
 '"VIMO-%06lX"' in text(f+'VIMO_ESP32C3.ino') and
 'String("VIMO-SETUP-")' in text(f+'Connected.h') and
 'String("VIMO-SETUP-")' in text(f+'WifiSetup.h') and
 'PatternMatcher("VIMO-SETUP-"' in native)
check('Native bridge revision is 142 on both sides','VIMO_NATIVE_BRIDGE_VERSION = 142' in native and 'VIMO_NATIVE_BRIDGE_VERSION = 142' in bridge)
check('Native channel names remain matched',all(
 name in native and name in text(file) for name,file in [
 ('nuno/wifi_setup','lib/services/wifi_setup_access.dart'),
 ('nuno/local_network','lib/services/local_network_access.dart')]))
check('Legacy Android 140 and 141 sources preserved for safe upgrade',
 "['140', '141']" in bridge and all((r/f'tool/native/legacy/MainActivity_v{v}.kt.txt').is_file() for v in (140,141)))
check('Native installer applies Android and iOS display branding',
 'applyAndroidBranding(xml)' in text('tool/setup.dart') and 'applyIosBranding(info)' in text('tool/setup.dart') and
 "vimoLauncherLabel = 'VIMO | فيمو'" in text('tool/branding.dart'))
check('Existing Dart package, application ID and stored keys retained',
 'name: nuno_companion' in text('pubspec.yaml') and "'--org', 'dev.nuno'" in text('tool/setup.dart') and
 "'--project-name', 'nuno_companion'" in text('tool/setup.dart') and
 "'nuno_$key'" in text('lib/core/storage.dart') and 'prefs.begin("nuno",false)' in text(f+'VIMO_ESP32C3.ino'))
check('Old default profile migration exists on app and firmware',
 "value.toUpperCase() == 'NUNO'" in text('lib/core/models.dart') and
 'profileName.equalsIgnoreCase("NUNO")||profileName=="نونو"' in text(f+'Connected.h'))
check('mDNS host renamed without changing discovery service contract',
 'String("vimo-")' in text(f+'WifiSetup.h') and 'MDNS.addService("nuno","tcp",80)' in text(f+'WifiSetup.h') and
 "startDiscovery('_nuno._tcp'" in text('lib/services/robot_discovery.dart') and
 '<string>_nuno._tcp</string>' in text('tool/setup.dart'))
check('HMAC domain separator preserved on both endpoints',
 'nuno-discovery-v1' in text(f+'WifiSetup.h') and 'nuno-discovery-v1' in text('lib/services/robot_discovery.dart'))
check('Old and new setup networks excluded from home network picker',
 "ssid.startsWith('VIMO-SETUP-') || ssid.startsWith('NUNO-SETUP-')" in text('lib/services/softap_setup.dart'))
check('Previous HTTP client factory fix retained',
 'clientFactory ?? (() => http.Client())' in text('lib/services/provisioning_http.dart'))
check('No old visible branding remains outside explicit migration lines',
 not any(any(re.search('NUNO|Nuno|نونو',line) and not any(allowed in line for allowed in
 ["String.fromEnvironment('NUNO_CLOUD_",'value.toUpperCase()',"ssid.startsWith('NUNO-SETUP-')",'profileName.equalsIgnoreCase("NUNO")'])
 for line in p.read_text().splitlines()) for p in list((r/'lib').rglob('*.dart'))+list((r/f).glob('*.h'))+list((r/f).glob('*.ino'))))
# The default-name transition must not modify binary certificate roots or wire keys.
check('No new BLE runtime dependency', 'flutter_reactive_ble' not in text('pubspec.yaml'))
(r/'validation_v160').mkdir(exist_ok=True)
(r/'validation_v160/branding_checks.json').write_text(json.dumps({'scope':'Source/static checks only','checks':checks},indent=2)+'\n')
sys.exit(0 if all(c['passed'] for c in checks) else 1)
