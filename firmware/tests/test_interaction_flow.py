"""Compile actual UI/power-state/sound wrappers together with the real pure logic.
Only Arduino I/O, prefs and clock are mocked; this is NOT an ESP32 SDK build.
"""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parents[1]
s=(root/'VIMO_ESP32C3/VIMO_ESP32C3.ino').read_text(); c=(root/'VIMO_ESP32C3/Connected.h').read_text()
def fn(text,name):
 a=text.index(name+'{');i=text.index('{',a)+1;depth=1
 while depth:depth+=(text[i]=='{')-(text[i]=='}');i+=1
 return text[a:i]+'\n'
prefix=r'''
#include <cassert>
#include <cstdint>
#include <cstdio>
#include <string>
#include "Config.h"
#include "ButtonControls.h"
#include "Logic.h"
#include "Companion.h"
#include "Buzzer.h"
#include "FaceAnimator.h"
#include "Inbox.h"
using String=std::string;
uint32_t clockMs=0,lastDisplay=0,lastInteraction=0,facePreviewUntil=0,moodUntil=0;
uint32_t notificationDuration=0;unsigned touchCount=0,coupleCount=0,persistCount=0;
uint16_t currentHz=0,outputHz=0;int outputLevel=0,screenCommand=0;
constexpr int HIGH=1,LOW=0,OUTPUT=1,SSD1306_DISPLAYON=0xaf,SSD1306_DISPLAYOFF=0xae;
bool displayOk=true,screenSleeping=false,sleepPending=false,buttonPowerOffPending=false;
bool facePreviewActive=false,temporaryMood=false,pairing=false,touchStable=false;
bool soundEnabled=true,buzzerActive=false,buzzerAttached=false,prefsOk=false;
bool notificationHasBitmap=false,messageUnread=false,cloudShowing=false,notificationIsMessage=false;
uint8_t messageBitmap[672]={};
String mood="neutral",lastMessage,inboxCloudId,lastShown,pendingAck,shownId;
nuno_button::Screens buttonScreens;nuno::FocusTimer focus;
vimo::IdleCompanion idleCompanion;vimo::Inbox inboxMessage;
nuno_face::Animator faceAnimator;nuno_sound::Sequencer soundSequence;
uint32_t millis(){return clockMs;}
uint32_t esp_random(){static uint32_t seed=1;seed=seed*1664525+1013904223;return seed;}
struct {void ssd1306_command(int command){screenCommand=command;}} oled;
struct {bool getBool(const char*,bool fallback){return fallback;}} prefs;
void pinMode(int pin,int mode){assert(pin==BUZZER_PIN&&mode==OUTPUT);}
void digitalWrite(int pin,int level){assert(pin==BUZZER_PIN);outputLevel=level;}
void ledcWriteTone(int,uint16_t hz){outputHz=hz;}
bool ledcAttach(int,uint16_t,int){return true;}
double ledcSetup(int,uint16_t,int){return 1;}
void ledcAttachPin(int,int){}
bool pairingActive(){return pairing;}
void setTemporaryMood(const char* m,uint32_t duration){mood=m;temporaryMood=true;moodUntil=clockMs+duration;}
void queueCoupleTouch(){++coupleCount;}
void soundOff();void stopIdleSound();bool soundIsBusy();void soundPlay(nuno_sound::Pattern);
void persistDelivery(){++persistCount;}
'''
names_c=['void soundWrite(uint16_t hz)','void soundBegin()','void soundPlay(nuno_sound::Pattern p)',
         'bool soundIsBusy()','void stopIdleSound()','void soundTick(uint32_t now)','void soundOff()']
names_s=['void setScreenSleeping(bool asleep)','void headInteraction(uint32_t now)',
         'void beginTouchReaction(uint32_t now)','void singleTap()','void requestSleep()',
         'void tickIdleCompanion(uint32_t now)','void saveLocalInbox()']
