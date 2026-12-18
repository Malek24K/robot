#pragma once
// NUNO setup v1: Espressif protocomm Security 1, never Security 0.
// BLE callbacks exchange bounded messages with loop(); only loop() owns Wi-Fi/NVS/UI.
#include <protocomm.h>
#include <protocomm_ble.h>
#include <protocomm_security1.h>
#include <ESPmDNS.h>
#include <mbedtls/md.h>
#include <atomic>

namespace nuno_pair {
constexpr uint32_t WindowMs=300000, ConnectMs=30000;
struct Request {uint32_t serial;char body[384];};
struct Response {uint32_t serial;char body[480];};
protocomm_t* pc=nullptr;
QueueHandle_t requests=nullptr,responses=nullptr;
std::atomic<bool> inCallback{false};
bool active=false,requested=false,trying=false,scanStarted=false;
bool interacting=false,resumeAdvertising=true;
// A monotonically changing signal transfers connect/disconnect events to loop().
// Bit 0 is connected; the other bits distinguish rapid reconnects.
std::atomic<uint32_t> linkSignal{0};
uint32_t observedLink=0;
protocomm_security_t security;
esp_err_t openedSession(protocomm_security_handle_t handle,uint32_t id){
 const esp_err_t result=protocomm_security1.new_transport_session(handle,id);
 if(result==ESP_OK)linkSignal.store(((linkSignal.load()+2u)&~1u)|1u);
 return result;
}
esp_err_t closedSession(protocomm_security_handle_t handle,uint32_t id){
 const esp_err_t result=protocomm_security1.close_transport_session(handle,id);
 linkSignal.store((linkSignal.load()+2u)&~1u);
 return result;
}
bool gesture=false,gestureDone=false;
uint32_t opened=0,closeAt=0,connectAt=0,gestureAt=0,serial=0;
char pin[9]={};
String candidateSsid,candidatePassword,state="ready",mdnsIp;
// UUID 6e750000-6e6f-4e55-9a6e-6f6e6f000013, in BLE little-endian order.
protocomm_ble_config_t config={};
protocomm_ble_name_uuid_t endpoints[]={{"prov-session",0xff51},{"nuno-setup",0xff52}};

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
 trying=false;candidateSsid=candidatePassword="";
 WiFi.disconnect(false,false);
 if(!staSsid.isEmpty())WiFi.begin(staSsid.c_str(),staPassword.c_str());
 applyRadioPower();
}
void stop(){
 if(inCallback)return;
 if(trying)restore();
 if(scanStarted){WiFi.scanDelete();scanStarted=false;}
 if(pc){protocomm_ble_stop(pc);protocomm_unset_security(pc,"prov-session");protocomm_remove_endpoint(pc,"nuno-setup");protocomm_delete(pc);pc=nullptr;}
 active=false;requested=resumeAdvertising;closeAt=0;memset(pin,0,sizeof(pin));
 observedLink=linkSignal.load();
 if(interacting){calibrateTouch();powerButton.reset(digitalRead(BUTTON_PIN)==LOW,millis(),true);}
 interacting=false;
 if(requests)xQueueReset(requests);if(responses)xQueueReset(responses);
 applyRadioPower();
}
bool start(){
 if(!prefsOk||!displayOk||prefs.getString("apiKey","")!=apiKey)return false;
 if(!requests)requests=xQueueCreate(1,sizeof(Request));
 if(!responses)responses=xQueueCreate(1,sizeof(Response));
 if(!requests||!responses)return false;
 if(apEnabled){WiFi.softAPdisconnect(true);apEnabled=false;}
 WiFi.mode(WIFI_STA); // Keep RF entropy available for random PoP and X25519.
 snprintf(pin,sizeof(pin),"%08lu",(unsigned long)(esp_random()%100000000UL));
 memset(&config,0,sizeof(config));strlcpy(config.device_name,deviceName.c_str(),sizeof(config.device_name));
 const uint8_t uuid[]={0x13,0,0,0x6f,0x6e,0x6f,0x6e,0x9a,0x55,0x4e,0x6f,0x6e,0,0,0x75,0x6e};
 memcpy(config.service_uuid,uuid,16);config.nu_lookup=endpoints;config.nu_lookup_count=2;
 pc=protocomm_new();if(!pc)return false;
 protocomm_security_pop_t pop={(const uint8_t*)pin,8};
 // Delegate every cryptographic operation to the original Security 1.
 // Only observe transport lifetime; never render or change Wi-Fi from callbacks.
 security=protocomm_security1;security.new_transport_session=openedSession;
 security.close_transport_session=closedSession;observedLink=linkSignal.load();
 // Register security before any application endpoint can receive a request.
 if(protocomm_set_security(pc,"prov-session",&security,&pop)!=ESP_OK||
    protocomm_add_endpoint(pc,"nuno-setup",handle,nullptr)!=ESP_OK||
    protocomm_ble_start(pc,&config)!=ESP_OK){stop();return false;}
 active=true;requested=false;interacting=false;state="ready";closeAt=0;
 return true;
}
bool decodeWifi(const char* encoded,String& value,size_t maximum){
 if(!encoded||strlen(encoded)>88)return false;
 unsigned char bytes[65]={};size_t n=0;
 if(mbedtls_base64_decode(bytes,sizeof(bytes)-1,&n,(const unsigned char*)encoded,strlen(encoded))!=0||n>maximum||memchr(bytes,0,n))return false;
 value=String((const char*)bytes);memset(bytes,0,sizeof(bytes));return true;
}
void process(const Request& r){
 JsonDocument in,out;out["ok"]=false;
 if(deserializeJson(in,r.body)||!in.is<JsonObject>()){out["error"]="bad_request";}
 else{
  String op=in["op"]|"";
  if(op=="info"){
   out["ok"]=true;out["protocol"]=1;out["firmware"]=FIRMWARE_VERSION;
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
   String s,p;const bool valid=decodeWifi(in["ssid_b64"],s,32)&&decodeWifi(in["pass_b64"],p,63);
   if(trying||WiFi.scanComplete()==WIFI_SCAN_RUNNING)out["error"]="busy";
   else if(!valid||s.isEmpty()||s.length()>32||p.length()>63||(!p.isEmpty()&&p.length()<8))out["error"]="invalid_wifi";
   else{candidateSsid=s;candidatePassword=p;trying=true;connectAt=millis();state="connecting";
    WiFi.scanDelete();scanStarted=false;WiFi.disconnect(false,false);WiFi.begin(s.c_str(),p.c_str());applyRadioPower();out["ok"]=true;}
  }else if(op=="status"){
   out["ok"]=true;out["state"]=state;
   out["connected"]=!trying&&WiFi.status()==WL_CONNECTED;
   out["ip"]=!trying&&WiFi.status()==WL_CONNECTED?WiFi.localIP().toString():"";
  }else if(op=="finish"){
   if(trying||WiFi.status()!=WL_CONNECTED)out["error"]="not_connected";
   else{out["ok"]=true;resumeAdvertising=false;closeAt=millis()+2000;}
  }else if(op=="cancel"){out["ok"]=true;closeAt=millis()+1500;}
  else out["error"]="unknown_operation";
 }
 Response result{};result.serial=r.serial;
 if(measureJson(out)>=sizeof(result.body))strlcpy(result.body,"{\"ok\":false,\"error\":\"too_large\"}",sizeof(result.body));
 else serializeJson(out,result.body,sizeof(result.body));
 xQueueSend(responses,&result,0);memset(&result,0,sizeof(result));
}
}

