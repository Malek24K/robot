#pragma once
// VIMO 1.5 adapter: legacy protocol retained; UI and touch revised. Cloud I/O is
// performed by a sleeping queue worker; only this main task mutates UI/NVS.
String apiKey,hardwareId,profileName,staSsid,staPassword;
String cloudUrl,cloudKey,cloudDevice,cloudSecret,pendingAck,lastShown;
String focusId,focusTitle;uint32_t focusDurationMs=1500000,focusMinutesTotal=0;
bool focusCompleted=false,apEnabled=false,networkPending=false,ntpStarted=false;
bool soundEnabled=true,buzzerActive=BUZZER_ACTIVE_DEFAULT,touchCouple=false,couplePaired=false;
uint32_t staSince=0,disconnectedSince=0,lastReconnect=0,lastCloudAttempt=0,lastCloudSuccess=0;
uint32_t cloudGeneration=1,cloudBackoff=CLOUD_POLL_MS,cloudPageAt=0;
int cloudHttpStatus=0;bool cloudInFlight=false,cloudShowing=false;
String nudgeId,nudgeError,shownId;uint8_t shownPages=0,shownPage=0;
uint8_t cloudFrames[8][nuno_oled::BodyBytes];
nuno_sound::Sequencer soundSequence;uint16_t currentHz=0;bool buzzerAttached=false;
QueueHandle_t cloudJobs=nullptr,cloudResults=nullptr;
struct CloudJob {char url[128],key[512],device[37],secret[65],ack[37],nudge[37];bool accept;uint32_t generation;};
struct CloudResult {char id[37],ack[37],nudge[37],error[40];uint8_t frames[8][nuno_oled::BodyBytes],pages;bool ok,paired;int status;uint32_t generation;};
CloudResult incomingCloud;

