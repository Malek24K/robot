#pragma once
// VIMO setup v1: Espressif protocomm Security 1, never Security 0.
// HTTPD callbacks exchange bounded messages with loop(); only loop() owns Wi-Fi/NVS/UI.
#include <esp_err.h>
#include <protocomm.h>
#include <protocomm_httpd.h>
#include <atomic>
#include <protocomm_security1.h>
#include <ESPmDNS.h>
#include <mbedtls/md.h>

namespace nuno_pair {
constexpr uint32_t WindowMs=300000, ConnectMs=30000, JoinAckGraceMs=250;
struct Request {uint32_t serial;char body[384];};
struct Response {uint32_t serial;char body[480];};
protocomm_t* pc=nullptr;
QueueHandle_t requests=nullptr,responses=nullptr;
std::atomic<bool> inCallback{false},active{false};
bool requested=false,trying=false,scanStarted=false,stopping=false,joinQueued=false;
bool gesture=false,gestureDone=false,kidsCandidate=false;
uint32_t opened=0,closeAt=0,connectAt=0,gestureAt=0,serial=0,joinReadyAt=0;
char pin[9]={};
String candidateSsid,candidatePassword,state="ready",mdnsIp;
String attemptId;
bool transportStarted=false;

esp_err_t handle(uint32_t,const uint8_t* input,ssize_t size,uint8_t** output,ssize_t* outputSize,void*){
 if(!active||size<=0||size>=384||!requests||!responses)return ESP_ERR_INVALID_ARG;
 inCallback=true;Request r{};r.serial=++serial;memcpy(r.body,input,size);
 Response answer{};while(xQueueReceive(responses,&answer,0)==pdTRUE){}
 if(xQueueSend(requests,&r,0)!=pdTRUE){inCallback=false;return ESP_FAIL;}
 const TickType_t start=xTaskGetTickCount();bool found=false;
 while(xTaskGetTickCount()-start<pdMS_TO_TICKS(4000)){
  if(xQueueReceive(responses,&answer,pdMS_TO_TICKS(100))==pdTRUE&&answer.serial==r.serial){found=true;break;}
 }
 memset(&r,0,sizeof(r));
 if(!found){inCallback=false;return ESP_ERR_TIMEOUT;}
 *outputSize=strlen(answer.body);*output=(uint8_t*)malloc(*outputSize);
 if(*output)memcpy(*output,answer.body,*outputSize);
 memset(&answer,0,sizeof(answer));inCallback=false;
 return *output?ESP_OK:ESP_ERR_NO_MEM;
}
void restore(){
 trying=false;joinQueued=false;joinReadyAt=0;candidateSsid=candidatePassword="";
 WiFi.disconnect(false,false);
 if(!staSsid.isEmpty())WiFi.begin(staSsid.c_str(),staPassword.c_str());
 applyRadioPower();
}
void stop(){
 if(!stopping)Serial.println("[SETUP] Setup window closed.");
 stopping=true;active=false; // Reject new callbacks even if teardown must wait.
 if(inCallback)return;
 if(trying)restore();
 if(scanStarted){WiFi.scanDelete();scanStarted=false;}
 if(pc){if(transportStarted){protocomm_httpd_stop(pc);transportStarted=false;}protocomm_unset_security(pc,"prov-session");protocomm_remove_endpoint(pc,"nuno-setup");protocomm_delete(pc);pc=nullptr;}
 active=false;requested=false;closeAt=0;memset(pin,0,sizeof(pin));
 if(apEnabled){WiFi.softAPdisconnect(false);apEnabled=false;}
 WiFi.mode(WIFI_STA);WiFi.setAutoReconnect(true);
 calibrateTouch();powerButton.reset(digitalRead(BUTTON_PIN)==LOW,millis(),true);
 if(requests)xQueueReset(requests);
 if(responses)xQueueReset(responses);
 applyRadioPower();
 stopping=false; // Normal loop/API may resume only after teardown completes.
}
bool start(){
 Serial.printf("[SETUP] Start requested: name=%s, heap=%lu\n",deviceName.c_str(),(unsigned long)ESP.getFreeHeap());
 if(!prefsOk){Serial.println("[SETUP] ERROR: NVS storage unavailable.");return false;}
 // Keep the on-screen proof-of-possession requirement; do not silently bypass it.
 if(!displayOk){Serial.println("[SETUP] ERROR: OLED unavailable. Check 3V3/GND/SDA6/SCL7.");return false;}
 if(prefs.getString("apiKey","")!=apiKey){Serial.println("[SETUP] ERROR: device key was not saved in NVS.");return false;}
 if(!requests)requests=xQueueCreate(1,sizeof(Request));
 if(!responses)responses=xQueueCreate(1,sizeof(Response));
 if(!requests||!responses){Serial.println("[SETUP] ERROR: not enough memory for setup queues.");return false;}
 if(!startSetupAP()){Serial.println("[SETUP] ERROR: cannot start AP.");return false;}
 WiFi.setAutoReconnect(false);
 snprintf(pin,sizeof(pin),"%08lu",(unsigned long)(esp_random()%100000000UL));
 pc=protocomm_new();if(!pc){Serial.println("[SETUP] ERROR: allocation failed.");stop();return false;}
 // HTTP transport must be installed BEFORE registering endpoints.
 // Port 80 is reserved for the home-LAN API. Setup uses 8080 only.
 protocomm_httpd_config_t config={};
 config.ext_handle_provided=false;
 config.data.config.port=SETUP_PORT;
 config.data.config.stack_size=6144;
 config.data.config.task_priority=tskIDLE_PRIORITY+2;
 esp_err_t err=protocomm_httpd_start(pc,&config);
 if(err!=ESP_OK){Serial.printf("[SETUP] ERROR: HTTPD %s\n",esp_err_to_name(err));stop();return false;}
 transportStarted=true;
 protocomm_security_pop_t pop={(const uint8_t*)pin,8};
 err=protocomm_set_security(pc,"prov-session",&protocomm_security1,&pop);
 if(err!=ESP_OK){Serial.printf("[SETUP] ERROR: security %s\n",esp_err_to_name(err));stop();return false;}
 err=protocomm_add_endpoint(pc,"nuno-setup",handle,nullptr);
 if(err!=ESP_OK){Serial.printf("[SETUP] ERROR: endpoint %s\n",esp_err_to_name(err));stop();return false;}
 attemptId="";joinQueued=false;joinReadyAt=0;
 opened=millis();active=true;requested=false;state="ready";closeAt=0;
 Serial.printf("[SETUP] START OK: %s (window %lu s)\n",(String("VIMO-SETUP-")+deviceName.substring(5)).c_str(),(unsigned long)(WindowMs/1000));
 Serial.println("[SETUP] Join the open setup Wi-Fi, then enter the OLED code in the VIMO app.");
 notificationDuration=0;beforeNotice();soundPlay(nuno_sound::Pattern::Notice);
 return true;
}
bool decodeWifi(const char* encoded,String& value,size_t maximum){
 if(!encoded||strlen(encoded)>88)return false;
 unsigned char bytes[65]={};size_t n=0;
 if(mbedtls_base64_decode(bytes,sizeof(bytes)-1,&n,(const unsigned char*)encoded,strlen(encoded))!=0||n>maximum||memchr(bytes,0,n))return false;
 value=String((const char*)bytes);memset(bytes,0,sizeof(bytes));return true;
}
// Wi-Fi association can move the shared AP+STA radio to the home channel.
// Do not disrupt that radio while the encrypted command callback is waiting for
// its ACK. Queue the acceptance first, then start in a later loop tick. The small
// grace is for HTTP response dispatch, not evidence that the phone received it;
// request_id still resolves an ambiguous/lost ACK safely.
void startQueuedJoin(uint32_t now){
 if(!trying||!joinQueued||inCallback||int32_t(now-joinReadyAt)<0)return;
 joinQueued=false;
 WiFi.disconnect(false,false);
 WiFi.begin(candidateSsid.c_str(),candidatePassword.c_str());
 applyRadioPower();
 connectAt=millis(); // begin() may take time: start the 30s budget afterwards.
}
void process(const Request& r){
 JsonDocument in,out;out["ok"]=false;
 if(deserializeJson(in,r.body)||!in.is<JsonObject>()){out["error"]="bad_request";}
 else{
  String op=in["op"]|"";
  if(op=="info"){
   out["ok"]=true;out["protocol"]=1;out["transport"]="softap";out["security"]=1;out["firmware"]=FIRMWARE_VERSION;
   out["hardware_id"]=hardwareId;out["name"]=deviceName;out["api_key"]=apiKey;
   out["ip"]=WiFi.status()==WL_CONNECTED?WiFi.localIP().toString():"";
  }else if(op=="scan"){
   if(trying){out["error"]="busy";}
   else if(WiFi.scanComplete()==WIFI_SCAN_RUNNING){out["ok"]=true;}
   else{WiFi.scanDelete();scanStarted=true;WiFi.scanNetworks(true,false,false,120);out["ok"]=true;}
  }else if(op=="scan_status"){
   int n=WiFi.scanComplete();out["ok"]=true;out["running"]=n==WIFI_SCAN_RUNNING;
   out["count"]=n>0?min(n,30):0;out["failed"]=n==WIFI_SCAN_FAILED;
  }else if(op=="scan_item"){
   int i=in["index"]|-1,n=WiFi.scanComplete();
   if(i<0||i>=n||i>=30){out["error"]="bad_index";}
   else{out["ok"]=true;out["ssid"]=WiFi.SSID(i);out["rssi"]=WiFi.RSSI(i);out["open"]=WiFi.encryptionType(i)==WIFI_AUTH_OPEN;}
  }else if(op=="wifi"){
   String s,p;String id=in["request_id"]|"";const bool valid=decodeWifi(in["ssid_b64"],s,32)&&decodeWifi(in["pass_b64"],p,63);
   if(!validUuid(id))out["error"]="invalid_request_id";
   else if(id==attemptId){out["ok"]=true;out["state"]=state;} // idempotent retry after a lost ACK
   else if(trying||WiFi.scanComplete()==WIFI_SCAN_RUNNING)out["error"]="busy";
   else if(!valid||s.isEmpty()||s.length()>32||p.length()>63||(!p.isEmpty()&&p.length()<8))out["error"]="invalid_wifi";
   else{attemptId=id;candidateSsid=s;candidatePassword=p;trying=true;joinQueued=true;
    joinReadyAt=millis()+JoinAckGraceMs;connectAt=0;closeAt=0;state="connecting";
    WiFi.scanDelete();scanStarted=false;out["ok"]=true;}
  }else if(op=="status"){
   out["ok"]=true;out["state"]=state;out["request_id"]=attemptId;
   out["connected"]=!trying&&WiFi.status()==WL_CONNECTED;
   out["ip"]=!trying&&WiFi.status()==WL_CONNECTED?WiFi.localIP().toString():"";
  }else if(op=="finish"){
   if(trying||WiFi.status()!=WL_CONNECTED)out["error"]="not_connected";
   else{out["ok"]=true;closeAt=millis()+2500;}
  }else if(op=="cancel"){out["ok"]=true;closeAt=millis()+1500;}
  else out["error"]="unknown_operation";
 }
 Response result{};result.serial=r.serial;
 if(measureJson(out)>=sizeof(result.body))strlcpy(result.body,"{\"ok\":false,\"error\":\"too_large\"}",sizeof(result.body));
 else serializeJson(out,result.body,sizeof(result.body));
 xQueueSend(responses,&result,0);memset(&result,0,sizeof(result));
}
}