// Advertising alone must not block touch, routines, LAN commands or cloud work.
bool pairingActive(){return nuno_pair::interacting;}
bool pairingStarting(){return nuno_pair::requested&&!nuno_pair::active;}
bool saveNetwork13(const String& s,const String& p){
 if(!prefsOk)return false;JsonDocument j;j["ssid"]=s;j["password"]=p;String v;serializeJson(j,v);
 return prefs.putString("wifi13",v)>0&&prefs.getString("wifi13","")==v;
}
void requestPairing(){
 if(!focus.active()&&!buttonPowerOffPending&&!sleepPending){
  nuno_pair::resumeAdvertising=true;
  if(!nuno_pair::active)nuno_pair::requested=true;
 }
}
void beginPairing(){requestPairing();}
void tickPairing(uint32_t now){
 using namespace nuno_pair;
 if(requested&&!active&&!cloudInFlight){if(!start()){requested=false;notifyScreen("PAIRING ERROR","Check display/storage",5000);}}
 if(active){
  const uint32_t signal=linkSignal.load();
  if(signal!=observedLink){
   observedLink=signal;
   if(!(signal&1u)||focus.active()||sleepPending||buttonPowerOffPending){
    // Drop an interrupted attempt, restore unfinished Wi-Fi, rotate the PIN,
    // then advertise again. Successful finish explicitly disables this restart.
    stop();
   }else{
    interacting=true;opened=now;
    notificationDuration=0;beforeNotice();soundPlay(nuno_sound::Pattern::Notice);
   }
  }
 }
 if(active){
  Request r{};if(xQueueReceive(requests,&r,0)==pdTRUE){process(r);memset(&r,0,sizeof(r));}
  if(trying){
   if(WiFi.status()==WL_CONNECTED&&WiFi.SSID()==candidateSsid){
    if(saveNetwork13(candidateSsid,candidatePassword)){
     staSsid=candidateSsid;staPassword=candidatePassword;candidateSsid=candidatePassword="";trying=false;state="connected";staSince=0;disconnectedSince=0;
    }else{state="storage_failed";restore();}
   }else if(now-connectAt>=ConnectMs){state="wifi_failed";restore();}
  }
  if((closeAt&&int32_t(now-closeAt)>=0)||(interacting&&now-opened>=WindowMs))stop();
 }
 const String ip=WiFi.status()==WL_CONNECTED?WiFi.localIP().toString():"";
 if(ip!=mdnsIp){
  MDNS.end();mdnsIp="";
  if(!ip.isEmpty()&&MDNS.begin((String("nuno-")+hardwareId).c_str())){
   MDNS.addService("nuno","tcp",80);MDNS.addServiceTxt("nuno","tcp","id",hardwareId.c_str());MDNS.addServiceTxt("nuno","tcp","v","1");mdnsIp=ip;
  }
 }
}
bool pollPairingGesture(uint32_t now){
 using namespace nuno_pair;
 const bool button=digitalRead(BUTTON_PIN)==LOW,head=digitalRead(HEAD_TOUCH_PIN)==TOUCH_ACTIVE_LEVEL;
 if(!gesture&&button&&head&&!focus.active()&&!sleepPending&&!buttonPowerOffPending){gesture=true;gestureDone=false;gestureAt=now;tapCount=0;}
 if(!gesture)return false;
 if(!gestureDone&&(!button||!head))gestureAt=now;
 if(button&&head&&now-gestureAt>=6000)gestureDone=true;
 if(!button&&!head){
  gesture=false;calibrateTouch();powerButton.reset(false,now,true);
  if(gestureDone&&!active)requestPairing();
 }
 return true;
}
bool drawPairingScreen(uint32_t now){
 using namespace nuno_pair;
 if(!interacting&&!gesture)return false;
 content.setTextColor(1);content.setTextWrap(false);content.setTextSize(1);
 if(interacting){
  content.setCursor(16,0);content.print("PAIR IN NUNO APP");
  content.setTextSize(2);content.setCursor(16,13);content.print(pin);
  content.setTextSize(1);content.setCursor(13,34);
  content.print(trying?"JOINING WIFI...":"CODE EXPIRES ");
  if(!trying)content.print((WindowMs-min(WindowMs,now-opened))/1000);
 }else{
  content.setCursor(10,8);content.print("HOLD BOTH 6 SEC");
  content.setCursor(10,24);content.print(gestureDone?"RELEASE BOTH":"OPEN NUNO APP");
 }
 return true;
}