String randomHex(unsigned count){String out;out.reserve(count*2);for(unsigned i=0;i<count;++i){char b[3];snprintf(b,3,"%02x",unsigned(esp_random()&255));out+=b;}return out;}
String newId(){String h=randomHex(16);h.setCharAt(12,'4');h.setCharAt(16,"89ab"[esp_random()%4]);return h.substring(0,8)+"-"+h.substring(8,12)+"-"+h.substring(12,16)+"-"+h.substring(16,20)+"-"+h.substring(20);}
bool validUuid(const String& s){if(s.length()!=36)return false;for(unsigned i=0;i<36;++i){if(i==8||i==13||i==18||i==23){if(s[i]!='-')return false;}else if(!isxdigit(uint8_t(s[i])))return false;}return true;}
bool validSecret(const String& s){if(s.length()!=64)return false;for(unsigned i=0;i<s.length();++i)if(!isxdigit(uint8_t(s[i]))||isupper(uint8_t(s[i])))return false;return true;}
bool validCloudUrl(const String& s){if(!s.startsWith("https://")||!s.endsWith(".supabase.co")||s.length()>120)return false;String h=s.substring(8,s.length()-12);if(h.length()<5)return false;for(unsigned i=0;i<h.length();++i)if(!isalnum(uint8_t(h[i]))&&h[i]!='-')return false;return true;}
bool publicCloudKey(const String& k){
 if(k.length()>500)return false;if(k.startsWith("sb_publishable_")&&k.length()>25)return true;
 int a=k.indexOf('.'),b=k.indexOf('.',a+1);if(a<0||b<=a+1)return false;
 String s=k.substring(a+1,b);s.replace('-','+');s.replace('_','/');while(s.length()%4)s+='=';
 uint8_t out[512];size_t n=0;if(mbedtls_base64_decode(out,511,&n,(const uint8_t*)s.c_str(),s.length()))return false;out[n]=0;
 JsonDocument j;return !deserializeJson(j,out)&&String(j["role"]|"")=="anon";
}
bool decodeFrame(const char* p,uint8_t* out){if(!p||strlen(p)!=896)return false;size_t n=0;return mbedtls_base64_decode(out,nuno_oled::BodyBytes,&n,(const uint8_t*)p,896)==0&&n==nuno_oled::BodyBytes;}
bool connectedIndicator(){return WiFi.status()==WL_CONNECTED || (apEnabled&&WiFi.softAPgetStationNum()>0);}
// No API token or ordinary control request is accepted over the OPEN setup AP.
// Check the local interface, not a remote-IP prefix (home LAN may use 192.168.4.x).
bool isHomeRequest(){
 return !apEnabled && !pairingActive() && WiFi.status()==WL_CONNECTED && server.client().localIP()==WiFi.localIP()
   && (!apEnabled || server.client().localIP()!=WiFi.softAPIP());
}
bool requireHomeRequest(){if(isHomeRequest())return true;replyError(403,"home_network_only");return false;}
bool authorizeDevice(){if(!requireHomeRequest())return false;String k=server.header("X-Device-Key");if(k.length()!=apiKey.length()){replyError(401,"unauthorized");return false;}uint8_t d=0;for(unsigned i=0;i<k.length();++i)d|=k[i]^apiKey[i];if(d){replyError(401,"unauthorized");return false;}if(otaBusy()&&!server.uri().startsWith("/v1/ota/")&&server.uri()!="/v1/state"){replyError(409,"ota_busy");return false;}return kidsGateMutation();}
bool appAuthorize(){return authorizeDevice();}
void soundWrite(uint16_t hz){
 if(hz==currentHz)return;
 currentHz=hz;
 if(buzzerActive){digitalWrite(BUZZER_PIN,hz?HIGH:LOW);return;}
 #if ESP_ARDUINO_VERSION_MAJOR >= 3
 if(buzzerAttached)ledcWriteTone(BUZZER_PIN,hz);
 #else
 if(buzzerAttached)ledcWriteTone(0,hz);
 #endif
}
void soundBegin(){
 soundEnabled=prefsOk?prefs.getBool("soundOn",true):true;buzzerActive=prefsOk?prefs.getBool("buzzActive",BUZZER_ACTIVE_DEFAULT):BUZZER_ACTIVE_DEFAULT;
 pinMode(BUZZER_PIN,OUTPUT);digitalWrite(BUZZER_PIN,LOW);currentHz=0;
 if(!buzzerActive){
 #if ESP_ARDUINO_VERSION_MAJOR >= 3
 buzzerAttached=ledcAttach(BUZZER_PIN,BUZZER_RESONANCE_HZ,8);
 if(buzzerAttached)ledcWriteTone(BUZZER_PIN,0);
 #else
 buzzerAttached=ledcSetup(0,BUZZER_RESONANCE_HZ,8)>0;
 if(buzzerAttached){ledcAttachPin(BUZZER_PIN,0);ledcWriteTone(0,0);}
 #endif
 }
}
void soundPlay(nuno_sound::Pattern p){
 if(!soundEnabled||buttonPowerOffPending)return;
 const uint32_t duration=p==nuno_sound::Pattern::IdleGentle?IDLE_GENTLE_TONE_MS:
     p==nuno_sound::Pattern::IdleStrong?IDLE_STRONG_TONE_MS:0;
 soundSequence.start(p,millis(),duration,uint8_t(esp_random()));
}
bool soundIsBusy(){return soundSequence.active();}
void stopIdleSound(){if(soundSequence.active()&&soundSequence.idle())soundOff();}
void soundTick(uint32_t now){const uint16_t hz=soundSequence.tick(now);soundWrite(soundEnabled?hz:0);}
void soundOff(){soundSequence.stop();soundWrite(0);}
void preparePowerOff(){soundOff();
 #if ESP_ARDUINO_VERSION_MAJOR >= 3
 if(buzzerAttached)ledcDetach(BUZZER_PIN);
 #else
 if(buzzerAttached)ledcDetachPin(BUZZER_PIN);
 #endif
 buzzerAttached=false;
 pinMode(BUZZER_PIN,OUTPUT);digitalWrite(BUZZER_PIN,LOW);
 cutPeripheralPower();
 gpio_hold_en(static_cast<gpio_num_t>(BUZZER_PIN));gpio_deep_sleep_hold_en();
}
void legacyFocusStart(uint32_t ms){focusId=newId();focusTitle="Focus";focusDurationMs=ms;focusCompleted=false;}
void legacyFocusCancel(){focusCompleted=false;}
void trackFocus(uint8_t event){if(event&nuno::FocusDone){focusMinutesTotal+=focusDurationMs/60000;if(prefsOk){prefs.putUInt("completed",focus.completed);prefs.putUInt("focusTotal",focusMinutesTotal);}}if(event&&!focus.active())focusCompleted=true;}
void beforeNotice(){cloudShowing=false;shownId="";}
void persistDelivery();
void acknowledgeInbox(){
 if(!inboxMessage.available())return;
 messageUnread=false;
 if(!inboxCloudId.isEmpty()&&lastShown!=inboxCloudId){
  lastShown=inboxCloudId;pendingAck=inboxCloudId;persistDelivery();
  if(shownId==inboxCloudId){cloudShowing=false;shownId="";notificationDuration=0;notificationIsMessage=false;}
 }
}
void persistDelivery(){if(prefsOk){prefs.putString("lastShown",lastShown);prefs.putString("pendingAck",pendingAck);}}
void queueCoupleTouch(){if(!touchCouple||!couplePaired||cloudDevice.isEmpty()||!nudgeId.isEmpty())return;nudgeId=newId();nudgeError="";if(prefsOk)prefs.putString("nudge",nudgeId);lastCloudAttempt=0;}
void applyRadioPower(){WiFi.setSleep(!apEnabled);WiFi.setTxPower(WIFI_POWER_11dBm);}
bool startSetupAP(){
 if(apEnabled)return true;
 if(!WiFi.mode(WIFI_AP_STA))return false;
 if(!WiFi.softAPConfig(IPAddress(192,168,4,1),IPAddress(192,168,4,1),IPAddress(255,255,255,0))){WiFi.mode(WIFI_STA);return false;}
 const String name=String("VIMO-SETUP-")+deviceName.substring(5);
 apEnabled=WiFi.softAP(name.c_str(),nullptr,1,false,1); // one phone, OPEN AP
 if(!apEnabled)WiFi.mode(WIFI_STA);
 applyRadioPower();return apEnabled;
}