actual=''.join(fn(c,n) for n in names_c)+''.join(fn(s,n) for n in names_s)
suffix=r'''
void reset(uint32_t now=0){
 clockMs=now;notificationDuration=0;touchCount=coupleCount=0;
 displayOk=true;screenSleeping=sleepPending=buttonPowerOffPending=facePreviewActive=temporaryMood=pairing=touchStable=false;
 mood="neutral";focus=nuno::FocusTimer{};buttonScreens=nuno_button::Screens{};
 soundSequence=nuno_sound::Sequencer{};soundEnabled=true;buzzerActive=false;soundBegin();
 idleCompanion.touch(now);
}
int main(){
 reset();clockMs=1800000;tickIdleCompanion(clockMs);
 assert(idleCompanion.stage()==1&&mood=="sleepy"&&facePreviewActive);
 soundTick(clockMs);assert(outputHz>0);
 clockMs+=1999;soundTick(clockMs);assert(soundIsBusy());
 clockMs+=1;soundTick(clockMs);assert(!soundIsBusy()&&outputHz==0);
 clockMs=5400000;tickIdleCompanion(clockMs);assert(idleCompanion.stage()==2&&mood=="sad");
 clockMs+=5000;soundTick(clockMs);assert(outputHz==0&&!soundIsBusy());
 // A head touch interrupts an idle tone and resets the absence timer.
 reset();clockMs=1800000;tickIdleCompanion(clockMs);clockMs+=100;singleTap();
 assert(touchCount==1&&idleCompanion.stage()==0&&buttonScreens.current(false,false)==nuno_button::View::Face);
 assert(soundSequence.pattern()==nuno_sound::Pattern::Touch);
 // Every short touch reacts without changing focus or reading/dismissing inbox.
 reset();focus.start(60000,10000,0);notificationDuration=10000;messageUnread=true;
 for(unsigned i=0;i<50;++i){const String previous=mood;clockMs+=500;singleTap();
  assert(mood!=previous&&focus.active()&&!focus.paused&&notificationDuration==10000&&messageUnread);}
 assert(coupleCount==0); // Couple touches do not disturb focus sessions.
 requestSleep();assert(screenSleeping&&focus.active()&&notificationDuration==10000);
 assert(screenCommand==SSD1306_DISPLAYOFF);
 // Sleep is not an inactivity alarm; explicit screen-off is respected.
 reset();requestSleep();clockMs=6000000;tickIdleCompanion(clockMs);
 assert(idleCompanion.stage()==0&&!soundIsBusy()&&screenSleeping);
 singleTap();assert(!screenSleeping&&idleCompanion.stage()==0);
 // Timer sound cannot be pre-empted by head-touch sound.
 reset();soundPlay(nuno_sound::Pattern::Timer);singleTap();assert(soundSequence.pattern()==nuno_sound::Pattern::Timer);
 // Silent mode still draws idle faces; an old muted tone cannot stay busy forever.
 reset();soundEnabled=false;clockMs=1800000;tickIdleCompanion(clockMs);
 assert(idleCompanion.stage()==1&&facePreviewActive&&!soundIsBusy());
 // Local frame cache survives a subsequent routine using the notification buffer.
 reset();notificationHasBitmap=true;memset(messageBitmap,0x5a,sizeof(messageBitmap));saveLocalInbox();
 memset(messageBitmap,0,sizeof(messageBitmap));assert(inboxMessage.frame()[0]==0x5a);
 // A stale loop timestamp is harmless in the pure absence scheduler.
 reset(100);tickIdleCompanion(99);assert(idleCompanion.stage()==0);
 // Active buzzer follows note/rest gates, never PWM melody frequencies.
 reset();buzzerActive=true;soundPlay(nuno_sound::Pattern::Notice);soundTick(0);assert(outputLevel==HIGH);
 soundTick(180);assert(outputLevel==LOW);soundOff();assert(outputLevel==LOW);
 puts("PASS: real interaction/sound wrappers: absence durations, random touch, focus/unread preservation, OLED-only sleep, mute, cache isolation, active/passive drive.");
}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'interaction.cpp';p.write_text(prefix+actual+suffix)
 for core in [2,3]:
  exe=Path(d)/'interaction';subprocess.run(['g++','-std=c++11','-Wall','-Wextra',f'-DESP_ARDUINO_VERSION_MAJOR={core}','-I',str(root/'VIMO_ESP32C3'),str(p),'-o',str(exe)],check=True)
  subprocess.run([str(exe)],check=True)