bool pairingActive(){return nuno_pair::active||nuno_pair::requested||nuno_pair::stopping;}
bool saveNetwork13(const String& s,const String& p){
 if(!prefsOk)return false;JsonDocument j;j["ssid"]=s;j["password"]=p;String v;serializeJson(j,v);
 return prefs.putString("wifi13",v)>0&&prefs.getString("wifi13","")==v;
}
void requestPairing(){if(!kidsCapturingInput()&&!focus.active()&&!buttonPowerOffPending&&!sleepPending){
 setScreenSleeping(false);facePreviewActive=false;nuno_pair::requested=true;
}}
void beginPairing(){
 if(kidsActive())return; // Reboot must not open Wi-Fi setup past the parental lock.
 // Normal boots/reconnects never expose an AP. Unconfigured devices open once.
 if(staSsid.isEmpty()){
  requestPairing();Serial.println("[SETUP] No saved network; opening setup.");
 }else Serial.println("[SETUP] Saved Wi-Fi; home-network mode. Hold button + head 6 s to reconfigure.");
}
void tickPairing(uint32_t now){
 using namespace nuno_pair;
 if(stopping){stop();return;}
 if(requested&&!active&&!cloudInFlight){if(!start()){requested=false;notifyScreen("PAIRING ERROR","Check Serial Monitor",5000);}}
 if(active){
  Request r{};if(xQueueReceive(requests,&r,0)==pdTRUE){process(r);memset(&r,0,sizeof(r));}
  // start() and process() may take time and set opened/connectAt using millis().
  // Refresh AFTER both: subtracting a newer timestamp from the caller's stale
  // unsigned 'now' underflows and closes setup (or fails Wi-Fi) immediately.
  now=millis();
  startQueuedJoin(now);
  now=millis();
  if(trying&&!joinQueued){
   if(WiFi.status()==WL_CONNECTED&&WiFi.SSID()==candidateSsid){
    if(saveNetwork13(candidateSsid,candidatePassword)){
     staSsid=candidateSsid;staPassword=candidatePassword;candidateSsid=candidatePassword="";trying=false;state="connected";staSince=0;disconnectedSince=0;
     // Leave time for the phone to persist the binding, even if the Wi-Fi ACK was lost.
     closeAt=millis()+60000;
     Serial.printf("[WIFI] CONNECTED: %s (saved)\n",WiFi.localIP().toString().c_str());
    }else{state="storage_failed";restore();}
   }else if(now-connectAt>=ConnectMs){state="wifi_failed";restore();}
  }
  if((closeAt&&int32_t(now-closeAt)>=0)||now-opened>=WindowMs){
   const bool connected=state=="connected";stop();
   if(!active&&connected)notifyScreen("HOME WIFI",WiFi.localIP().toString(),8000);
  }
 }
 const String ip=WiFi.status()==WL_CONNECTED?WiFi.localIP().toString():"";
 if(ip!=mdnsIp){
  MDNS.end();mdnsIp="";
  if(!ip.isEmpty()&&MDNS.begin((String("vimo-")+hardwareId).c_str())){
   MDNS.addService("nuno","tcp",80);MDNS.addServiceTxt("nuno","tcp","id",hardwareId.c_str());MDNS.addServiceTxt("nuno","tcp","v","1");mdnsIp=ip;
  }
 }
}
bool pollPairingGesture(uint32_t now){
 using namespace nuno_pair;
 const bool button=digitalRead(BUTTON_PIN)==LOW,head=digitalRead(HEAD_TOUCH_PIN)==TOUCH_ACTIVE_LEVEL;
 if(!gesture&&button&&head&&!focus.active()&&!sleepPending&&!buttonPowerOffPending){gesture=true;gestureDone=false;kidsCandidate=false;gestureAt=now;tapCount=0;setScreenSleeping(false);headInteraction(now);}
 if(!gesture)return false;
 #if VIMO_KIDS_ENABLED
 if(button&&head&&now-gestureAt>=3000)kidsCandidate=true;
 #endif
 if(!gestureDone&&(!button||!head))gestureAt=now;
 if(button&&head&&now-gestureAt>=6000)gestureDone=true;
 if(!button&&!head){
  gesture=false;calibrateTouch();powerButton.reset(false,now,true);
  if(kidsActive()){if(kidsCandidate||gestureDone)kidsRequestEntry(now);}
  else if(gestureDone&&!active)requestPairing();
  else if(kidsCandidate&&!active)kidsRequestEntry(now);
 }
 return true;
}
bool drawPairingScreen(uint32_t now){
 using namespace nuno_pair;
 if(!active&&!requested&&!gesture)return false;
 content.setTextColor(1);content.setTextWrap(false);content.setTextSize(1);
 if(active){
  content.setCursor(1,0);content.print(String("VIMO-SETUP-")+deviceName.substring(5));
  content.setTextSize(2);content.setCursor(16,13);content.print(pin);
  content.setTextSize(1);content.setCursor(13,34);
  if(state=="connected")content.print(WiFi.localIP().toString());
  else {content.print(trying?"JOINING WIFI...":"CODE EXPIRES ");
   if(!trying)content.print((WindowMs-min(WindowMs,now-opened))/1000);}

 }else{
  content.setCursor(10,8);
  if(!gesture)content.print("STARTING PAIRING");
  else if(kidsActive())content.print("PARENT PIN");
  else if(gestureDone)content.print("WIFI SETUP");
  else if(kidsCandidate)content.print("RELEASE: KIDS");
  else content.print("KIDS 3s / WIFI 6s");
  content.setCursor(10,24);
  if(!gesture)content.print("OPEN VIMO APP");
  else if(kidsActive())content.print(kidsCandidate?"RELEASE BOTH":"HOLD BOTH 3 SEC");
  else if(gestureDone)content.print("RELEASE BOTH");
  else if(kidsCandidate)content.print("KEEP HOLD: WIFI");
  else content.print("HOLD BOTH");
 }
 return true;
}