class BoundedResponse:public Stream {
 public:String value;explicit BoundedResponse(){value.reserve(12288);}size_t write(uint8_t b)override{return write(&b,1);}size_t write(const uint8_t* p,size_t n)override{if(value.length()+n>12288)return 0;value.concat((const char*)p,n);return n;}int available()override{return 0;}int read()override{return -1;}int peek()override{return -1;}void flush()override{}
};
void cloudWorker(void*){
 CloudJob job;static CloudResult out;
 for(;;){if(xQueueReceive(cloudJobs,&job,portMAX_DELAY)!=pdTRUE)continue;memset(&out,0,sizeof(out));out.generation=job.generation;out.status=-1;strlcpy(out.ack,job.ack,sizeof(out.ack));strlcpy(out.nudge,job.nudge,sizeof(out.nudge));
 if(WiFi.status()==WL_CONNECTED){
  WiFiClientSecure tls;tls.setCACert(VIMO_CLOUD_ROOTS);tls.setHandshakeTimeout(8);
  HTTPClient http;http.setConnectTimeout(6000);http.setTimeout(6000);http.setReuse(false);http.setFollowRedirects(HTTPC_DISABLE_FOLLOW_REDIRECTS);
  String path=String(job.url)+"/rest/v1/rpc/"+(job.nudge[0]?"nuno_device_nudge":"nuno_device_poll_v2");
  if(http.begin(tls,path)){
   http.addHeader("Content-Type","application/json");http.addHeader("apikey",job.key);if(String(job.key).startsWith("eyJ"))http.addHeader("Authorization",String("Bearer ")+job.key);
   JsonDocument j;j["p_device_id"]=job.device;j["p_secret"]=job.secret;
   if(job.nudge[0])j["p_client_id"]=job.nudge;
   else{if(job.ack[0])j["p_ack"]=job.ack;else j["p_ack"]=nullptr;j["p_accept"]=job.accept;}
   String body;serializeJson(j,body);out.status=http.POST(body);
   if(out.status==200 && http.getSize()<=12288){BoundedResponse response;int bytes=http.writeToStream(&response);
    if(bytes>=0&&!deserializeJson(j,response.value)){out.ok=j["ok"]|false;out.paired=j["couple_paired"]|false;strlcpy(out.error,j["error"]|"",sizeof(out.error));
     String id=j["message"]["id"]|"";JsonArray frames=j["message"]["frames"].as<JsonArray>();
     if(out.ok&&validUuid(id)&&frames.size()>0&&frames.size()<=8){bool valid=true;for(unsigned i=0;i<frames.size();++i)if(!decodeFrame(frames[i].as<const char*>(),out.frames[i])){valid=false;break;}if(valid){strlcpy(out.id,id.c_str(),sizeof(out.id));out.pages=frames.size();}}
    }
   }http.end();
  }
 }
 xQueueSend(cloudResults,&out,portMAX_DELAY);memset(&job,0,sizeof(job));
 }
}
void showCloudPage(uint32_t now){memcpy(messageBitmap,cloudFrames[shownPage],nuno_oled::BodyBytes);notificationHasBitmap=true;notificationIsMessage=true;notificationDuration=4500;notificationSince=now;cloudPageAt=now;buttonScreens.newNotice();}
bool canShowCloud(){return !pairingActive()&&displayOk&&!screenSleeping&&!sleepPending&&!buttonPowerOffPending
 &&!focus.active()&&!facePreviewActive&&!notificationDuration&&!cloudShowing
 &&(inboxCloudId.isEmpty()||lastShown==inboxCloudId);}
