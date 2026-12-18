"""Exercise actual startup policy and main loop with simulated display/network/I/O.
This host regression does not test radio, OLED hardware or sensor timing.
Unconfigured boot opens secure-payload SoftAP; OTA pauses normal interactions.
"""
from pathlib import Path
import subprocess,tempfile,sys,zipfile
root=Path(__file__).resolve().parents[1]
if len(sys.argv)>1:
 with zipfile.ZipFile(sys.argv[1]) as z:
  ino=z.read('VIMO_ESP32C3_v13/VIMO_ESP32C3/VIMO_ESP32C3.ino').decode()
  ble=z.read('VIMO_ESP32C3_v13/VIMO_ESP32C3/WifiSetup.h').decode()
else:
 ino=(root/'VIMO_ESP32C3/VIMO_ESP32C3.ino').read_text()
 ble=(root/'VIMO_ESP32C3/WifiSetup.h').read_text()
def function(text,name):
 start=text.index(name);brace=text.index('{',start);depth=1;i=brace+1
 while depth:
  depth+=(text[i]=='{')-(text[i]=='}');i+=1
 return text[start:i]+'\n'
prefix=r'''
#include <cassert>
#include <cstdint>
#include <cstdio>
#include <string>
struct String:std::string {using std::string::string;using std::string::operator=;bool isEmpty()const{return empty();}};
String staSsid,mood;
namespace nuno_pair {bool active=false,requested=false,stopping=false;}
struct {bool running=false;bool active()const{return running;}} focus;
bool buttonPowerOffPending=false,sleepPending=false,notificationIsMessage=false;
bool temporaryMood=false,calibrationPending=false,touchReady=false,touchStable=false,touchCandidate=false;
bool buttonOnlySleep=false,displayOk=true;
bool facePreviewActive=false,screenSleeping=false;
void setScreenSleeping(bool asleep){screenSleeping=asleep;}
struct IdleStub {unsigned stage()const{return 0;}} idleCompanion;
void tickIdleCompanion(uint32_t){}
uint32_t notificationDuration=0,notificationSince=0,moodUntil=0,calibrationAt=0,sleepRequestedAt=0;
uint32_t nowMs=0,tapCount=0;int touchRaw=0;
int focusTicks=0,touches=0,routines=0,frames=0,faceFrames=0,setupFrames=0,networkTicks=0,serverTicks=0;
constexpr int TOUCH_ACTIVE_LEVEL=1,SSD1306_DISPLAYOFF=0,LOW=0,BUTTON_PIN=3,WIFI_OFF=0;
bool otaActive=false;
bool childActive=false,childCapturing=false;int kidsTicks=0,soundTicks=0;
bool kidsActive(){return childActive;}
bool kidsCapturingInput(){return childActive||childCapturing;}
void kidsTick(uint32_t){++kidsTicks;}
bool otaBusy(){return otaActive;}
void otaTick(uint32_t){}
uint32_t millis(){return nowMs;}
bool timeReached(uint32_t now,uint32_t end){return int32_t(now-end)>=0;}
bool pollPairingGesture(uint32_t){return false;}bool pollPowerButton(uint32_t){return false;}
void soundTick(uint32_t){++soundTicks;}void tickPairing(uint32_t){}
void tickConnected(uint32_t){++networkTicks;}void updateFocus(uint32_t){++focusTicks;}
void pollTouch(uint32_t){++touches;}void pollRoutines(uint32_t){++routines;}
bool pairingActive();
void renderScreen(uint32_t){++frames;if(pairingActive())++setupFrames;else ++faceFrames;}
struct {void handleClient(){++serverTicks;}} server;
void vTaskDelay(int){}int pdMS_TO_TICKS(int n){return n;}
void calibrateTouch(){}void notifyScreen(const char*,const char*,uint32_t){}
bool armButtonWakeup(bool){return false;}
void preparePowerOff(){}
struct {void println(const char*){}void flush(){}} Serial;
void esp_deep_sleep_start(){assert(false);}
'''
actual=''.join(function(ble,n) for n in ['bool pairingActive()','void requestPairing()','void beginPairing()'])+function(ino,'void loop()')
suffix=r'''
void reset(){otaActive=false;nuno_pair::active=nuno_pair::requested=false;focus.running=false;
 childActive=childCapturing=false;kidsTicks=soundTicks=0;
 buttonPowerOffPending=sleepPending=false;touches=routines=frames=faceFrames=setupFrames=networkTicks=serverTicks=0;}
int main(){
 // An unconfigured boot opens SoftAP without requiring head/button input.
 reset();staSsid="";beginPairing();assert(pairingActive());
 for(unsigned i=0;i<100;++i){nowMs=i*20;loop();}
 assert(touches==0&&routines==0&&networkTicks==100&&serverTicks==100&&faceFrames==0&&setupFrames==100);
 // Once setup ends, the original face/input/routine loop resumes.
 nuno_pair::requested=nuno_pair::active=false;loop();
 assert(touches==1&&routines==1&&faceFrames==1);
 // A stored network must NOT open the setup AP on normal boot.
 reset();staSsid="Home";beginPairing();assert(!pairingActive());loop();
 assert(touches==1&&setupFrames==0&&faceFrames==1&&networkTicks==1);
 // Explicit requests and original focus/off/sleep guards are retained.
 reset();requestPairing();assert(pairingActive());loop();assert(touches==0&&setupFrames==1);
 reset();focus.running=true;requestPairing();assert(!pairingActive());
 reset();buttonPowerOffPending=true;requestPairing();assert(!pairingActive());
 reset();sleepPending=true;requestPairing();assert(!pairingActive());
 reset();staSsid="Home";screenSleeping=true;focusTicks=0;
 for(unsigned i=0;i<20;++i){nowMs+=20;loop();}
 assert(networkTicks==20&&serverTicks==20&&focusTicks==20&&touches==20);
 reset();staSsid="Home";otaActive=true;focusTicks=0;
 for(unsigned i=0;i<20;++i){nowMs+=20;loop();}
 assert(serverTicks==20&&frames==20&&networkTicks==0&&focusTicks==0&&touches==0&&routines==0);
 // KIDS survives reboot without exposing an AP, and services its own tick.
 reset();staSsid="";childActive=true;beginPairing();assert(!pairingActive());
 for(unsigned i=0;i<20;++i){nowMs+=20;loop();}
 assert(kidsTicks==20&&soundTicks==0&&routines==0&&serverTicks==20&&networkTicks==20);
 reset();childCapturing=true;requestPairing();assert(!pairingActive());
 puts("PASS: screen sleep keeps main loop/network/focus alive; setup only when unconfigured, private saved-network boot, normal UI resumes on close, explicit setup guards retained");
}
'''

with tempfile.TemporaryDirectory() as d:
 f=Path(d)/'startup.cpp';f.write_text(prefix+actual+suffix);exe=Path(d)/'startup'
 subprocess.run(['g++','-std=c++11','-Wall','-Wextra','-Werror',str(f),'-o',str(exe)],check=True)
 r=subprocess.run([str(exe)],capture_output=True,text=True)
 print(r.stdout+r.stderr,end='');sys.exit(0 if r.returncode==0 else 1)
