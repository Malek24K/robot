"""Compile the actual uploaded/working WifiSetup process() against ArduinoJson.
Checks reply ordering and idempotency, not radio timing or a real phone.

Set ARDUINOJSON_DIR to the exact ArduinoJson7.4.3 src directory.
--baseline PATH must reproduce the original radio-before-ACK failure.
"""
from pathlib import Path
import argparse, os, subprocess, tempfile

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument('--baseline', type=Path)
args = parser.parse_args()
source = (args.baseline or root / 'VIMO_ESP32C3/WifiSetup.h').read_text()
json_dir = Path(os.environ.get('ARDUINOJSON_DIR', root.parents[1] / 'tooling/arduino_wifi_parents/libraries/ArduinoJson-7.4.3/src'))
if not (json_dir / 'ArduinoJson.h').is_file():
    raise SystemExit('Set ARDUINOJSON_DIR to ArduinoJson 7.4.3 src; no dependency download is performed.')

def extract(signature):
    start = source.index(signature)
    brace = source.index('{', start)
    depth, i = 1, brace + 1
    while depth:
        depth += (source[i] == '{') - (source[i] == '}')
        i += 1
    return source[start:i] + '\n'

prefix = r'''
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include <algorithm>
#include <openssl/evp.h>
#include <ArduinoJson.h>
struct String:std::string {
 using std::string::string;using std::string::operator=;
 String(const std::string& s):std::string(s){}
 bool isEmpty()const{return empty();}
};
using std::min;
uint32_t nowMs=1000;
uint32_t millis(){return nowMs;}
constexpr int WL_CONNECTED=3,WIFI_SCAN_RUNNING=-1,WIFI_SCAN_FAILED=-2,WIFI_AUTH_OPEN=0;
constexpr const char* FIRMWARE_VERSION="1.6.0";
String hardwareId="aabbcc",deviceName="VIMO-AABBCC",apiKey(64,'a');
bool ackPublished=false;
int queuedAcks=0,powerApplied=0;
std::vector<std::string> events;
struct Ip {String toString(){return "192.168.10.20";}};
struct {
 int begins=0,disconnects=0,connection=0;
 String ssid="Old home";
 int scanComplete(){return 1;}
 void scanDelete(){}
 void scanNetworks(bool,bool,bool,int){}
 int status(){return connection;}
 String SSID(){return ssid;}
 String SSID(int){return "New home";}
 int RSSI(int){return -40;}
 int encryptionType(int){return 3;}
 Ip localIP(){return {};}
 void disconnect(bool,bool){disconnects++;events.push_back("disconnect");connection=0;}
 int begin(const char* s,const char*){begins++;events.push_back("begin");ssid=s;nowMs+=12;return 0;}
} WiFi;
void applyRadioPower(){powerApplied++;}
bool validUuid(const String& s){return s.size()==36;}
size_t strlcpy(char* dst,const char* src,size_t cap){size_t n=strlen(src);if(cap){std::memcpy(dst,src,std::min(n,cap-1));dst[std::min(n,cap-1)]=0;}return n;}
int mbedtls_base64_decode(unsigned char* out,size_t cap,size_t* size,const unsigned char* in,size_t n){
 if(n==0){*size=0;return 0;}
 if(n%4||cap<(n/4)*3)return -1;
 int len=EVP_DecodeBlock(out,in,int(n));if(len<0)return -1;
 if(n&&in[n-1]=='=')len--;
 if(n>1&&in[n-2]=='=')len--;
 *size=size_t(len);return 0;
}
namespace nuno_pair {
 constexpr uint32_t JoinAckGraceMs=250;
 struct Request {uint32_t serial;char body[384];};
 struct Response {uint32_t serial;char body[480];};
 bool trying=false,scanStarted=false,inCallback=true,joinQueued=false;
 uint32_t connectAt=0,closeAt=9000,joinReadyAt=0;
 String candidateSsid,candidatePassword,state="ready",attemptId;
 void* responses=(void*)1;
 Response delivered{};
 int xQueueSend(void*,const void* body,int){
  delivered=*static_cast<const Response*>(body);ackPublished=true;queuedAcks++;
  events.push_back("ack");return 1;
 }
'''
helper = extract('void startQueuedJoin(uint32_t now)') if 'void startQueuedJoin(uint32_t now)' in source else 'void startQueuedJoin(uint32_t){}\n'
suffix = r'''
}
void require(bool value,const char* message){if(!value){std::printf("FAIL: %s\n",message);std::exit(1);}}
void command(const char* body){nuno_pair::Request request{};request.serial=1;strlcpy(request.body,body,sizeof(request.body));nuno_pair::process(request);}
int main(){
 using namespace nuno_pair;
 const char* wifi="{\"op\":\"wifi\",\"request_id\":\"00000000-0000-4000-8000-000000000001\",\"ssid_b64\":\"TmV3IGhvbWU=\",\"pass_b64\":\"Y29ycmVjdC1wYXNzd29yZA==\"}";
 command(wifi);
 require(ackPublished&&queuedAcks==1,"accepted Wi-Fi did not queue ACK");
 require(WiFi.begins==0&&WiFi.disconnects==0,"radio changed before encrypted request ACK could be sent");
 require(trying&&joinQueued&&state=="connecting","accepted attempt not staged");
 require(closeAt==0,"old successful attempt timer can close a new join");
 JsonDocument ack;require(!deserializeJson(ack,delivered.body)&&ack["ok"]==true,"ACK protocol changed");
 nowMs=joinReadyAt;startQueuedJoin(nowMs);
 require(WiFi.begins==0,"radio changed while HTTPD callback is active");
 inCallback=false;nowMs=joinReadyAt-1;startQueuedJoin(nowMs);
 require(WiFi.begins==0,"ACK grace not respected");
 nowMs=joinReadyAt;startQueuedJoin(nowMs);
 require(WiFi.begins==1&&WiFi.disconnects==1&&!joinQueued,"queued join did not start once");
 require(connectAt==nowMs,"join timeout started before potentially blocking WiFi.begin returned");
 require(events.size()==3&&events[0]=="ack"&&events[1]=="disconnect"&&events[2]=="begin","ACK/radio ordering regression");
 const auto acceptedId=attemptId;
 command(wifi);startQueuedJoin(nowMs+1000);
 require(WiFi.begins==1&&attemptId==acceptedId,"lost ACK retry restarted radio or changed request ID");
 command("{\"op\":\"status\"}");
 JsonDocument status;require(!deserializeJson(status,delivered.body),"invalid status JSON");
 require(status["request_id"]==acceptedId&&status["state"]=="connecting"&&status["connected"]==false,"status cannot identify ongoing attempt");
 std::printf("PASS: actual WifiSetup process queues ACK before disconnect/begin\n");
 std::printf("PASS: callback/grace gate and real connectAt start preserve attempt timing\n");
 std::printf("PASS: duplicate request ID does not restart Wi-Fi; status preserves ID\n");
 std::printf("PASS: new attempt clears stale previous closeAt deadline\n");
}
'''
with tempfile.TemporaryDirectory() as directory:
    cpp=Path(directory)/'handoff.cpp';exe=Path(directory)/'handoff'
    cpp.write_text(prefix+extract('bool decodeWifi(')+helper+extract('void process(const Request& r)')+suffix)
    subprocess.run(['g++','-std=c++17','-Wall','-Wextra','-I',str(json_dir),str(cpp),'-lcrypto','-o',str(exe)],check=True)
    result=subprocess.run([str(exe)],capture_output=True,text=True)
    print(result.stdout,end='')
    if args.baseline:
        if result.returncode==0 or 'radio changed before encrypted request ACK' not in result.stdout:
            raise SystemExit('Baseline did not reproduce the expected ACK-order regression')
        print('PASS: original uploaded WifiSetup.h reproduces the exact ACK-order failure')
    elif result.returncode:
        raise SystemExit(result.returncode)