void tickCloud(uint32_t now){
 if(kidsActive())return; // P1 stays local; normal cloud delivery resumes on parent exit.
 if(!cloudJobs||!cloudResults)return;
 if(xQueueReceive(cloudResults,&incomingCloud,0)==pdTRUE){auto& r=incomingCloud;cloudInFlight=false;
  if(r.generation==cloudGeneration){cloudHttpStatus=r.status;
   if(r.ok){lastCloudSuccess=now;cloudBackoff=CLOUD_POLL_MS;couplePaired=r.paired;
    if(r.nudge[0]){nudgeId="";nudgeError="";if(prefsOk)prefs.remove("nudge");}
    else {
     if(r.ack[0]&&pendingAck==r.ack){pendingAck="";persistDelivery();}
     if(r.id[0]){
      if(lastShown==r.id){pendingAck=lastShown;persistDelivery();}
      else if(canShowCloud()){shownId=r.id;shownPages=r.pages;shownPage=0;memcpy(cloudFrames,r.frames,sizeof(cloudFrames));
       inboxMessage.frames(&r.frames[0][0],r.pages);inboxCloudId=r.id;
       cloudShowing=true;messageUnread=true;lastMessage="Cloud message";notificationText="";showCloudPage(now);soundPlay(nuno_sound::Pattern::Message);}
     }
    }
   }else{cloudBackoff=min(uint32_t(CLOUD_MAX_BACKOFF_MS),max(uint32_t(CLOUD_POLL_MS),cloudBackoff*2));
    if(r.nudge[0]&&r.status==200&&(String(r.error)=="NOT_PAIRED"||String(r.error)=="RATE_LIMITED")){nudgeError=r.error;if(nudgeError=="NOT_PAIRED")couplePaired=false;nudgeId="";if(prefsOk)prefs.remove("nudge");}
   }
  }
 }
 if(cloudShowing){
  const bool visible=!screenSleeping&&!facePreviewActive&&buttonScreens.current(focus.active(),notificationDuration!=0)==nuno_button::View::Notice;
  if(focus.active()||sleepPending||!notificationDuration||!visible){cloudShowing=false;shownId="";notificationDuration=0;notificationIsMessage=false;} // no false ACK
  else if(now-cloudPageAt>=4000){
   if(++shownPage<shownPages)showCloudPage(now);
   else{lastShown=shownId;pendingAck=shownId;persistDelivery();cloudShowing=false;shownId="";notificationDuration=0;notificationIsMessage=false;}
  }
 }
 if(pairingActive()||cloudInFlight||WiFi.status()!=WL_CONNECTED||!clockValid()||!validUuid(cloudDevice))return;
 if(lastCloudAttempt&&now-lastCloudAttempt<cloudBackoff)return;
 CloudJob job{};job.generation=cloudGeneration;job.accept=canShowCloud();
 strlcpy(job.url,cloudUrl.c_str(),sizeof(job.url));strlcpy(job.key,cloudKey.c_str(),sizeof(job.key));strlcpy(job.device,cloudDevice.c_str(),sizeof(job.device));strlcpy(job.secret,cloudSecret.c_str(),sizeof(job.secret));
 strlcpy(job.ack,pendingAck.c_str(),sizeof(job.ack));strlcpy(job.nudge,nudgeId.c_str(),sizeof(job.nudge));
 if(xQueueSend(cloudJobs,&job,0)==pdTRUE){cloudInFlight=true;lastCloudAttempt=now;}memset(&job,0,sizeof(job));
}
void tickConnected(uint32_t now){
 static uint32_t lastNetwork=0;
 if(!pairingActive()&&now-lastNetwork>=1000){lastNetwork=now;
  if(networkPending){networkPending=false;staSince=0;disconnectedSince=now;WiFi.mode(WIFI_STA);WiFi.begin(staSsid.c_str(),staPassword.c_str());applyRadioPower();lastReconnect=now;}
  if(WiFi.status()==WL_CONNECTED){
   disconnectedSince=0;if(!staSince){staSince=now;Serial.printf("LAN URL: http://%s\n",WiFi.localIP().toString().c_str());}
   if(!ntpStarted){configTime(0,0,"pool.ntp.org","time.google.com");ntpStarted=true;}
  }else if(!staSsid.isEmpty()){
   staSince=0;if(!disconnectedSince)disconnectedSince=now;
   // Network recovery stays private; use the physical pairing gesture to change credentials.
   if(now-lastReconnect>=30000){WiFi.reconnect();lastReconnect=now;}
  }
 }
 tickCloud(now);
}
void beginConnected(){
 WiFi.persistent(false);WiFi.mode(WIFI_STA); // Enable RF entropy before generating device credentials.
 hardwareId=String((unsigned long)(ESP.getEfuseMac()>>32),HEX)+String((unsigned long)ESP.getEfuseMac(),HEX);
 apiKey=prefsOk?prefs.getString("apiKey",""):"";if(!validSecret(apiKey)){apiKey=randomHex(32);if(prefsOk)prefs.putString("apiKey",apiKey);}
 profileName=prefsOk?prefs.getString("profileName","فيمو"):"فيمو";
 if(profileName.equalsIgnoreCase("NUNO")||profileName=="نونو"){
  profileName="فيمو";if(prefsOk)prefs.putString("profileName",profileName);
 }
 staSsid=prefsOk?prefs.getString("staSsid",""):"";staPassword=prefsOk?prefs.getString("staPass",""):"";
 if(prefsOk&&prefs.isKey("wifi13")){JsonDocument w;if(!deserializeJson(w,prefs.getString("wifi13",""))){staSsid=w["ssid"]|"";staPassword=w["password"]|"";}}
 cloudUrl=prefsOk?prefs.getString("cloudUrl",""):"";cloudKey=prefsOk?prefs.getString("cloudKey",""):"";cloudDevice=prefsOk?prefs.getString("cloudDevice",""):"";cloudSecret=prefsOk?prefs.getString("cloudSecret",""):"";
 pendingAck=prefsOk?prefs.getString("pendingAck",""):"";lastShown=prefsOk?prefs.getString("lastShown",""):"";nudgeId=prefsOk?prefs.getString("nudge",""):"";touchCouple=prefsOk?prefs.getBool("touchCouple",false):false;
 focus.completed=prefsOk?prefs.getUInt("completed",0):0;focusMinutesTotal=prefsOk?prefs.getUInt("focusTotal",0):0;
 WiFi.persistent(false);WiFi.mode(WIFI_STA);if(!staSsid.isEmpty()){WiFi.begin(staSsid.c_str(),staPassword.c_str());applyRadioPower();}
 cloudJobs=xQueueCreate(1,sizeof(CloudJob));cloudResults=xQueueCreate(1,sizeof(CloudResult));
 if(!cloudJobs||!cloudResults||xTaskCreate(cloudWorker,"vimo-cloud",12288,nullptr,1,nullptr)!=pdPASS){Serial.println("Cloud worker unavailable");if(cloudJobs)vQueueDelete(cloudJobs);if(cloudResults)vQueueDelete(cloudResults);cloudJobs=cloudResults=nullptr;}
 Serial.printf("\nVIMO %s ESP32-C3 — phone setup over encrypted SoftAP (no Bluetooth)\n",FIRMWARE_VERSION);
}
void stateV1(){
 if(!authorizeDevice())return;updateFocus(millis());JsonDocument j;
 j["product"]="nuno";j["protocol_version"]=1;j["firmware"]=FIRMWARE_VERSION;j["hardware_id"]=hardwareId;
 j["profile"]["name"]=profileName;j["profile"]["personality"]=personality;
 j["display_ready"]=displayOk;j["clock_ready"]=clockValid();j["sleeping"]=screenSleeping||buttonPowerOffPending;
 j["screen_sleeping"]=screenSleeping;j["idle_stage"]=idleCompanion.stage();
 j["seconds_since_head_touch"]=idleCompanion.elapsed(millis())/1000;
 j["inbox"]["available"]=inboxMessage.available();j["inbox"]["pages"]=inboxMessage.count();j["timezone_offset_minutes"]=utcOffsetMinutes;
 j["lan_ip"]=WiFi.status()==WL_CONNECTED?WiFi.localIP().toString():"";j["rssi"]=WiFi.status()==WL_CONNECTED?WiFi.RSSI():0;
 JsonObject f=j["focus"].to<JsonObject>();f["id"]=focusId;f["title"]=focusTitle;f["status"]=focus.active()?(focus.paused?"paused":"running"):(focusCompleted?"completed":"idle");f["phase"]=focus.phase==nuno::Phase::Break?"break":"focus";f["remaining_seconds"]=(focus.remaining(millis())+999)/1000;f["duration_seconds"]=focus.phase==nuno::Phase::Break?focus.breakDuration/1000:focusDurationMs/1000;f["completed_total"]=focus.completed;f["focus_minutes_total"]=focusMinutesTotal;
 JsonArray a=j["routines"].to<JsonArray>();for(unsigned i=0;i<MAX_ROUTINES;++i){auto &r=routines[i];JsonObject v=a.add<JsonObject>();v["id"]=r.id.isEmpty()?String("00000000-0000-4000-8000-00000000000")+String(i):r.id;v["title"]=r.title.isEmpty()?r.label:r.title;v["minute"]=r.minute;v["days"]=r.days;v["enabled"]=r.enabled;v["action"]=r.action;}
 j["cloud"]["configured"]=validUuid(cloudDevice);j["cloud"]["http_status"]=cloudHttpStatus;j["cloud"]["last_success_age_seconds"]=lastCloudSuccess?int((millis()-lastCloudSuccess)/1000):-1;
 j["sound"]["enabled"]=soundEnabled;j["sound"]["active_buzzer"]=buzzerActive;j["sound"]["pin"]=BUZZER_PIN;j["sound"]["pwm_duty_percent"]=50;
 j["sound"]["idle_gentle_ms"]=IDLE_GENTLE_TONE_MS;j["sound"]["idle_strong_ms"]=IDLE_STRONG_TONE_MS;
 j["couple"]["paired"]=couplePaired;j["couple"]["touch_send"]=touchCouple;j["couple"]["pending"]=!nudgeId.isEmpty();j["couple"]["error"]=nudgeError;
 j["power"]["cpu_mhz"]=getCpuFrequencyMhz();j["power"]["tx_dbm"]=int(WiFi.getTxPower())/4.0;j["power"]["modem_sleep_requested"]=true;j["power"]["ap_enabled"]=apEnabled;j["power"]["free_heap"]=ESP.getFreeHeap();
 j["power"]["peripheral_switch_pin"]=PERIPHERAL_POWER_PIN;
 j["power"]["physical_peripheral_cut_available"]=PERIPHERAL_POWER_PIN>=0;
 jsonReply(200,j);
}
void timeV1(){if(!authorizeDevice())return;JsonDocument j;if(!readRequest(j))return;int64_t ms=j["epoch_ms"]|0LL;int o=j["timezone_offset_minutes"]|9999;if(ms<1704067200000LL||ms>4102444799000LL||o< -720||o>840){replyError(400,"invalid_input");return;}timeval tv{};tv.tv_sec=ms/1000;tv.tv_usec=(ms%1000)*1000;settimeofday(&tv,nullptr);if(prefsOk&&o!=utcOffsetMinutes)prefs.putInt("utcOffset",o);utcOffsetMinutes=o;replyOK();}
void profileV1(){if(!authorizeDevice())return;JsonDocument j;if(!readRequest(j))return;String n=j["name"]|"",p=j["personality"]|"";if(n.isEmpty()||n.length()>96||!validPersonality(p)){replyError(400,"invalid_input");return;}if(!prefsOk||!savePersonality(p)||prefs.putString("profileName",n)==0){replyError(500,"storage_unavailable");return;}profileName=n;replyOK();}
void focusV1(){if(!authorizeDevice())return;if(pairingActive()){replyError(409,"setup_active");return;}JsonDocument j;if(!readRequest(j))return;String action=j["action"]|"",id=j["request_id"]|"";if(!validUuid(id)){replyError(400,"invalid_input");return;}uint32_t now=millis();updateFocus(now);
 if(action=="start"){
  if(id==focusId){replyOK();return;}if(focus.active()){replyError(409,"busy");return;}
  int f=j["focus_seconds"]|0,b=j["break_seconds"]|-1;String title=j["title"]|"";
  if(f<60||f>7200||b<0||b>3600||f%60||b%60||title.length()>160){replyError(400,"invalid_input");return;}
  if(!displayOk){replyError(409,"display_unavailable");return;}focus.start(f*1000UL,b*1000UL,now);focusId=id;focusTitle=title;focusDurationMs=f*1000UL;focusCompleted=false;sleepPending=false;notificationDuration=0;beforeNotice();
  setScreenSleeping(false);buttonScreens.showFocus();facePreviewActive=false;
 }else{
  if(String(j["session_id"]|"")!=focusId){replyError(409,"session_mismatch");return;}
  if(action=="cancel"){focus.cancel();focusCompleted=false;}
  else if(action=="pause"&&focus.active()){if(!focus.paused)focus.togglePause(now);}
  else if(action=="resume"&&focus.active()){if(focus.paused)focus.togglePause(now);}
  else{replyError(409,"bad_transition");return;}
 }replyOK();
}
void expressionV1(){if(!authorizeDevice())return;JsonDocument j;if(!readRequest(j))return;String e=j["expression"]|"";
 if(e=="sleep"){requestSleep();}
 else if(e=="wake"){setScreenSleeping(false);buttonScreens.showFace();setTemporaryMood("happy",3500);}
 else if(e=="info")notifyScreen("LAN IP",WiFi.status()==WL_CONNECTED?WiFi.localIP().toString():"192.168.4.1",8000);
 else if(e=="smile"||e=="heart"||e=="blink"||e=="sad"||e=="angry"||e=="neutral"){setScreenSleeping(false);buttonScreens.showFace();facePreviewActive=false;notificationDuration=0;beforeNotice();setTemporaryMood(e=="heart"?"love":(e=="sad"||e=="angry"||e=="neutral")?e.c_str():"happy",4500);}
 else{replyError(400,"invalid_input");return;}replyOK();
}
void routinesV1(){if(!authorizeDevice())return;JsonDocument j;if(!readRequest(j))return;JsonArray a=j["routines"].as<JsonArray>();int o=j["timezone_offset_minutes"]|9999;
 if(a.isNull()||a.size()>MAX_ROUTINES||o< -720||o>840){replyError(400,"invalid_input");return;}
 Routine next[MAX_ROUTINES];JsonDocument saved;JsonArray rows=saved["routines"].to<JsonArray>();
 uint8_t test[nuno_oled::BodyBytes];
 for(unsigned i=0;i<MAX_ROUTINES;++i){JsonObject v=i<a.size()?a[i].as<JsonObject>():JsonObject();auto &r=next[i];
  if(i<a.size()){
   r.id=v["id"]|"";r.title=v["title"]|"";r.action=v["action"]|"notice";int m=v["minute"]|-1,d=v["days"]|0;
   if(!validUuid(r.id)||r.title.isEmpty()||r.title.length()>160||m<0||m>1439||d<1||d>127||!v["enabled"].is<bool>()||!(r.action=="water"||r.action=="wake"||r.action=="sleep"||r.action=="break"||r.action=="notice")){replyError(400,"invalid_input");return;}
   for(unsigned k=0;k<i;++k)if(next[k].id==r.id){replyError(400,"invalid_input");return;}
   r.minute=m;r.days=d;r.enabled=v["enabled"];r.bitmap=v["bitmap"]|"";if(!r.bitmap.isEmpty()&&!decodeFrame(r.bitmap.c_str(),test)){replyError(400,"invalid_input");return;}
   r.label=isAsciiLabel(r.title,18)?r.title:(r.action=="water"?"DRINK WATER":r.action=="sleep"?"REST TIME":r.action=="wake"?"GOOD MORNING":"TAKE A BREAK");
   for(auto &old:routines)if(old.id==r.id&&old.minute==r.minute)r.lastDay=old.lastDay;
  }else{r.enabled=false;r.label="REMINDER";r.id=newId();}
  JsonObject row=rows.add<JsonObject>();row["id"]=r.id;row["title"]=r.title;row["action"]=r.action;row["bitmap"]=r.bitmap;row["label"]=r.label;row["minute"]=r.minute;row["days"]=r.days;row["enabled"]=r.enabled;
 }
 String data;serializeJson(saved,data);if(!prefsOk||prefs.putBytes("routines12",data.c_str(),data.length()+1)!=data.length()+1){replyError(500,"storage_unavailable");return;}for(unsigned i=0;i<MAX_ROUTINES;++i)routines[i]=next[i];utcOffsetMinutes=o;prefs.putInt("utcOffset",o);replyOK();
}
void soundV1(){if(!authorizeDevice())return;JsonDocument j;if(!readRequest(j))return;if(!j["enabled"].is<bool>()||!j["active_buzzer"].is<bool>()){replyError(400,"invalid_input");return;}if(!prefsOk){replyError(503,"storage_unavailable");return;}soundOff();
 #if ESP_ARDUINO_VERSION_MAJOR >= 3
 if(buzzerAttached)ledcDetach(BUZZER_PIN);
 #else
 if(buzzerAttached)ledcDetachPin(BUZZER_PIN);
 #endif
 buzzerAttached=false;prefs.putBool("soundOn",j["enabled"]);prefs.putBool("buzzActive",j["active_buzzer"]);soundBegin();replyOK();}
