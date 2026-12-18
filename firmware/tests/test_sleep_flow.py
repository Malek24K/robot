"""Actual power-off, optional gate and wake qualification functions on mock GPIO.
No ESP32 SDK or real leakage/current measurement is performed by this test.
"""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parents[1]
s=(root/'VIMO_ESP32C3/VIMO_ESP32C3.ino').read_text()
c=(root/'VIMO_ESP32C3/Connected.h').read_text()
def fn(text,name):
 a=text.index(name+'{');i=text.index('{',a)+1;depth=1
 while depth:depth+=(text[i]=='{')-(text[i]=='}');i+=1
 return text[a:i]+'\n'
assert s.index('  bootPeripheralsOff();')<s.index('  qualifyButtonWakeup();')<s.index('  enablePeripherals();')<s.index('  Serial.begin(115200);')
# Header macros exercise both the existing wiring and optional GPIO0 load switch.
prefix=r'''
#include <cassert>
#include <cstdint>
#include <cstdio>
#include <initializer_list>
#include "Config.h"
#include "ButtonControls.h"
#include "Logic.h"
#include "Inbox.h"
constexpr int LOW=0,HIGH=1,INPUT_PULLUP=2,INPUT=3,OUTPUT=4,WIFI_OFF=0;
constexpr int SSD1306_DISPLAYOFF=0xae,SSD1306_DISPLAYON=0xaf;
constexpr int GPIO_MODE_INPUT=1,GPIO_MODE_OUTPUT=2,GPIO_FLOATING=0;
constexpr int ESP_OK=0,ESP_SLEEP_WAKEUP_ALL=0,ESP_SLEEP_WAKEUP_GPIO=7;
constexpr int ESP_GPIO_WAKEUP_GPIO_LOW=0;
using gpio_num_t=int;constexpr int BUTTON_PIN=POWER_BUTTON_PIN;
constexpr uint64_t BUTTON_WAKE_MASK=1ULL<<POWER_BUTTON_PIN;
uint32_t clockMs=0,releaseAt=0;bool rawDown=false,scheduled=false,armFail=false;
int cause=0,screenCommand=0,notices=0,cutCalls=0;
bool wakeEnabled=false,headEnabled=false,wifiOff=false,soundStopped=false;
int levels[22]={},pinModes[22]={};bool held[22]={};
bool displayOk=true,i2cStarted=false,screenSleeping=false,facePreviewActive=false;
bool sleepPending=false,buttonPowerOffPending=false,buttonOnlySleep=false;
bool screenWasSleepingBeforePowerOff=false,buzzerAttached=false;
bool childCapturing=false;unsigned kidsButtons=0,kidsSaves=0;
bool kidsInput(bool touch,bool held,uint32_t){assert(!touch&&!held);if(!childCapturing)return false;++kidsButtons;return true;}
void kidsSaveBeforeSleep(){++kidsSaves;}
uint32_t lastDisplay=0,notificationDuration=0,lastInteraction=0;
nuno_button::Button powerButton;nuno_button::Screens buttonScreens;
nuno::FocusTimer focus;vimo::Inbox inboxMessage;
struct Sleeping{};
uint32_t millis(){return clockMs;}
void delay(uint32_t n){clockMs+=n;assert(clockMs<20000);}
int digitalRead(int pin){assert(pin==BUTTON_PIN);return (scheduled?clockMs<releaseAt:rawDown)?LOW:HIGH;}
void pinMode(int pin,int mode){assert(pin>=0&&pin<22);pinModes[pin]=mode;}
void digitalWrite(int pin,int level){assert(pin>=0&&pin<22);levels[pin]=level;}
int gpio_set_level(int pin,int level){digitalWrite(pin,level);return ESP_OK;}
int gpio_set_direction(int pin,int mode){assert(pin>=0&&pin<22);pinModes[pin]=mode;return ESP_OK;}
int gpio_set_pull_mode(int pin,int mode){assert(pin>=0&&pin<22&&mode==GPIO_FLOATING);return ESP_OK;}
int gpio_hold_en(int pin){assert(pin>=0&&pin<22);held[pin]=true;return ESP_OK;}
int gpio_hold_dis(int pin){assert(pin>=0&&pin<22);held[pin]=false;return ESP_OK;}
void gpio_deep_sleep_hold_en(){}void gpio_deep_sleep_hold_dis(){}
int esp_sleep_get_wakeup_cause(){return cause;}
void esp_sleep_disable_wakeup_source(int){}
int gpio_deep_sleep_wakeup_disable(int pin){if(pin==BUTTON_PIN)wakeEnabled=false;else{assert(pin==HEAD_TOUCH_PIN);headEnabled=false;}return ESP_OK;}
int esp_deep_sleep_enable_gpio_wakeup(uint64_t mask,int mode){assert(mask==BUTTON_WAKE_MASK&&mode==ESP_GPIO_WAKEUP_GPIO_LOW);wakeEnabled=!armFail;return armFail?1:ESP_OK;}
[[noreturn]]void esp_deep_sleep_start(){throw Sleeping{};}
void ledcDetachPin(int pin){assert(pin==BUZZER_PIN);}
struct {void ssd1306_command(int command){screenCommand=command;}} oled;
struct {void end(){++cutCalls;}} Wire;
struct {void softAPdisconnect(bool){}void mode(int mode){assert(mode==WIFI_OFF);wifiOff=true;}} WiFi;
struct {void println(const char*){}void flush(){}} Serial;
void soundOff(){soundStopped=true;}
void notifyScreen(const char*,const char*,uint32_t){++notices;}
void preparePowerOff();
'''
actual=fn(s,'void setScreenSleeping(bool asleep)')+'\n'+s[s.index('void bootPeripheralsOff(){'):s.index('void renderScreen(uint32_t now){')]+fn(c,'void preparePowerOff()')
suffix=r'''
void reset(){
 clockMs=releaseAt=0;rawDown=scheduled=armFail=false;cause=screenCommand=notices=cutCalls=0;
 wakeEnabled=headEnabled=wifiOff=soundStopped=false;
 screenSleeping=facePreviewActive=sleepPending=buttonPowerOffPending=buttonOnlySleep=false;
 screenWasSleepingBeforePowerOff=buzzerAttached=i2cStarted=false;
 childCapturing=false;kidsButtons=kidsSaves=0;
 for(unsigned i=0;i<22;++i){levels[i]=0;pinModes[i]=0;held[i]=false;}
 notificationDuration=lastInteraction=0;focus=nuno::FocusTimer{};
 powerButton.reset(false,0);buttonScreens=nuno_button::Screens{};
}
bool at(uint32_t now,bool down){clockMs=now;rawDown=down;return pollPowerButton(now);}
int main(){
 reset();cause=ESP_SLEEP_WAKEUP_GPIO;scheduled=true;releaseAt=200;buttonOnlySleep=true;
 bootPeripheralsOff();bool slept=false;try{qualifyButtonWakeup();}catch(const Sleeping&){slept=true;}
 assert(slept&&clockMs==230&&wakeEnabled&&!headEnabled&&!wifiOff&&screenCommand==0);
 if(PERIPHERAL_POWER_PIN>=0)assert(levels[PERIPHERAL_POWER_PIN]==LOW&&held[PERIPHERAL_POWER_PIN]);
 assert(soundStopped&&held[BUZZER_PIN]&&levels[BUZZER_PIN]==LOW);
 reset();cause=ESP_SLEEP_WAKEUP_GPIO;buttonOnlySleep=true;
 slept=false;try{qualifyButtonWakeup();}catch(const Sleeping&){slept=true;}assert(slept&&clockMs==30);
 reset();cause=ESP_SLEEP_WAKEUP_GPIO;scheduled=true;releaseAt=10000;
 bootPeripheralsOff();qualifyButtonWakeup();assert(clockMs==2000);
 if(PERIPHERAL_POWER_PIN>=0)assert(levels[PERIPHERAL_POWER_PIN]==LOW);
 enablePeripherals();if(PERIPHERAL_POWER_PIN>=0)assert(levels[PERIPHERAL_POWER_PIN]==HIGH);
 scheduled=false;assert(!at(8000,true));at(8100,false);at(8130,false);assert(!buttonPowerOffPending);
 // Sleep of the OLED alone leaves focus, radio and sound untouched.
 reset();focus.start(60000,10000,0);setScreenSleeping(true);
 assert(screenSleeping&&screenCommand==SSD1306_DISPLAYOFF&&!soundStopped&&!wifiOff&&focus.active());
 assert(cutCalls==0);setScreenSleeping(false);assert(screenCommand==SSD1306_DISPLAYON);
 // Power long-press ends in button-only deep standby after a stable release.
 reset();i2cStarted=true;focus.start(60000,10000,0);
 at(100,true);at(130,true);assert(at(2100,true));assert(screenSleeping&&soundStopped&&!wifiOff&&kidsSaves==1);
 at(2200,false);slept=false;try{at(2230,false);}catch(const Sleeping&){slept=true;}
 assert(slept&&buttonOnlySleep&&wifiOff&&wakeEnabled&&!headEnabled&&cutCalls==1);
 assert(held[OLED_SDA]&&held[OLED_SCL]&&held[HEAD_TOUCH_PIN]&&held[BUZZER_PIN]);
 if(PERIPHERAL_POWER_PIN>=0)assert(levels[PERIPHERAL_POWER_PIN]==LOW&&held[PERIPHERAL_POWER_PIN]);
 reset();armFail=true;at(100,true);at(130,true);at(2100,true);at(2200,false);assert(!at(2230,false));
 assert(!wifiOff&&!screenSleeping&&notices==1&&screenCommand==SSD1306_DISPLAYON);
 // Waking the dark screen with a short button press does not skip a page.
 reset();buttonScreens.showInbox();setScreenSleeping(true);at(100,true);at(130,true);at(200,false);at(230,false);
 assert(!screenSleeping&&buttonScreens.current(false,false)==nuno_button::View::Inbox);
 // A short button press is consumed by KIDS without navigating the normal page.
 reset();childCapturing=true;buttonScreens.showInbox();at(100,true);at(130,true);at(200,false);at(230,false);
 assert(kidsButtons==1&&buttonScreens.current(false,false)==nuno_button::View::Inbox&&kidsSaves==0);
 printf("PASS: actual GPIO lifecycle, long-wake gate, rejected pulses, held-wake consumption, screen-only sleep, button-only standby; gate=%d.\n",PERIPHERAL_POWER_PIN);
}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'power.cpp';p.write_text(prefix+actual+suffix)
 for gate in [-1,0]:
  exe=Path(d)/'power';subprocess.run(['g++','-std=c++11','-Wall','-Wextra','-Werror',f'-DVIMO_PERIPHERAL_POWER_PIN={gate}','-I',str(root/'VIMO_ESP32C3'),str(p),'-o',str(exe)],check=True)
  subprocess.run([str(exe)],check=True)
