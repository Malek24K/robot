"""Run the real tickPairing() with simulated time and SoftAP/Wi-Fi operations.
No radio/phone hardware is simulated or validated.
Optional: --baseline /path/to/old/WifiSetup.h proves the stale-time regressions.
"""
from pathlib import Path
import subprocess
import tempfile
import sys

root = Path(__file__).resolve().parents[1]
source = (root / 'VIMO_ESP32C3/WifiSetup.h').read_text()
baseline = len(sys.argv) == 3 and sys.argv[1] == '--baseline'
if baseline:
    source = Path(sys.argv[2]).read_text()

def function(text, name):
    start = text.index(name)
    brace = text.index('{', start)
    depth, i = 1, brace + 1
    while depth:
        depth += (text[i] == '{') - (text[i] == '}')
        i += 1
    return text[start:i] + '\n'

prefix = r'''
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
struct String:std::string {
 using std::string::string;using std::string::operator=;
 String(const std::string& s):std::string(s){}
 bool isEmpty()const{return empty();}
};
uint32_t nowMs=0,startDelay=0,processDelay=0;
bool cloudInFlight=false,failStart=false,pendingWifi=false,allowSave=true;
int startCalls=0,stopCalls=0,restoreCalls=0,errorScreens=0;
uint32_t staSince=0,disconnectedSince=0;
String staSsid,staPassword,hardwareId="abcdef";
struct {void printf(const char*,...){}} Serial;
uint32_t millis(){return nowMs;}
constexpr int pdTRUE=1,WL_CONNECTED=3;
namespace nuno_pair {
 constexpr uint32_t WindowMs=300000,ConnectMs=30000;
 struct Request {uint32_t serial;char body[384];};
 void* requests=nullptr;
 bool requested=false,active=false,trying=false,stopping=false,joinQueued=false;
 void startQueuedJoin(uint32_t){}
 uint32_t opened=0,connectAt=0,closeAt=0;
 String candidateSsid,candidatePassword,state="ready",mdnsIp;
 bool start(){++startCalls;nowMs+=startDelay;if(failStart)return false;
  active=true;requested=false;opened=millis();state="ready";closeAt=0;return true;}
 void stop(){++stopCalls;active=requested=false;closeAt=0;}
 void restore(){++restoreCalls;trying=false;candidateSsid=candidatePassword="";}
 void process(const Request&){nowMs+=processDelay;trying=true;connectAt=millis();
  candidateSsid="Home";candidatePassword="test-only";state="connecting";}
}
int xQueueReceive(void*,void*,int){if(pendingWifi){pendingWifi=false;return pdTRUE;}return 0;}
void notifyScreen(const char*,const String&,unsigned){++errorScreens;}
bool saveNetwork13(const String&,const String&){return allowSave;}
struct Ip {String toString(){return String("192.168.1.20");}};
struct {int connection=0;String ssid="Home";int status(){return connection;}
 String SSID(){return ssid;}Ip localIP(){return {};}} WiFi;
struct {void end(){}bool begin(const char*){return true;}
 void addService(const char*,const char*,int){}
 void addServiceTxt(const char*,const char*,const char*,const char*){}} MDNS;
void require(bool ok,const char* message){if(!ok){std::printf("FAIL: %s\n",message);std::exit(1);}}
void reset(){nowMs=1000;startDelay=processDelay=0;cloudInFlight=failStart=pendingWifi=false;
 allowSave=true;startCalls=stopCalls=restoreCalls=errorScreens=0;staSince=disconnectedSince=0;
 WiFi.connection=0;WiFi.ssid="Home";staSsid=staPassword="";
 using namespace nuno_pair;requested=active=trying=stopping=false;opened=connectAt=closeAt=0;
 candidateSsid=candidatePassword=mdnsIp="";state="ready";}
'''
suffix = r'''
void startupRegression(){
 reset();nuno_pair::requested=true;startDelay=800;tickPairing(nowMs);
 require(nuno_pair::active&&stopCalls==0,"SoftAP closed in the same tick that started it (stale now < opened)");
 require(nuno_pair::opened==1800,"unexpected opened timestamp");
 puts("PASS: delayed SoftAP start remains active, no unsigned timeout underflow");
}
void wifiRegression(){
 reset();nuno_pair::active=true;nuno_pair::opened=nowMs;
 pendingWifi=true;processDelay=12;tickPairing(nowMs);
 require(nuno_pair::trying&&restoreCalls==0,"Wi-Fi attempt failed immediately (stale now < connectAt)");
 require(nuno_pair::state=="connecting","Wi-Fi state changed before the real timeout");
 puts("PASS: Wi-Fi command gets its full timeout after the request is processed");
}
int main(int argc,char** argv){
 if(argc>1&&std::string(argv[1])=="startup"){startupRegression();return 0;}
 if(argc>1&&std::string(argv[1])=="wifi"){wifiRegression();return 0;}
 startupRegression();wifiRegression();
 // Five-minute deadline, not time since the stale caller snapshot.
 reset();nuno_pair::requested=true;startDelay=750;tickPairing(nowMs);
 nowMs=nuno_pair::opened+nuno_pair::WindowMs-1;tickPairing(nowMs);
 require(nuno_pair::active&&stopCalls==0,"setup window ended early");
 ++nowMs;tickPairing(nowMs);require(!nuno_pair::active&&stopCalls==1,"setup deadline not enforced");
 puts("PASS: five-minute window expires at the correct boundary");
 // millis() rollover during SoftAP startup and later during the pairing window.
 reset();nowMs=0xffffff00u;nuno_pair::requested=true;startDelay=900;tickPairing(nowMs);
 require(nuno_pair::active&&stopCalls==0,"SoftAP startup failed across millis rollover");
 nowMs=nuno_pair::opened+nuno_pair::WindowMs;tickPairing(nowMs);
 require(stopCalls==1,"rollover timeout missing");
 reset();nowMs=0xffff0000u;nuno_pair::requested=true;tickPairing(nowMs);
 nowMs=nuno_pair::opened+nuno_pair::WindowMs-1;tickPairing(nowMs);require(nuno_pair::active,"window rollover ended early");
 ++nowMs;tickPairing(nowMs);require(!nuno_pair::active,"window rollover ended late");
 puts("PASS: startup and pairing-window timers remain correct across millis rollover");
 // Full 30-second Wi-Fi deadline, including rollover.
 for(auto at:{uint32_t(1000),uint32_t(0xfffffff0u)}){
  reset();nowMs=at;nuno_pair::active=true;nuno_pair::opened=nowMs;
  pendingWifi=true;processDelay=40;tickPairing(nowMs);
  nowMs=nuno_pair::connectAt+nuno_pair::ConnectMs-1;tickPairing(nowMs);
  require(nuno_pair::trying&&restoreCalls==0,"Wi-Fi timed out early");
  ++nowMs;tickPairing(nowMs);
  require(!nuno_pair::trying&&restoreCalls==1&&nuno_pair::state=="wifi_failed","Wi-Fi timeout missing");
 }
 puts("PASS: Wi-Fi timeout boundary and rollover");
 reset();cloudInFlight=true;nuno_pair::requested=true;tickPairing(nowMs);
 require(startCalls==0&&nuno_pair::requested,"cloud job guard bypassed");
 cloudInFlight=false;tickPairing(nowMs);require(nuno_pair::active,"deferred startup never started");
 reset();failStart=true;nuno_pair::requested=true;tickPairing(nowMs);
 require(!nuno_pair::requested&&!nuno_pair::active&&errorScreens==1,"start failure handling");
 tickPairing(nowMs);require(startCalls==1,"start failure retried without request");
 puts("PASS: cloud deferral and startup failure handling preserved");
 // Finish/cancel closeAt and successful network commit still work.
 reset();nuno_pair::active=true;nuno_pair::opened=nowMs;nuno_pair::closeAt=nowMs+2000;
 nowMs+=1999;tickPairing(nowMs);require(nuno_pair::active,"finish deadline ended early");
 ++nowMs;tickPairing(nowMs);require(!nuno_pair::active,"finish deadline failed");
 reset();nuno_pair::active=true;nuno_pair::opened=nowMs;pendingWifi=true;tickPairing(nowMs);
 WiFi.connection=WL_CONNECTED;tickPairing(nowMs);
 require(nuno_pair::state=="connected"&&!nuno_pair::trying&&staSsid=="Home","network commit regression");
 require(nuno_pair::closeAt==nowMs+60000,"missing successful-connect grace period");
 nowMs+=59999;tickPairing(nowMs);require(nuno_pair::active,"post-success AP closed early");
 ++nowMs;tickPairing(nowMs);require(!nuno_pair::active,"post-success AP grace not enforced");
 reset();staSsid="Old";staPassword="old-pass";nuno_pair::active=true;nuno_pair::opened=nowMs;pendingWifi=true;tickPairing(nowMs);
 WiFi.connection=WL_CONNECTED;allowSave=false;tickPairing(nowMs);
 require(staSsid=="Old"&&staPassword=="old-pass"&&restoreCalls==1&&nuno_pair::state=="storage_failed","storage failure overwrote old credentials");
 puts("PASS: finish deadline, successful-connect grace, and storage-failure rollback");
}
'''
with tempfile.TemporaryDirectory() as d:
    cpp=Path(d)/'wifi_timing.cpp';exe=Path(d)/'wifi_timing'
    cpp.write_text(prefix+function(source,'void tickPairing(uint32_t now)')+suffix)
    subprocess.run(['g++','-std=c++11','-Wall','-Wextra','-Werror',str(cpp),'-o',str(exe)],check=True)
    if baseline:
        for case in ['startup','wifi']:
            r=subprocess.run([str(exe),case],capture_output=True,text=True)
            print(f'BASELINE {case}: '+r.stdout.strip())
            if r.returncode==0:raise SystemExit('Expected baseline to reproduce the regression')
        print('PASS: both timing bugs reproduced in the original firmware using actual tickPairing().')
    else:
        subprocess.run([str(exe)],check=True)