void networkV1(){if(!authorizeDevice())return;replyError(410,"use_secure_setup");}

void clearCloudLocal(){inboxCloudId="";inboxMessage.clear();++cloudGeneration;cloudUrl=cloudKey=cloudDevice=cloudSecret="";nudgeId=pendingAck=lastShown="";touchCouple=couplePaired=false;beforeNotice();notificationDuration=0;for(const char* k:{"cloudUrl","cloudKey","cloudDevice","cloudSecret","nudge","pendingAck","lastShown","touchCouple"})prefs.remove(k);}
void cloudV1(){if(!authorizeDevice())return;JsonDocument j;if(!readRequest(j))return;String u=j["url"]|"",k=j["public_key"]|"",d=j["device_id"]|"",s=j["secret"]|"";if(!validCloudUrl(u)||!publicCloudKey(k)||!validUuid(d)||!validSecret(s)){replyError(400,"invalid_input");return;}if(!prefsOk){replyError(503,"storage_unavailable");return;}
 clearCloudLocal();if(!prefs.putString("cloudUrl",u)||!prefs.putString("cloudKey",k)||!prefs.putString("cloudDevice",d)||!prefs.putString("cloudSecret",s)){clearCloudLocal();replyError(500,"storage_unavailable");return;}cloudUrl=u;cloudKey=k;cloudDevice=d;cloudSecret=s;lastCloudAttempt=0;cloudBackoff=CLOUD_POLL_MS;replyOK();}