// Public challenge endpoint authenticates a rediscovered address without exposing
// the API key to a forged mDNS advertisement. It changes no application state.
void discoverV1(){
 if(!requireHomeRequest())return;
 static uint32_t last=0;const uint32_t now=millis();if(last&&now-last<200){replyError(429,"slow_down");return;}last=now;
 if(!server.hasArg("plain")||server.arg("plain").length()>120){replyError(400,"invalid_input");return;}
 JsonDocument j;if(deserializeJson(j,server.arg("plain"))){replyError(400,"invalid_input");return;}
 String nonce=j["nonce"]|"";if(!validSecret(nonce)){replyError(400,"invalid_input");return;}
 String message=String("nuno-discovery-v1\n")+nonce+"\n"+hardwareId;uint8_t mac[32];char hex[65];
 const auto* md=mbedtls_md_info_from_type(MBEDTLS_MD_SHA256);
 if(!md||mbedtls_md_hmac(md,(const unsigned char*)apiKey.c_str(),apiKey.length(),(const unsigned char*)message.c_str(),message.length(),mac)!=0){replyError(500,"internal_error");return;}
 for(unsigned i=0;i<32;++i)snprintf(hex+i*2,3,"%02x",mac[i]);j.clear();j["hardware_id"]=hardwareId;j["proof"]=hex;jsonReply(200,j);
}
