"""Cross-file contract checks; not a Flutter compiler or hardware test."""
from pathlib import Path
import json,re
r=Path(__file__).resolve().parents[1]
ino='\n'.join(p.read_text() for p in (r/'firmware/VIMO_ESP32C3').glob('*') if p.suffix in ['.ino','.h'])
dart=(r/'lib/services/robot_api.dart').read_text();cloud=(r/'lib/services/cloud_api.dart').read_text()
sql=(r/'backend/supabase.sql').read_text()+(r/'backend/v12_couple.sql').read_text()
checks=[]
def check(name,ok):
 checks.append({'check':name,'passed':bool(ok)});print(('PASS ' if ok else 'FAIL ')+name)
local=set(re.findall(r"_request\('(GET|POST|PUT|DELETE)',\s*'([^']+)'",dart))
routes={(method,path) for path,method in re.findall(r'server.on\("([^"]+)",\s*HTTP_(GET|POST|PUT|DELETE)',ino)}
check('All native local routes have firmware handlers',local<=routes and bool(local))
rpc=set(re.findall(r"rpc\('(nuno_[a-z0-9_]+)'",cloud))|{'nuno_device_poll_v2','nuno_device_nudge'}
func=set(re.findall(r'FUNCTION public\.(nuno_[a-z0-9_]+)\(',sql))
check('All cloud RPCs exist in SQL',rpc<=func)
check('TLS certificate verification enabled','tls.setCACert(VIMO_CLOUD_ROOTS)' in ino and not re.search(r'\bsetInsecure\s*\(',ino))
check('Cloud worker sleeps on its queue','xQueueReceive(cloudJobs,&job,portMAX_DELAY)' in ino)
check('Setup uses Security 1 with no plaintext fallback','&protocomm_security1' in ino and 'protocomm_security0' not in ino)
check('SoftAP setup has bounded window and completion grace','closeAt=millis()+60000' in ino and 'now-opened>=WindowMs' in ino and 'stopping=false; // Normal loop' in ino)
check('No API key printed on serial',not re.search(r'Serial\.(?:print|println)\([^;]*apiKey',ino))
check('No runtime BLE dependency or transport','flutter_reactive_ble' not in (r/'pubspec.yaml').read_text() and 'protocomm_ble' not in ino and not (r/'lib/services/ble_setup.dart').exists())
wire=(r/'lib/services/provisioning_http.dart').read_text();setup=(r/'lib/services/softap_setup.dart').read_text()
check('HTTP provisioning endpoints and port match','constexpr uint16_t SETUP_PORT = 8080;' in ino and 'http://192.168.4.1:8080' in wire and all(x in ino and x in wire for x in ['prov-session','nuno-setup']))
check('Protocol and request idempotency match', all(x in ino and x in setup for x in ['request_id','ssid_b64','pass_b64','softap']))
check('Ordinary setup-AP authentication bypass removed','bool appAuthorize(){return authorizeDevice();}' in ino and '!apEnabled && !pairingActive()' in ino)
check('Plaintext Wi-Fi write is disabled','replyError(410,"use_secure_setup")' in ino)
check('Setup window only auto-opens for unconfigured devices','if(staSsid.isEmpty())' in ino and '[SETUP] Saved Wi-Fi' in ino)
check('Secure temporary binding before Wi-Fi submission', 'rememberPendingPairing(identity)' in (r/'lib/ui/screens/pairing_screen.dart').read_text())
check('Six shared routine slots','MAX_ROUTINES = 6' in ino and 'routines.length >= 6' in (r/'lib/state/app_controller.dart').read_text())
check('Messages agree on 672-byte body and 8-page limit','frames.size()<=8' in ino and 'Uint8List(672)' in (r/'lib/services/oled_renderer.dart').read_text() and 'octet_length(decode(s,\'base64\'))<>672' in sql)
check('Large routine settings use NVS blob','putBytes("routines12"' in ino and 'getBytes("routines12"' in ino)
check('Buzzer pin separated from existing wiring','BUZZER_PIN = 5' in ino and 'OLED_SDA = 6' in ino and 'OLED_SCL = 7' in ino and 'POWER_BUTTON_PIN = 3' in ino and 'HEAD_TOUCH_PIN = 4' in ino)
missing=[]
for f in (r/'lib').rglob('*.dart'):
 for imp in re.findall(r"import '([^']+)';",f.read_text()):
  if ':' not in imp and not(f.parent/imp).resolve().is_file():missing.append(str(f)+':'+imp)
check('Relative Dart imports resolve',not missing)
check('Runtime has no simulated HTTP or seeded inbox',not any('package:http/testing.dart' in f.read_text() or 'MockClient' in f.read_text() for f in (r/'lib').rglob('*.dart')))
(r/'docs/static_contract_results.json').write_text(json.dumps({'scope':'Static checks only','checks':checks},indent=2))
raise SystemExit(0 if all(c['passed'] for c in checks) else 1)
