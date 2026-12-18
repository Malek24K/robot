"""Compile actual setup teardown / LAN guard functions against host mocks.
No ESP SDK, RF, Android, or phone integration is covered by this test.
"""
from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parents[1]
def extract(text, signature):
    start=text.index(signature); b=text.index('{',start); i=b+1; depth=1
    while depth:
        depth+=(text[i]=='{')-(text[i]=='}'); i+=1
    return text[start:i]+'\n'
w=(root/'VIMO_ESP32C3/WifiSetup.h').read_text()
c=(root/'VIMO_ESP32C3/Connected.h').read_text()
pre=r'''
#include <cassert>
#include <cstdint>
#include <cstring>
#include <cstdio>
constexpr int LOW=0,WIFI_STA=1,WL_CONNECTED=3,BUTTON_PIN=3;
uint32_t millis(){return 8000;}int digitalRead(int){return 1;}
int httpStops=0,deletes=0,restores=0,queues=0,calibrations=0,power=0;
bool apEnabled=true;
struct {void println(const char*){}} Serial;
struct {int resets=0;void reset(bool,uint32_t,bool){resets++;}} powerButton;
struct {int modeVal=0,statusVal=WL_CONNECTED;bool autoReconnect=false;
 void scanDelete(){}void softAPdisconnect(bool){assert(apEnabled);}
 void mode(int v){modeVal=v;}void setAutoReconnect(bool v){autoReconnect=v;}
 int status(){return statusVal;}int localIP(){return 20;}int softAPIP(){return 1;}
} WiFi;
struct Client{int address=20;int localIP(){return address;}};
struct {Client c;Client client(){return c;}} server;
void protocomm_httpd_stop(void*){httpStops++;}
void protocomm_unset_security(void*,const char*){}
void protocomm_remove_endpoint(void*,const char*){}
void protocomm_delete(void*){deletes++;}
void calibrateTouch(){calibrations++;}void applyRadioPower(){power++;}
void xQueueReset(void*){queues++;}
namespace nuno_pair {
 bool active=true,requested=false,stopping=false,inCallback=false,trying=false,scanStarted=true,transportStarted=true;
 uint32_t closeAt=20;char pin[9]="12345678";
 void *pc=(void*)1,*requests=(void*)2,*responses=(void*)3;
 void restore(){restores++;trying=false;}
'''
post=r'''
int main(){
 using namespace nuno_pair;
 // Open setup cannot access normal APIs, including by addressing the STA IP.
 assert(!isHomeRequest());server.c.address=1;assert(!isHomeRequest());server.c.address=20;
 trying=true;inCallback=true;stop();
 assert(stopping&&!active&&pc&&httpStops==0&&apEnabled);
 assert(pairingActive()&&!isHomeRequest());
 inCallback=false;stop();
 assert(!stopping&&!active&&!requested&&!pc&&!apEnabled);
 assert(!pairingActive()&&httpStops==1&&deletes==1&&restores==1);
 assert(pin[0]==0&&closeAt==0&&queues==2&&WiFi.autoReconnect&&WiFi.modeVal==WIFI_STA);
 assert(isHomeRequest());
 WiFi.statusVal=0;assert(!isHomeRequest());WiFi.statusVal=WL_CONNECTED;
 server.c.address=1;assert(!isHomeRequest());server.c.address=20;
 requested=true;assert(!isHomeRequest());requested=false;
 // Startup failure teardown with no running HTTPD is also fully cleared.
 active=false;stopping=false;pc=(void*)1;transportStarted=false;apEnabled=true;
 stop();assert(!stopping&&!pairingActive()&&!apEnabled&&deletes==2&&httpStops==1);
 puts("PASS: setup blocks ordinary LAN/AP APIs and callbacks cannot extend the setup window");
 puts("PASS: deferred teardown clears stopping state, closes AP, restores old network, erases PIN");
 puts("PASS: home API becomes available only after complete teardown and active STA connection");
 puts("PASS: partial-startup failure cleans up without stopping an unstarted HTTPD");
}
'''
text=pre+extract(w,'void stop()')+'}\n'+extract(w,'bool pairingActive()')+extract(c,'bool isHomeRequest()')+post
with tempfile.TemporaryDirectory() as d:
    cpp=Path(d)/'test.cpp'; exe=Path(d)/'test';cpp.write_text(text)
    subprocess.run(['g++','-std=c++17','-Wall','-Wextra',str(cpp),'-o',str(exe)],check=True)
    subprocess.run([str(exe)],check=True)
