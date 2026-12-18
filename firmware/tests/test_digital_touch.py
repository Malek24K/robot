"""Compile the ACTUAL head-touch parser with simulated digital pins and time."""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parents[1]
s=(root/'VIMO_ESP32C3/VIMO_ESP32C3.ino').read_text()
def fn(name):
 a=s.index(name+'{');i=s.index('{',a)+1;level=1
 while level:level+=(s[i]=='{')-(s[i]=='}');i+=1
 return s[a:i]+'\n'
prefix=r'''
#include <cassert>
#include <cstdint>
#include <cstdio>
#include "Logic.h"
constexpr int HEAD_TOUCH_PIN=4;
constexpr unsigned TOUCH_DEBOUNCE_MS=65,HOLD_TO_SLEEP_MS=3000;
uint32_t clockMs=0,candidateSince=0,pressedSince=0,lastTouchPoll=0,tapCount=0;
uint16_t touchRaw=0;
bool touchReady=false,touchStable=false,touchCandidate=false,longPressUsed=false;
bool down=false,screenSleeping=false;
unsigned singles=0,switches=0,interactions=0;
bool childCapturing=false;unsigned kidsShort=0,kidsLong=0;
bool kidsCapturingInput(){return childCapturing;}
bool kidsInput(bool touch,bool held,uint32_t){if(!childCapturing)return false;assert(touch);if(held)++kidsLong;else ++kidsShort;return true;}
nuno::FocusTimer focus;
uint32_t millis(){return clockMs;}
int digitalRead(int pin){assert(pin==HEAD_TOUCH_PIN);return down?TOUCH_ACTIVE_LEVEL:1-TOUCH_ACTIVE_LEVEL;}
struct {template<class... T>void printf(const char*,T...){}} Serial;
void singleTap(){++singles;screenSleeping=false;}
void setScreenSleeping(bool asleep){screenSleeping=asleep;++switches;}
void headInteraction(uint32_t){++interactions;}
'''
suffix=r'''
void run(uint32_t ms,bool pressed){down=pressed;for(uint32_t n=0;n<ms;n+=20){clockMs+=20;pollTouch(clockMs);}}
void reset(bool held=false,uint32_t now=0){clockMs=now;down=held;singles=switches=interactions=0;
 childCapturing=false;kidsShort=kidsLong=0;
 screenSleeping=false;focus=nuno::FocusTimer{};calibrateTouch();}
void ready(){run(100,false);assert(touchReady);}
void suite(uint32_t origin){
 reset(false,origin);ready();run(160,true);run(200,false);assert(singles==1&&switches==0);
 run(160,true);run(200,false);assert(singles==2&&switches==0); // NOT a focus double-tap
 reset(false,origin);ready();run(20,true);run(20,false);run(20,true);run(500,false);assert(!singles&&!switches);
 reset(false,origin);ready();run(3400,true);assert(screenSleeping&&switches==1);
 run(5000,true);run(500,false);assert(singles==0&&switches==1);
 run(160,true);run(300,false);assert(singles==1&&!screenSleeping); // touch wakes
 reset(false,origin);ready();focus.start(60000,10000,clockMs);
 run(3400,true);run(300,false);assert(screenSleeping&&switches==1);
 assert(focus.active()&&!focus.paused); // focus does NOT block display-only sleep
 run(3400,true);run(300,false);assert(!screenSleeping&&switches==2&&singles==0);
 reset(true,origin);run(6000,true);assert(!touchReady&&!switches&&!singles);
 ready();run(160,true);run(300,false);assert(singles==1);
 reset(false,origin);ready();run(160,true);calibrateTouch();run(500,false);assert(!singles);
 // Release-edge classification when a busy loop did not sample the hold threshold.
 reset(false,origin);ready();run(100,true);clockMs+=3000;down=false;pollTouch(clockMs);
 run(100,false);assert(switches==1&&singles==0);
 // KIDS short/long touches are consumed by its input path, not normal faces/sleep.
 reset(false,origin);ready();childCapturing=true;run(160,true);run(200,false);
 assert(kidsShort==1&&kidsLong==0&&singles==0&&switches==0);
 reset(false,origin);ready();childCapturing=true;run(3400,true);run(300,false);
 assert(kidsShort==0&&kidsLong==1&&singles==0&&switches==0&&!screenSleeping);
}
int main(){suite(0);suite(UINT32_MAX-2000);puts("PASS: actual short-touch-per-contact, rapid taps, debounce, long screen toggle, focus preservation, held-boot suppression and rollover.");}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'touch.cpp';p.write_text(prefix+fn('void calibrateTouch()')+fn('void pollTouch(uint32_t now)')+suffix)
 for level in [0,1]:
  exe=Path(d)/'touch';subprocess.run(['g++','-std=c++11','-Wall','-Wextra','-Werror',f'-DTOUCH_ACTIVE_LEVEL={level}','-I',str(root/'VIMO_ESP32C3'),str(p),'-o',str(exe)],check=True)
  subprocess.run([str(exe)],check=True)
