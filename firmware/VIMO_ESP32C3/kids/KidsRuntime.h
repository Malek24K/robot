#pragma once
// ESP adapter. Included once after Connected/WifiSetup/OtaUpdate in the sketch.
// Core games, codecs and policy stay portable and are tested on the host.
#if VIMO_KIDS_ENABLED
#include <mbedtls/md.h>
#include <nvs.h>
#include "KidsGames.h"
#include "KidsRecords.h"
#include "KidsSecurity.h"
#include "KidsDisplay.h"
#include "KidsWebPage.h"

namespace kids_runtime {
using namespace vimo_kids;
static Preferences store;
static Settings settings=defaultSettings(), pendingSettings=defaultSettings();
static Progress progress=initialProgress();
static BudgetState budget=initialBudget();
static Engine engine;
static Lease lease;
static PinThrottle throttle;
static bool ready=false,configured=false,active=false,storageFault=false;
static bool engineReady=false,enginePaused=true,dirty=false,pinScreen=false,pinError=false;
static char pinEntry[7]={},enrollCode[7]={};
static uint8_t pinCursor=0,pinDigit=0,enrollFailures=0;
static uint32_t enrollUntil=0,introUntil=0,breakUntil=0,lastTick=0,lastSave=0;
static uint32_t nvsWrites=0,frames=0,maxLoopGap=0,loopAt=0;
static uint32_t minimumHeap=UINT32_MAX,minimumLargestBlock=UINT32_MAX;
static uint32_t toneUntil=0,toneNext=0;
static String parentToken;
static uint32_t parentUntil=0;
static uint8_t savedDailyClaimed=0,savedStory=0,savedSecret=0;
static int32_t savedRewardDay=kUnknownDay;
enum class Reason:uint8_t {None,Storage,Clock,Bedtime,Limit,Break};
static Reason reason=Reason::None;
enum class JobKind:uint8_t {None,Enroll,Login,Physical,ChangeVerify,ChangeHash};
struct AuthJob {
  JobKind kind=JobKind::None;
  bool running=false,finished=false;
  int resultCode=0;
  const char* error="";
  String ticket,token;
  uint32_t started=0,finishedAt=0;
  int64_t epoch=0;int16_t offset=0;
  char newPin[7]={};
};
static AuthJob job;
static PinDerivation derivation;
static mbedtls_md_context_t hmacContext;
static bool hmacReady=false;

static bool alive(uint32_t until,uint32_t now){return until&&int32_t(now-until)<0;}
static void failStorage(){storageFault=true;active=true;reason=Reason::Storage;}
static bool putVerified(const char* key,const uint8_t* bytes,size_t size){
  uint8_t check[kSettingsBytes];
  if(!ready||size>sizeof(check)||store.putBytes(key,bytes,size)!=size||
      store.getBytesLength(key)!=size||store.getBytes(key,check,size)!=size||
      !constantEqual(bytes,check,size)){failStorage();return false;}
  ++nvsWrites;return true;
}
static bool saveSettings(const Settings& value){
  uint8_t bytes[kSettingsBytes];const size_t n=encodeSettings(value,bytes,sizeof(bytes));
  if(n!=kSettingsBytes){failStorage();return false;}
  return putVerified("cfg1",bytes,n);
}
static bool saveProgress(){
  uint8_t bytes[kProgressBytes];const size_t n=encodeProgress(progress,budget,bytes,sizeof(bytes));
  if(n!=kProgressBytes){failStorage();return false;}
  if(!putVerified("progress1",bytes,n))return false;
  dirty=false;lastSave=millis();savedDailyClaimed=progress.dailyClaimed;
  savedRewardDay=progress.lastRewardDay;savedStory=progress.storyChapter;savedSecret=progress.secretUnlocked;
  return true;
}
static bool saveLock(bool locked){
  if(!ready||store.putBool("lock",locked)!=1||store.getBool("lock",!locked)!=locked){failStorage();return false;}
  ++nvsWrites;return true;
}
static bool saveFailures(uint8_t failures){
  if(!ready||store.putUChar("fail",failures)!=1||store.getUChar("fail",255)!=failures){failStorage();return false;}
  ++nvsWrites;return true;
}
static void pauseEngine(uint32_t now){
  if(engineReady&&!enginePaused){engine.pause(now);enginePaused=true;}
}
static void resumeEngine(uint32_t now){
  if(engineReady&&enginePaused){engine.resume(now);enginePaused=false;}
}
static void clearPinEntry(){wipe(pinEntry,sizeof(pinEntry));pinCursor=pinDigit=0;}
static void silence(){toneUntil=0;toneNext=0;soundOff();}
static void playTone(uint16_t hz,uint16_t duration,uint32_t now){
  if(!active||storageFault||!settings.soundLevel||!soundEnabled||buzzerActive||
      buttonPowerOffPending||!buzzerAttached||(!alive(introUntil,now)&&reason!=Reason::None))return;
  if(alive(toneNext,now)||alive(toneUntil,now))return;
  hz=hz<350?350:hz>1800?1800:hz;duration=duration>180?180:duration;
  if(!duration)return;
  soundWrite(hz);
  // Arduino-ESP32 2.x ledcWriteTone configures 10-bit resolution. 32/64
  // cap duty to 3.125/6.25%; this is not a calibrated sound-pressure limit.
  #if ESP_ARDUINO_VERSION_MAJOR >= 3
  ledcWrite(BUZZER_PIN,settings.soundLevel==1?32:64);
  #else
  ledcWrite(0,settings.soundLevel==1?32:64);
  #endif
  toneUntil=now+duration;if(!toneUntil)toneUntil=1;toneNext=toneUntil+80;
}
static void initEngine(uint32_t now){
  engine.init(progress,settings.age,esp_random(),now);engineReady=true;enginePaused=false;
}
static bool enter(uint32_t now){
  if(!configured||storageFault||!displayOk||focus.active()||pairingActive()||otaBusy()||
      sleepPending||buttonPowerOffPending)return false;
  if(active)return true;
  if(!saveLock(true))return false;
  active=true;pinScreen=false;clearPinEntry();lease.clear();breakUntil=0;
  initEngine(now);pauseEngine(now);introUntil=now+1100;lastTick=now;
  // The supplied 1.6 normal mode has no separate focus/gesture editor.
  // calibrateTouch() below resets its existing parser and consumes held input.
  facePreviewActive=false;
  notificationDuration=0;notificationIsMessage=false;cloudShowing=false;shownId="";
  // Discard results from work scheduled before entry. Let that one queued or
  // in-flight request finish: clearing its queue without clearing the worker's
  // busy state would permanently stall normal cloud polling after parent exit.
  ++cloudGeneration;
  setScreenSleeping(false);calibrateTouch();powerButton.reset(digitalRead(BUTTON_PIN)==LOW,now,true);
  silence();playTone(523,120,now);return true;
}
static bool leave(uint32_t now){
  if(storageFault)return false;
  if(configured&&!saveProgress())return false;
  if(!saveLock(false))return false;
  active=false;pinScreen=false;clearPinEntry();introUntil=breakUntil=0;lease.clear();reason=Reason::None;
  if(engineReady)engine.exit();engineReady=false;enginePaused=true;silence();
  setScreenSleeping(false);buttonScreens.showFace();calibrateTouch();
  powerButton.reset(digitalRead(BUTTON_PIN)==LOW,now,true);lastInteraction=now;idleCompanion.touch(now);
  ++cloudGeneration;return true;
}
static void setClock(int64_t ms,int16_t offset){
  timeval tv={};tv.tv_sec=ms/1000;tv.tv_usec=(ms%1000)*1000;settimeofday(&tv,nullptr);
  if(prefsOk&&offset!=utcOffsetMinutes)prefs.putInt("utcOffset",offset);
  utcOffsetMinutes=offset;
}
static bool home(){return requireHomeRequest();}
static bool parent(){
  if(!home())return false;
  const String token=server.header("X-Kids-Session");
  if(token.length()!=32||parentToken.length()!=32||!alive(parentUntil,millis())||
     !constantEqual((const uint8_t*)token.c_str(),(const uint8_t*)parentToken.c_str(),32)){
    replyError(401,"parent_login_required");return false;
  }return true;
}
static void mintSession(uint32_t now){parentToken=randomHex(16);parentUntil=now+600000;job.token=parentToken;}
static bool readTime(const JsonDocument& j,int64_t& epoch,int16_t& offset){
  if(!j["epoch_ms"].is<int64_t>()||!j["timezone_offset_minutes"].is<int>())return false;
  epoch=j["epoch_ms"].as<int64_t>();const int z=j["timezone_offset_minutes"].as<int>();
  if(epoch<1704067200000LL||epoch>4102444799000LL||z< -720||z>840)return false;
  offset=int16_t(z);return true;
}
static bool decodeName(const char* value,uint8_t out[256]){
  if(!value||strlen(value)!=344)return false;size_t written=0;
  return !mbedtls_base64_decode(out,256,&written,(const uint8_t*)value,344)&&written==256;
}
static bool parseSettings(const JsonDocument& j,Settings& value,bool first){
  if(!j["name"].is<const char*>()||!j["age"].is<int>()||!j["language"].is<const char*>())return false;
  String name=j["name"].as<String>();name.trim();
  if(name.isEmpty()||name.length()>48||strchr(name.c_str(),'\n')||strchr(name.c_str(),'\r'))return false;
  for(size_t i=0;i<name.length();++i)if(uint8_t(name[i])<32||uint8_t(name[i])==127)return false;
  const int age=j["age"].as<int>();if(age<1||age>14)return false;
  const String language=j["language"].as<String>();if(language!="ar"&&language!="en")return false;
  memset(value.name,0,sizeof(value.name));memcpy(value.name,name.c_str(),name.length());
  value.age=uint8_t(age);value.language=language=="ar"?1:0;
  if(!decodeName(j["name_bitmap"].as<const char*>(),value.nameBitmap))return false;
  if(!first||j.containsKey("daily_minutes")){
    if(!j["daily_minutes"].is<unsigned>()||!j["break_minutes"].is<unsigned>()||
       !j["bedtime_enabled"].is<bool>()||!j["bedtime_start"].is<unsigned>()||
       !j["bedtime_end"].is<unsigned>()||!j["sound_level"].is<unsigned>())return false;
    const unsigned daily=j["daily_minutes"],br=j["break_minutes"],start=j["bedtime_start"],end=j["bedtime_end"],sound=j["sound_level"];
    if(daily<15||daily>1440||br<30||br>45||start>=1440||end>=1440||sound>2)return false;
    value.dailyMinutes=daily;value.breakMinutes=br;value.bedtimeStart=start;value.bedtimeEnd=end;
    value.bedtimeEnabled=j["bedtime_enabled"].as<bool>();value.soundLevel=sound;
  }
  return settingsValid(value);
}
static bool hmac(const uint8_t* bytes,size_t length,uint8_t* out,void*){
  return hmacReady&&!mbedtls_md_hmac_reset(&hmacContext)&&
    !mbedtls_md_hmac_update(&hmacContext,bytes,length)&&!mbedtls_md_hmac_finish(&hmacContext,out);
}
static void freeCrypto(){
  derivation.clear();if(hmacReady)mbedtls_md_free(&hmacContext);hmacReady=false;
}
static bool beginDerivation(const char* pin,const uint8_t salt[16]){
  freeCrypto();mbedtls_md_init(&hmacContext);
  const mbedtls_md_info_t* info=mbedtls_md_info_from_type(MBEDTLS_MD_SHA256);
  if(!info||mbedtls_md_setup(&hmacContext,info,1)){mbedtls_md_free(&hmacContext);return false;}
  hmacReady=true;
  if(mbedtls_md_hmac_starts(&hmacContext,(const uint8_t*)pin,6)){freeCrypto();return false;}
  return derivation.begin(salt,12000,hmac,nullptr);
}
static void finishJob(int code,const char* error,uint32_t now){
  freeCrypto();wipe(job.newPin,sizeof(job.newPin));job.running=false;job.finished=true;
  job.resultCode=code;job.error=error;job.finishedAt=now;
}
static bool refreshThrottle(uint32_t now){
  if(throttle.cooldownExpired(now)){
    if(!saveFailures(0))return false;throttle.clear();
  }
  return !storageFault;
}
static bool startJob(JobKind kind,const char* pin,uint32_t now){
  if(job.running||storageFault||!validPin(pin)||!refreshThrottle(now)||!throttle.mayAttempt(now))return false;
  freeCrypto();job=AuthJob();job.kind=kind;job.started=now;job.ticket=randomHex(16);
  throttle.beginAttempt(now);
  const uint8_t* salt=kind==JobKind::Enroll?pendingSettings.salt:settings.salt;
  if(!beginDerivation(pin,salt)){finishJob(503,"crypto_unavailable",now);return false;}
  job.running=true;return true;
}
static void pendingReply(){JsonDocument out;out["ok"]=true;out["pending"]=true;out["request_id"]=job.ticket;jsonReply(202,out);}
static void jobRejected(){
  if(storageFault){replyError(503,"storage_unavailable");return;}
  if(job.running){replyError(409,"authentication_in_progress");return;}
  JsonDocument out;out["ok"]=false;out["error"]="try_later";
  out["retry_after_seconds"]=max(uint32_t(1),throttle.remainingSeconds(millis()));jsonReply(429,out);
}
static void tickAuth(uint32_t now){
  if(!job.running)return;
  if(uint32_t(now-job.started)>30000){finishJob(503,"authentication_timeout",now);return;}
  const auto state=derivation.step();
  if(state==PinDerivation::State::Error){finishJob(503,"crypto_unavailable",now);return;}
  if(state!=PinDerivation::State::Done)return;
  const bool creates=job.kind==JobKind::Enroll||job.kind==JobKind::ChangeHash;
  if(!creates&&!constantEqual(derivation.result(),settings.pinHash,32)){
    throttle.failed(now);if(!saveFailures(throttle.failures())){finishJob(503,"storage_unavailable",now);return;}
    pinError=true;clearPinEntry();finishJob(401,"incorrect_pin",now);return;
  }
  if(job.kind==JobKind::ChangeVerify){
    esp_fill_random(pendingSettings.salt,sizeof(pendingSettings.salt));
    job.kind=JobKind::ChangeHash;
    if(!beginDerivation(job.newPin,pendingSettings.salt)){finishJob(503,"crypto_unavailable",now);return;}
    wipe(job.newPin,sizeof(job.newPin));return;
  }
  if(creates){
    memcpy(pendingSettings.pinHash,derivation.result(),32);
    if(job.kind==JobKind::Enroll){
      progress=initialProgress();budget=initialBudget();
      if(!saveProgress()){finishJob(503,"storage_unavailable",now);return;}
    }
    if(!saveSettings(pendingSettings)){finishJob(503,"storage_unavailable",now);return;}
    settings=pendingSettings;configured=true;
  }
  if(throttle.failures()&&!saveFailures(0)){finishJob(503,"storage_unavailable",now);return;}
  throttle.clear();pinError=false;
  if(job.kind==JobKind::Enroll){
    setClock(job.epoch,job.offset);enrollUntil=0;wipe(enrollCode,sizeof(enrollCode));
    if(!enter(now)){finishJob(storageFault?503:409,storageFault?"storage_unavailable":"robot_busy",now);return;}
    mintSession(now);
  }else if(job.kind==JobKind::Physical){
    if(!leave(now)){finishJob(503,"storage_unavailable",now);return;}
  }else mintSession(now);
  finishJob(200,"",now);
}
static void openPin(uint32_t now){
  if(!active||!configured||storageFault)return;
  pinScreen=true;pinError=false;clearPinEntry();pauseEngine(now);silence();
}
static void updateReason(uint32_t now){
  reason=Reason::None;
  if(storageFault){reason=Reason::Storage;return;}
  if(!active||!configured)return;
  const int64_t epoch=time(nullptr);
  const bool valid=validEpoch(epoch);
  if(valid){
    BudgetState old=budget;
    if(advanceDay(budget,localDay(epoch,utcOffsetMinutes))){
      lease.clear();engine.setDay(budget.day);dirty=true;
      if(!saveProgress()){budget=old;reason=Reason::Storage;return;}
    }
    // Re-entering or rebooting on the same day must also confirm the engine's
    // clock, without resetting counters or granting another daily reward.
    if(localDay(epoch,utcOffsetMinutes)==budget.day)engine.setDay(budget.day);
  }
  if(settings.bedtimeEnabled&&!valid){reason=Reason::Clock;return;}
  if(settings.bedtimeEnabled&&bedtime(localMinute(epoch,utcOffsetMinutes),settings.bedtimeStart,settings.bedtimeEnd)){
    reason=Reason::Bedtime;return;
  }
  if(!lease.remainingMs()&&!availableSeconds(budget,settings.dailyMinutes)){reason=Reason::Limit;return;}
  if(breakUntil){
    if(alive(breakUntil,now)){reason=Reason::Break;return;}
    budget.breakPrepaidSeconds=0;
    if(!saveProgress()){reason=Reason::Storage;return;}breakUntil=0;
  }
  if(!lease.remainingMs()&&budget.breakPrepaidSeconds>=uint32_t(settings.breakMinutes)*60){
    breakUntil=now+kBreakSeconds*1000;reason=Reason::Break;return;
  }
  if(pinScreen||alive(introUntil,now))return;
  if(!lease.remainingMs()){
    const BudgetState before=budget;const uint32_t reserved=reserveLease(budget,settings.dailyMinutes);
    if(!reserved){reason=Reason::Limit;return;}
    if(!saveProgress()){budget=before;reason=Reason::Storage;return;}
    lease.grant(reserved);
  }
}
static const char* reasonName(){
  switch(reason){case Reason::Storage:return "storage";case Reason::Clock:return "clock_required";
    case Reason::Bedtime:return "bedtime";case Reason::Limit:return "daily_limit";
    case Reason::Break:return "break";default:return "none";}
}
static void writeSettings(JsonDocument& j){
  JsonObject s=j["settings"].to<JsonObject>();s["name"]=settings.name;s["age"]=settings.age;
  s["language"]=settings.language?"ar":"en";s["daily_minutes"]=settings.dailyMinutes;
  s["break_minutes"]=settings.breakMinutes;s["bedtime_enabled"]=settings.bedtimeEnabled;
  s["bedtime_start"]=settings.bedtimeStart;s["bedtime_end"]=settings.bedtimeEnd;s["sound_level"]=settings.soundLevel;
  j["active"]=active;j["locked_reason"]=reasonName();
  j["remaining_seconds"]=availableSeconds(budget,settings.dailyMinutes)+(lease.remainingMs()+999)/1000;
  j["progress"]["xp"]=progress.xp;j["progress"]["level"]=progress.level;
  j["progress"]["badges"]=progress.badges;j["progress"]["chapter"]=progress.storyChapter;
  j["passive_buzzer"]=!buzzerActive;j["break_duration_seconds"]=kBreakSeconds;
}
} // namespace kids_runtime