void registerConnectedRoutes(){
 server.on("/v1/discover",HTTP_POST,discoverV1);
 server.on("/v1/setup",HTTP_POST,[]{if(!authorizeDevice())return;if(focus.active()||sleepPending||buttonPowerOffPending||!displayOk){replyError(409,"busy");return;}requestPairing();replyOK();});
 server.on("/v1/state",HTTP_GET,stateV1);server.on("/v1/time",HTTP_POST,timeV1);server.on("/v1/profile",HTTP_PUT,profileV1);server.on("/v1/focus",HTTP_POST,focusV1);server.on("/v1/expression",HTTP_POST,expressionV1);server.on("/v1/routines",HTTP_PUT,routinesV1);server.on("/v1/network",HTTP_POST,networkV1);server.on("/v1/cloud",HTTP_PUT,cloudV1);
 server.on("/v1/cloud",HTTP_DELETE,[]{if(authorizeDevice()){clearCloudLocal();replyOK();}});
 server.on("/v1/message",HTTP_POST,[]{if(!authorizeDevice())return;JsonDocument j;if(!readRequest(j))return;String text=j["text"]|"";uint8_t frame[nuno_oled::BodyBytes];if(text.isEmpty()||text.length()>400||!decodeFrame(j["bitmap"].as<const char*>(),frame)){replyError(400,"invalid_input");return;}notifyScreen("MESSAGE",text,15000);lastMessage=text;messageUnread=true;notificationIsMessage=true;notificationHasBitmap=true;memcpy(messageBitmap,frame,sizeof(frame));saveLocalInbox();soundPlay(nuno_sound::Pattern::Message);replyOK();});
 server.on("/v1/sound",HTTP_PUT,soundV1);server.on("/v1/sound/test",HTTP_POST,[]{if(authorizeDevice()){soundPlay(nuno_sound::Pattern::Timer);replyOK();}});
 server.on("/v1/couple",HTTP_PUT,[]{if(!authorizeDevice())return;JsonDocument j;if(!readRequest(j))return;if(!j["touch_send"].is<bool>()||!prefsOk){replyError(400,"invalid_input");return;}touchCouple=j["touch_send"];prefs.putBool("touchCouple",touchCouple);replyOK();});
 server.on("/v1/couple/nudge",HTTP_POST,[]{if(!authorizeDevice())return;if(!couplePaired){replyError(409,"not_paired");return;}if(nudgeId.isEmpty()){nudgeId=newId();prefs.putString("nudge",nudgeId);lastCloudAttempt=0;}replyOK();});
}
