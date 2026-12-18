"""Compile actual KIDS/Wi-Fi gesture and AP guards; simulated pins/time only."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
s = (root/'VIMO_ESP32C3/WifiSetup.h').read_text()
actual = s[s.index('void requestPairing('):s.index('void beginPairing(')]
actual += s[s.index('bool pollPairingGesture('):s.index('bool drawPairingScreen(')]
prefix = r'''
#include <cassert>
#include <cstdint>
#include <cstdio>
#define VIMO_KIDS_ENABLED 1
namespace nuno_pair {bool gesture=false,gestureDone=false,kidsCandidate=false,active=false,requested=false;uint32_t gestureAt=0;}
constexpr int BUTTON_PIN=3,HEAD_TOUCH_PIN=4,LOW=0,TOUCH_ACTIVE_LEVEL=1;
bool b=false,h=false,sleepPending=false,buttonPowerOffPending=false,facePreviewActive=false;
bool childActive=false,childCapturing=false;
int tapCount=0,kidsRequests=0,resets=0;
struct {bool running=false;bool active(){return running;}} focus;
int digitalRead(int pin){return pin==BUTTON_PIN?(b?0:1):(h?1:0);}
void calibrateTouch(){}
void setScreenSleeping(bool asleep){assert(!asleep);}
void headInteraction(uint32_t){}
struct {void reset(bool down,uint32_t,bool){assert(!down);++resets;}} powerButton;
bool kidsActive(){return childActive;}
bool kidsCapturingInput(){return childActive||childCapturing;}
void kidsRequestEntry(uint32_t){++kidsRequests;}
'''
suffix = r'''
void reset(){nuno_pair::gesture=nuno_pair::gestureDone=nuno_pair::active=false;
 nuno_pair::kidsCandidate=nuno_pair::requested=false;
 nuno_pair::gestureAt=0;b=h=sleepPending=buttonPowerOffPending=focus.running=false;
 childActive=childCapturing=facePreviewActive=false;kidsRequests=resets=0;}
bool at(uint32_t now,bool button,bool head){b=button;h=head;return pollPairingGesture(now);}
int main(){
 reset();assert(!at(0,true,false));assert(!at(10000,true,false));assert(!nuno_pair::requested&&kidsRequests==0);
 reset();assert(at(100,true,true));assert(at(6099,true,true));assert(!nuno_pair::gestureDone);
 assert(at(6100,true,true));assert(nuno_pair::gestureDone);assert(!nuno_pair::requested);
 assert(at(6200,false,true));assert(!nuno_pair::requested);assert(at(6300,false,false));assert(nuno_pair::requested&&kidsRequests==0);
 assert(!at(6400,false,false));
 // Three seconds followed by full release enters the parental path only.
 reset();at(100,true,true);at(3099,true,true);assert(!nuno_pair::kidsCandidate);
 at(3100,true,true);assert(nuno_pair::kidsCandidate&&!nuno_pair::gestureDone);
 at(3200,false,true);assert(kidsRequests==0&&!nuno_pair::requested);
 at(3300,false,false);assert(kidsRequests==1&&!nuno_pair::requested);
 reset();at(100,true,true);at(3099,false,false);assert(!nuno_pair::requested&&kidsRequests==0);
 // Partial release restarts the six-second continuous Wi-Fi hold.
 reset();at(100,true,true);at(5900,true,false);at(6000,true,true);at(6200,false,false);assert(!nuno_pair::requested);
 reset();at(100,true,true);at(3000,true,false);at(3100,true,true);at(9000,true,true);
 assert(nuno_pair::gestureDone);at(9100,false,false);assert(nuno_pair::requested);
 reset();focus.running=true;assert(!at(1,true,true));requestPairing();assert(!nuno_pair::requested);
 reset();sleepPending=true;assert(!at(1,true,true));requestPairing();assert(!nuno_pair::requested);
 reset();buttonPowerOffPending=true;assert(!at(1,true,true));requestPairing();assert(!nuno_pair::requested);
 reset();nuno_pair::active=true;at(10,true,true);at(6010,true,true);at(6100,false,false);assert(!nuno_pair::requested&&kidsRequests==0);
 // Active KIDS redirects either hold length to parent PIN, never an AP.
 reset();childActive=true;at(100,true,true);at(3100,true,true);at(3200,false,false);
 assert(kidsRequests==1&&!nuno_pair::requested);requestPairing();assert(!nuno_pair::requested);
 reset();childActive=true;at(100,true,true);at(6100,true,true);at(6200,false,false);
 assert(kidsRequests==1&&!nuno_pair::requested);
 // Physical enrollment and pending hash also block an ordinary AP request.
 reset();childCapturing=true;requestPairing();assert(!nuno_pair::requested);
 at(100,true,true);at(6100,true,true);at(6200,false,false);assert(!nuno_pair::requested);
 reset();at(0xfffffff0u,true,true);at(uint32_t(0xfffffff0u+6000u),true,true);at(6100,false,false);assert(nuno_pair::requested);
 reset();at(0xfffffff0u,true,true);at(uint32_t(0xfffffff0u+3000u),true,true);
 at(uint32_t(0xfffffff0u+3100u),false,false);assert(kidsRequests==1&&!nuno_pair::requested);
 puts("PASS: actual 3s KIDS / 6s Wi-Fi gesture, release gate, original focus/sleep/shutdown guards, active/enrollment KIDS AP block, millis wrap");
}
'''
with tempfile.TemporaryDirectory() as d:
 f=Path(d)/'gesture.cpp';f.write_text(prefix+actual+suffix)
 exe=Path(d)/'gesture';subprocess.run(['g++','-std=c++11','-Wall','-Wextra','-Werror',str(f),'-o',str(exe)],check=True)
 subprocess.run([str(exe)],check=True)