bool kidsActive(){return kids_runtime::active;}
bool kidsCapturingInput(){return kidsActive()||kids_runtime::alive(kids_runtime::enrollUntil,millis())||
  (kids_runtime::job.running&&kids_runtime::job.kind==kids_runtime::JobKind::Enroll);}
bool kidsGateMutation(){
  if(!kidsCapturingInput()||server.method()==HTTP_GET||server.uri().startsWith("/v1/kids/"))return true;
  replyError(423,"kids_parent_exit_required");return false;
}
void kidsBegin(){
  using namespace kids_runtime;
  lastTick=millis();mbedtls_md_init(&hmacContext);
  // Do not allocate a namespace or change normal behavior before first use.
  nvs_handle_t probe=0;const esp_err_t found=nvs_open("vimo_kids",NVS_READONLY,&probe);
  if(found==ESP_ERR_NVS_NOT_FOUND)return;
  if(found!=ESP_OK){failStorage();return;}nvs_close(probe);
  ready=store.begin("vimo_kids",false);
  if(!ready){failStorage();return;}
  const bool hasCfg=store.isKey("cfg1"),locked=store.getBool("lock",false);
  active=locked;
  if(!hasCfg){if(locked)failStorage();return;}
  uint8_t cfgBytes[kSettingsBytes],progressBytes[kProgressBytes];
  if(store.getBytesLength("cfg1")!=sizeof(cfgBytes)||store.getBytes("cfg1",cfgBytes,sizeof(cfgBytes))!=sizeof(cfgBytes)||
     !decodeSettings(cfgBytes,sizeof(cfgBytes),settings)||
     store.getBytesLength("progress1")!=sizeof(progressBytes)||store.getBytes("progress1",progressBytes,sizeof(progressBytes))!=sizeof(progressBytes)||
     !decodeProgress(progressBytes,sizeof(progressBytes),progress,budget)){failStorage();return;}
  configured=true;const uint8_t failed=store.getUChar("fail",0);
  // A complete profile with a missing lock record is recovered conservatively.
  if(!store.isKey("lock")){active=true;if(!saveLock(true))return;}
  if(failed>5){failStorage();return;}
  throttle.restore(failed,millis());savedDailyClaimed=progress.dailyClaimed;savedRewardDay=progress.lastRewardDay;
  savedStory=progress.storyChapter;savedSecret=progress.secretUnlocked;
  if(active){initEngine(millis());pauseEngine(millis());introUntil=millis()+1100;}
}
void kidsRequestEntry(uint32_t now){
  using namespace kids_runtime;
  if(job.running)return;
  if(active){openPin(now);return;}
  if(storageFault||focus.active()||pairingActive()||otaBusy()||!displayOk)return;
  if(configured){enter(now);return;}
  if(!ready){
    ready=store.begin("vimo_kids",false);
    if(!ready){notifyScreen("KIDS UNAVAILABLE","NVS storage is full",5000);return;}
  }
  snprintf(enrollCode,sizeof(enrollCode),"%06lu",(unsigned long)(esp_random()%1000000));
  enrollUntil=now+180000;enrollFailures=0;setScreenSleeping(false);
}
bool kidsInput(bool head,bool held,uint32_t now){
  using namespace kids_runtime;
  if(!kidsCapturingInput())return false;
  if(!active){if(held&&!job.running){enrollUntil=0;wipe(enrollCode,sizeof(enrollCode));}return true;}
  if(storageFault)return true;
  if(pinScreen){
    if(job.running&&job.kind==JobKind::Physical)return true;
    if(held){
      if(pinCursor){pinEntry[--pinCursor]=0;pinDigit=0;}else{pinScreen=false;pinError=false;}
      return true;
    }
    if(!head){pinDigit=(pinDigit+1)%10;pinError=false;return true;}
    if(!refreshThrottle(now)||!throttle.mayAttempt(now))return true;
    if(pinCursor<6){pinEntry[pinCursor++]='0'+pinDigit;pinEntry[pinCursor]=0;pinDigit=0;}
    if(pinCursor==6){
      if(!startJob(JobKind::Physical,pinEntry,now))pinError=true;
      wipe(pinEntry,sizeof(pinEntry));if(!job.running)pinCursor=0;
    }
    return true;
  }
  if(reason!=Reason::None){openPin(now);return true;}
  if(alive(introUntil,now))return true;
  engine.onInput(held?Input::Back:head?Input::Touch:Input::Button,now);
  if(engine.takeRequest()==Request::Parents)openPin(now);
  if(engine.takeDirty())dirty=true;
  return true;
}
void kidsSaveBeforeSleep(){
  using namespace kids_runtime;if(configured&&active&&!storageFault)saveProgress();
}
void kidsTick(uint32_t now){
  using namespace kids_runtime;
  if(loopAt){const uint32_t gap=now-loopAt;if(gap>maxLoopGap)maxLoopGap=gap;}loopAt=now;
  const uint32_t heap=ESP.getFreeHeap();if(heap<minimumHeap)minimumHeap=heap;
  const uint32_t largest=heap_caps_get_largest_free_block(MALLOC_CAP_8BIT);if(largest<minimumLargestBlock)minimumLargestBlock=largest;
  tickAuth(now);
  if(job.finished&&uint32_t(now-job.finishedAt)>45000){job=AuthJob();}
  if(parentToken.length()&&!alive(parentUntil,now)){parentToken="";parentUntil=0;}
  if(enrollUntil&&!alive(enrollUntil,now)){enrollUntil=0;wipe(enrollCode,sizeof(enrollCode));}
  if(toneUntil&&!alive(toneUntil,now)){toneUntil=0;soundWrite(0);}
  const uint32_t delta=now-lastTick;lastTick=now;
  if(!active)return;
  if(reason==Reason::None&&!pinScreen&&!alive(introUntil,now))lease.consume(delta);
  updateReason(now);
  const bool blocked=storageFault||pinScreen||reason!=Reason::None||alive(introUntil,now)||otaBusy()||pairingActive()||buttonPowerOffPending;
  if(blocked){
    pauseEngine(now);
    if(!alive(introUntil,now))silence();
    else{const uint32_t elapsed=1100-(introUntil-now);if(elapsed>=350&&elapsed<550)playTone(659,120,now);if(elapsed>=700&&elapsed<900)playTone(784,150,now);}
  }else if(engineReady){
    resumeEngine(now);engine.update(now);
    if(engine.takeDirty())dirty=true;
    const Tone value=engine.takeTone();if(value.hz)playTone(value.hz,value.durationMs,now);
    if(engine.takeRequest()==Request::Parents)openPin(now);
  }
  if(dirty&&!storageFault&&(progress.dailyClaimed!=savedDailyClaimed||progress.lastRewardDay!=savedRewardDay||
      progress.storyChapter!=savedStory||progress.secretUnlocked!=savedSecret||uint32_t(now-lastSave)>=120000))saveProgress();
}
bool kidsDraw(uint32_t now){
  using namespace kids_runtime;
  if(!kidsCapturingInput())return false;
  oled.clearDisplay();Overlay overlay={};bool show=true;
  if(storageFault)overlay.kind=OverlayKind::StorageError;
  else if(!active&&job.running){overlay.kind=OverlayKind::Busy;}
  else if(!active){overlay.kind=OverlayKind::Enroll;overlay.code=enrollCode;}
  else if(pinScreen){
    const uint32_t cooldown=throttle.remainingSeconds(now);
    overlay.kind=cooldown?OverlayKind::Cooldown:OverlayKind::Pin;
    overlay.entered=pinCursor;overlay.cursor=pinCursor;overlay.digit=pinDigit;
    overlay.revealDigit=pinCursor<6;overlay.remainingSeconds=cooldown;overlay.error=pinError;
  }else if(alive(introUntil,now)){overlay.kind=OverlayKind::Entry;overlay.nameBitmap=settings.nameBitmap;}
  else if(reason==Reason::Clock)overlay.kind=OverlayKind::ClockRequired;
  else if(reason==Reason::Bedtime){overlay.kind=OverlayKind::Bedtime;overlay.minutes=settings.bedtimeEnd;}
  else if(reason==Reason::Limit)overlay.kind=OverlayKind::DailyLimit;
  else if(reason==Reason::Break){overlay.kind=OverlayKind::Break;overlay.remainingSeconds=(breakUntil-now+999)/1000;}
  else show=false;
  if(show)drawOverlay(oled,overlay,settings.language!=0,now);
  else{View view={};engine.draw(view);drawKids(oled,view,settings.language!=0,now);}
  oled.display();++frames;return true;
}
void kidsRegisterRoutes(){
  using namespace kids_runtime;
  server.on("/kids",HTTP_GET,[]{if(!home())return;server.sendHeader("Cache-Control","no-store");server.sendHeader("X-Content-Type-Options","nosniff");server.send_P(200,"text/html; charset=utf-8",KIDS_PARENT_PAGE);});
  server.on("/v1/kids/status",HTTP_GET,[]{if(!home())return;JsonDocument j;j["ok"]=true;j["configured"]=configured;j["active"]=active;j["parent_window"]=alive(enrollUntil,millis());j["locked_reason"]=reasonName();jsonReply(200,j);});
  server.on("/v1/kids/enroll",HTTP_POST,[]{
    if(!home()||!allowWrite())return;if(configured){replyError(409,"already_configured");return;}
    if(job.running){replyError(409,"authentication_in_progress");return;}
    const uint32_t now=millis();if(!alive(enrollUntil,now)||storageFault){replyError(storageFault?503:403,storageFault?"storage_unavailable":"physical_setup_required");return;}
    JsonDocument j;if(!readRequest(j))return;
    const char* code=j["code"]|"";const char* pin=j["pin"]|"";
    if(strlen(code)!=6||!constantEqual((const uint8_t*)code,(const uint8_t*)enrollCode,6)){
      if(++enrollFailures>=5){enrollUntil=0;wipe(enrollCode,sizeof(enrollCode));}replyError(403,"incorrect_setup_code");return;
    }
    int64_t epoch;int16_t offset;pendingSettings=defaultSettings();
    if(!validPin(pin)||!readTime(j,epoch,offset)||!parseSettings(j,pendingSettings,true)){replyError(400,"invalid_input");return;}
    esp_fill_random(pendingSettings.salt,sizeof(pendingSettings.salt));
    if(!startJob(JobKind::Enroll,pin,now)){jobRejected();return;}
    job.epoch=epoch;job.offset=offset;enrollUntil=0;wipe(enrollCode,sizeof(enrollCode));pendingReply();
  });
  server.on("/v1/kids/login",HTTP_POST,[]{
    if(!home()||!allowWrite())return;if(!configured){replyError(409,"not_configured");return;}
    JsonDocument j;if(!readRequest(j))return;const char* pin=j["pin"]|"";
    if(!validPin(pin)){replyError(400,"six_digit_pin_required");return;}
    if(!startJob(JobKind::Login,pin,millis())){jobRejected();return;}pendingReply();
  });
  server.on("/v1/kids/auth",HTTP_GET,[]{
    if(!home())return;const String id=server.arg("request_id");
    if(id.length()!=32||job.ticket.length()!=32||!constantEqual((const uint8_t*)id.c_str(),(const uint8_t*)job.ticket.c_str(),32)){replyError(404,"request_not_found");return;}
    if(job.running){pendingReply();return;}
    if(!job.finished){replyError(404,"request_not_found");return;}
    if(job.resultCode!=200){replyError(job.resultCode,job.error);return;}
    JsonDocument j;j["ok"]=true;j["pending"]=false;
    if(job.token.length()){j["token"]=job.token;j["expires_seconds"]=600;}jsonReply(200,j);
  });
  server.on("/v1/kids/settings",HTTP_GET,[]{if(!parent())return;JsonDocument j;j["ok"]=true;writeSettings(j);jsonReply(200,j);});
  server.on("/v1/kids/settings",HTTP_PUT,[]{
    if(!parent()||!allowWrite())return;JsonDocument j;if(!readRequest(j))return;
    if(job.running){replyError(409,"authentication_in_progress");return;}
    Settings value=settings;if(!parseSettings(j,value,false)){replyError(400,"invalid_input");return;}
    if(!saveSettings(value)){replyError(503,"storage_unavailable");return;}settings=value;
    lease.clear();silence();if(active){initEngine(millis());pauseEngine(millis());}replyOK();
  });
  server.on("/v1/kids/pin",HTTP_POST,[]{
    if(!parent()||!allowWrite())return;JsonDocument j;if(!readRequest(j))return;
    if(job.running){replyError(409,"authentication_in_progress");return;}
    const char* current=j["current_pin"]|"",*next=j["new_pin"]|"";
    if(!validPin(current)||!validPin(next)){replyError(400,"six_digit_pin_required");return;}
    pendingSettings=settings;if(!startJob(JobKind::ChangeVerify,current,millis())){jobRejected();return;}
    memcpy(job.newPin,next,7);pendingReply();
  });
  server.on("/v1/kids/exit",HTTP_POST,[]{if(!parent()||!allowWrite())return;if(job.running){replyError(409,"authentication_in_progress");return;}if(!leave(millis())){replyError(503,"storage_unavailable");return;}replyOK();});
  server.on("/v1/kids/enter",HTTP_POST,[]{if(!parent()||!allowWrite())return;if(!enter(millis())){replyError(storageFault?503:409,storageFault?"storage_unavailable":"robot_busy");return;}replyOK();});
  server.on("/v1/kids/time",HTTP_POST,[]{
    if(!parent()||!allowWrite())return;JsonDocument j;if(!readRequest(j))return;int64_t epoch;int16_t offset;
    if(!readTime(j,epoch,offset)){replyError(400,"invalid_input");return;}setClock(epoch,offset);replyOK();
  });
  server.on("/v1/kids/logout",HTTP_POST,[]{
    if(!parent()||!allowWrite())return;
    // A pending PIN change/login must not recreate a session after logout.
    freeCrypto();wipe(job.newPin,sizeof(job.newPin));job=AuthJob();clearPinEntry();
    parentToken="";parentUntil=0;replyOK();
  });
  server.on("/v1/kids/diagnostics",HTTP_GET,[]{
    if(!authorizeDevice())return;JsonDocument j;j["ok"]=true;j["uptime_ms"]=millis();j["free_heap"]=ESP.getFreeHeap();
    j["minimum_heap"]=minimumHeap;j["largest_free_block"]=heap_caps_get_largest_free_block(MALLOC_CAP_8BIT);
    j["minimum_largest_free_block"]=minimumLargestBlock;j["max_loop_gap_ms"]=maxLoopGap;
    j["kids_frames"]=frames;j["nvs_writes"]=nvsWrites;j["active"]=active;j["locked_reason"]=reasonName();
    jsonReply(200,j);
  });
}
#else
bool kidsActive(){return false;}
bool kidsCapturingInput(){return false;}
bool kidsGateMutation(){return true;}
void kidsBegin(){}
void kidsRequestEntry(uint32_t){}
bool kidsInput(bool,bool,uint32_t){return false;}
void kidsSaveBeforeSleep(){}
void kidsTick(uint32_t){}
bool kidsDraw(uint32_t){return false;}
void kidsRegisterRoutes(){}
#endif