// Public challenge endpoint authenticates a rediscovered address without exposing
// the API key to a forged mDNS advertisement. It changes no application state.
void discoverV1(){
 static uint32_t last=0;const uint32_t now=millis();if(last&&now-last<200){replyError(429,"slow_down");return;}last=now;
 if(!server.hasArg("plain")||server.arg("plain").length()>120){replyError(400,"invalid_input");return;}
 JsonDocument j;if(deserializeJson(j,server.arg("plain"))){replyError(400,"invalid_input");return;}
 String nonce=j["nonce"]|"";if(!validSecret(nonce)){replyError(400,"invalid_input");return;}
 String message=String("nuno-discovery-v1\n")+nonce+"\n"+hardwareId;uint8_t mac[32];char hex[65];
 const auto* md=mbedtls_md_info_from_type(MBEDTLS_MD_SHA256);
 if(!md||mbedtls_md_hmac(md,(const unsigned char*)apiKey.c_str(),apiKey.length(),(const unsigned char*)message.c_str(),message.length(),mac)!=0){replyError(500,"internal_error");return;}
 for(unsigned i=0;i<32;++i)snprintf(hex+i*2,3,"%02x",mac[i]);j.clear();j["hardware_id"]=hardwareId;j["proof"]=hex;jsonReply(200,j);
}
