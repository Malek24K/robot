#include "runtime_host.h"
#include <stdexcept>
#include "runtime_shared.inc" // Generated directly from current .ino/Connected.h.
#define time runtimeTime
#define settimeofday runtimeSettimeofday
#include "../../VIMO_ESP32C3/kids/KidsRuntime.h"
#undef time
#undef settimeofday

using namespace vimo_kids;
namespace kr=kids_runtime;
namespace host=runtime_host;
static const int64_t kNoon=1704110400000LL;
static const char* kPin="246810";
static unsigned checks=0;
static void check(bool value,const char* name){++checks;if(!value)throw std::runtime_error(name);}
static void tick(uint32_t delta=10){host::now+=delta;kidsTick(host::now);}
static JsonDocument response(){JsonDocument j;check(!deserializeJson(j,server.response.c_str()),"response is JSON");return j;}
static int call(HTTPMethod method,const char* path,const JsonDocument* body=nullptr,const String& token=""){
  server.prepare(method,path,body,token);server.invoke();return server.code;
}
static JsonDocument pinBody(const char* pin){JsonDocument j;j["pin"]=pin;return j;}
static void pumpAuth(){
  for(unsigned i=0;i<1100&&kr::job.running;++i)tick();
  check(!kr::job.running&&kr::job.finished,"asynchronous auth finishes within its budget");
}
static String pollAuth(const String& ticket,int expected=200){
  server.prepare(HTTP_GET,"/v1/kids/auth");server.args["request_id"]=ticket;server.invoke();
  check(server.code==expected,"auth polling returns expected status");
  return expected==200?response()["token"].as<String>():String();
}
static String login(const char* pin=kPin,int expected=200){
  tick(1010);JsonDocument j=pinBody(pin);
  check(call(HTTP_POST,"/v1/kids/login",&j)==202,"login starts asynchronously");
  const String ticket=response()["request_id"].as<String>();
  check(ticket.length()==32,"auth ticket is bounded and random-shaped");
  pumpAuth();return pollAuth(ticket,expected);
}
static void resetVolatile(bool clockValid){
  kr::freeCrypto();kr::settings=defaultSettings();kr::pendingSettings=defaultSettings();
  kr::progress=initialProgress();kr::budget=initialBudget();kr::engine=Engine();
  kr::lease=Lease();kr::throttle=PinThrottle();kr::store=Preferences();
  kr::ready=kr::configured=kr::active=kr::storageFault=false;
  kr::engineReady=false;kr::enginePaused=true;kr::dirty=kr::pinScreen=kr::pinError=false;
  memset(kr::pinEntry,0,sizeof(kr::pinEntry));memset(kr::enrollCode,0,sizeof(kr::enrollCode));
  kr::pinCursor=kr::pinDigit=kr::enrollFailures=0;
  kr::enrollUntil=kr::introUntil=kr::breakUntil=kr::lastTick=kr::lastSave=0;
  kr::toneUntil=kr::toneNext=0;kr::parentToken="";kr::parentUntil=0;
  kr::savedDailyClaimed=kr::savedStory=kr::savedSecret=0;kr::savedRewardDay=kUnknownDay;
  kr::reason=kr::Reason::None;kr::job=kr::AuthJob();
  host::now=100;host::clockAt=100;host::clockMs=clockValid?kNoon:0;
  host::pairing=false;host::ota=false;focus.on=false;
  host::failOpen=false;host::failWriteKey.clear();host::cutAfterKey.clear();
  utcOffsetMinutes=prefs.getInt("utcOffset",0);
  kidsBegin();
}
static void seed(bool locked=true,uint32_t prepaid=0,uint32_t breakPrepaid=0){
  kr::ready=kr::store.begin("vimo_kids",false);kr::settings=defaultSettings();
  strcpy(kr::settings.name,"Test child");kr::settings.language=0;
  for(unsigned i=0;i<16;++i)kr::settings.salt[i]=uint8_t(i);
  check(PKCS5_PBKDF2_HMAC(kPin,6,kr::settings.salt,16,12000,EVP_sha256(),32,kr::settings.pinHash)==1,"independent fixture PIN hash");
  kr::progress=initialProgress();kr::budget=initialBudget();
  kr::budget.day=localDay(kNoon/1000,0);kr::budget.prepaidSeconds=prepaid;
  kr::budget.breakPrepaidSeconds=breakPrepaid;
  kr::progress.dailyDay=kr::budget.day;kr::progress.dailyKind=vimo_kids::detail::missionForDay(kr::budget.day);
  check(kr::saveSettings(kr::settings)&&kr::saveProgress()&&kr::saveLock(locked),"persist fixture through production codecs");
  resetVolatile(true);
}
static JsonDocument enrollment(){
  JsonDocument j;j["code"]=kr::enrollCode;j["pin"]=kPin;j["name"]="Test child";
  j["age"]=8;j["language"]="ar";j["epoch_ms"]=kNoon;j["timezone_offset_minutes"]=0;
  uint8_t pixels[256]={};unsigned char encoded[345]={};
  const int size=EVP_EncodeBlock(encoded,pixels,sizeof(pixels));check(size==344,"name bitmap encoding size");
  j["name_bitmap"]=reinterpret_cast<const char*>(encoded);return j;
}
static bool legacyAllowed(const char* path,HTTPMethod method,const String& key="synthetic-device-key"){
  server.prepare(method,path,nullptr,"",key);return authorizeDevice();
}
static void test_untouched_and_role_guards(){
  kidsBegin();check(!kidsActive()&&!kr::ready&&!kr::configured,"normal startup remains normal");
  check(!host::nvs.count("vimo_kids"),"normal boot does not create a kids namespace");
  check(call(HTTP_GET,"/v1/kids/status")==200,"public local status is readable");
  check(call(HTTP_GET,"/v1/kids/settings")==401,"settings requires parent session");
  JsonDocument empty;empty.to<JsonObject>();
  check(call(HTTP_POST,"/v1/kids/enroll",&empty)==403,"remote enrollment needs physical proof");
  host::homeNetwork=false;
  check(call(HTTP_GET,"/v1/kids/status")==403,"setup/non-home interface cannot access status");
  host::homeNetwork=true;
  check(legacyAllowed("/api/command",HTTP_POST),"normal app commands are available when kids inactive");
  kidsRequestEntry(host::now);check(kidsCapturingInput()&&!kidsActive(),"physical enrollment window captures input");
  check(!legacyAllowed("/v1/ota/start",HTTP_POST)&&server.code==423,"enrollment window blocks ordinary OTA mutation");
  check(!legacyAllowed("/v1/focus",HTTP_POST)&&server.code==423,"enrollment window blocks focus mutation");
  check(legacyAllowed("/v1/state",HTTP_GET),"ordinary read-only state remains available");
  server.prepare(HTTP_POST,"/v1/kids/enroll",&empty);server.headers["Origin"]="http://evil.invalid";server.invoke();
  check(server.code==403,"cross-origin write rejected");
}
static void test_enrollment_pending_and_hash(){
  kidsBegin();kidsRequestEntry(host::now);JsonDocument body=enrollment();
  check(call(HTTP_POST,"/v1/kids/enroll",&body)==202,"valid enrollment returns pending");
  const String ticket=response()["request_id"].as<String>();
  uint8_t salt[16];memcpy(salt,kr::pendingSettings.salt,16);
  check(kidsCapturingInput()&&!kr::configured,"async enrollment keeps input capture");
  check(!legacyAllowed("/api/command",HTTP_POST)&&server.code==423,"pending enrollment blocks ordinary mutation");
  check(!legacyAllowed("/v1/ota/start",HTTP_POST)&&server.code==423,"pending enrollment blocks OTA start");
  kidsRequestEntry(host::now);
  check(kr::job.ticket==ticket&&kr::enrollUntil==0,"physical gesture cannot reopen pending enrollment");
  check(call(HTTP_POST,"/v1/kids/enroll",&body)==409,"duplicate enrollment rejected while job running");
  check(memcmp(salt,kr::pendingSettings.salt,16)==0,"duplicate request cannot replace derivation salt");
  pumpAuth();const String token=pollAuth(ticket);
  check(token.length()==32&&kidsActive()&&kr::configured,"enrollment locks mode and grants parent session");
  check(kr::store.getBool("lock",false),"mode lock committed before active play");
  uint8_t expected[32];PKCS5_PBKDF2_HMAC(kPin,6,kr::settings.salt,16,12000,EVP_sha256(),32,expected);
  check(memcmp(expected,kr::settings.pinHash,32)==0,"runtime enrollment hash matches independent PBKDF2");
  check(call(HTTP_GET,"/v1/kids/settings",nullptr,token)==200,"parent session reads settings");
  check(!legacyAllowed("/api/command",HTTP_POST)&&server.code==423,"ordinary app key cannot exit active kids");
  check(call(HTTP_POST,"/v1/kids/exit",nullptr,"synthetic-device-key")==401,"device key is not a parent token");
  tick(1200);check(kr::budget.prepaidSeconds>=60,"quota is saved before play lease");
  check(call(HTTP_POST,"/v1/kids/exit",nullptr,token)==200&&!kidsActive(),"parent exits kids successfully");
  check(!kr::store.getBool("lock",true),"successful parent exit persists unlocked state");
  check(legacyAllowed("/v1/focus",HTTP_POST),"ordinary app controls restored after parent exit");
}
static void test_throttle_persists_over_reboot(){
  seed();
  for(unsigned attempt=0;attempt<5;++attempt)login("000000",401);
  check(kr::store.getUChar("fail",0)==5,"five failed PINs durably recorded");
  JsonDocument j=pinBody(kPin);
  check(call(HTTP_POST,"/v1/kids/login",&j)==429,"correct PIN cannot bypass active cooldown");
  resetVolatile(false);
  check(kidsActive()&&kr::throttle.remainingSeconds(host::now)==300,"cold reboot restarts persisted cooldown");
  check(call(HTTP_POST,"/v1/kids/login",&j)==429,"reboot does not reset failure count");
  tick(300001);const String token=login();
  check(token.length()==32&&kr::store.getUChar("fail",255)==0,"correct PIN after cooldown clears persisted failures");
}
static void test_clock_lock_and_old_api_bypass(){
  seed();resetVolatile(false);tick(1200);
  check(kidsActive()&&kr::reason==kr::Reason::Clock&&kr::enginePaused,"invalid cold-boot clock blocks play");
  const char* paths[]={"/v1/time","/api/time","/api/command","/v1/focus","/v1/routines","/v1/setup","/v1/ota/start","/v1/cloud"};
  for(const char* path:paths)check(!legacyAllowed(path,HTTP_POST)&&server.code==423,"ordinary device-key mutation cannot bypass kids lock");
  check(!legacyAllowed("/api/command",HTTP_POST,"bad-key")&&server.code==401,"wrong device key rejected before lock gate");
  check(legacyAllowed("/v1/state",HTTP_GET),"read-only regular status available during clock lock");
  JsonDocument clock;clock["epoch_ms"]=kNoon;clock["timezone_offset_minutes"]=0;
  check(call(HTTP_POST,"/v1/kids/time",&clock)==401,"clock correction requires parent session");
  const String token=login();
  check(call(HTTP_POST,"/v1/kids/time",&clock,token)==200,"parent can correct clock");
  tick();check(kr::reason==kr::Reason::None&&!kr::enginePaused,"confirmed valid clock resumes permitted play");
  // Existing same-day progress must be usable after a reboot, not DailyClock.
  View v;kr::engine.draw(v);
  for(unsigned i=0;i<6&&v.options[v.selection]!=TextId::Mission;++i){kr::engine.onInput(Input::Button,host::now);kr::engine.draw(v);}
  kr::engine.onInput(Input::Touch,host::now);kr::engine.draw(v);
  check(v.game==Game::Mission&&v.body!=TextId::DailyClock,"same-day reboot confirms game's day as well as quota day");
}
static void test_quota_break_reboot_and_storage_failure(){
  seed();tick(1200);check(kr::budget.prepaidSeconds==60,"initial lease reserves one minute");
  tick(5000);const uint32_t paid=kr::budget.prepaidSeconds;
  check(kr::lease.remainingMs()<60000,"active play consumes lease");
  resetVolatile(true);tick(1200);
  check(kr::budget.prepaidSeconds==paid+60,"reboot does not refund unused reserved minute");
  kr::budget.prepaidSeconds=uint32_t(kr::settings.dailyMinutes)*60;
  kr::lease.clear();check(kr::saveProgress(),"store exhausted quota");
  resetVolatile(true);tick(1200);
  check(kr::reason==kr::Reason::Limit&&kr::enginePaused,"exhausted quota survives reboot");
  kr::budget.prepaidSeconds=2400;kr::budget.breakPrepaidSeconds=2400;
  check(kr::saveProgress(),"store due break");resetVolatile(true);tick(1200);
  check(kr::reason==kr::Reason::Break&&kr::enginePaused,"due break blocks play");
  tick(60000);check(kr::reason==kr::Reason::Break,"break remains after one minute");
  resetVolatile(true);tick(1200);check(kr::reason==kr::Reason::Break,"reboot cannot bypass mandatory break");
  tick(120001);check(kr::reason==kr::Reason::None,"full break can complete");
  check(kr::budget.breakPrepaidSeconds==60,"completed break resets counter before next reserved minute");
  host::failWriteKey="progress1";kr::lease.clear();tick();
  check(kr::storageFault&&kidsActive()&&kr::enginePaused,"required quota write failure fails closed");
  check(!legacyAllowed("/v1/focus",HTTP_POST)&&server.code==423,"storage error does not reopen normal controls");
}
static void test_corrupt_progress_and_missing_lock(){
  seed();host::nvs["vimo_kids"].erase("lock");resetVolatile(true);
  check(kidsActive()&&kr::configured&&kr::store.getBool("lock",false),"profile without lock is conservatively restored locked");
  auto& bytes=host::nvs["vimo_kids"]["progress1"];
  check(!bytes.empty(),"progress fixture exists");bytes[10]^=0x80;
  resetVolatile(true);tick();
  check(kidsActive()&&kr::storageFault&&kr::reason==kr::Reason::Storage,"corrupt saved progress fails closed");
  JsonDocument body=pinBody(kPin);
  check(call(HTTP_POST,"/v1/kids/login",&body)!=202,"storage fault cannot mint a recovery bypass session");
}
static void test_pin_change_duplicate_and_session_rotation(){
  seed();String token=login();JsonDocument body;
  body["current_pin"]=kPin;body["new_pin"]="975310";
  check(call(HTTP_POST,"/v1/kids/pin",&body,token)==202,"PIN change starts asynchronously");
  const String ticket=response()["request_id"].as<String>();
  for(unsigned i=0;i<1000&&kr::job.kind!=kr::JobKind::ChangeHash;++i)tick();
  check(kr::job.running&&kr::job.kind==kr::JobKind::ChangeHash,"PIN verified before new hash stage");
  uint8_t salt[16];memcpy(salt,kr::pendingSettings.salt,16);
  check(call(HTTP_POST,"/v1/kids/pin",&body,token)==409,"duplicate PIN change cannot mutate pending settings");
  check(memcmp(salt,kr::pendingSettings.salt,16)==0,"hash-stage salt survives duplicate request");
  pumpAuth();const String replacement=pollAuth(ticket);
  check(replacement.length()==32&&replacement!=token,"PIN change rotates parent session");
  check(call(HTTP_GET,"/v1/kids/settings",nullptr,token)==401,"old parent session revoked after PIN change");
  uint8_t expected[32];PKCS5_PBKDF2_HMAC("975310",6,kr::settings.salt,16,12000,EVP_sha256(),32,expected);
  check(memcmp(expected,kr::settings.pinHash,32)==0,"new PIN hash/salt pair remains correct");
  login(kPin,401);check(login("975310").length()==32,"new PIN actually authenticates");
}
static void test_logout_cannot_revive_pending_session(){
  seed();const String token=login();JsonDocument body;
  body["current_pin"]=kPin;body["new_pin"]="975310";
  check(call(HTTP_POST,"/v1/kids/pin",&body,token)==202,"begin a pending PIN change");
  const String ticket=response()["request_id"].as<String>();
  const int status=call(HTTP_POST,"/v1/kids/logout",nullptr,token);
  if(status==409){check(kr::job.running,"explicit busy rejection keeps auth pending");return;}
  check(status==200,"logout accepted or explicitly rejected busy");
  for(unsigned i=0;i<1000;++i)tick();
  check(kr::parentToken.isEmpty(),"accepted logout cannot mint a parent session later");
  server.prepare(HTTP_GET,"/v1/kids/auth");server.args["request_id"]=ticket;server.invoke();
  if(server.code==200)check(response()["token"].as<String>().empty(),"cancelled auth ticket does not expose a new session");
  check(call(HTTP_GET,"/v1/kids/settings",nullptr,token)==401,"logged-out token remains invalid");
}
static void test_physical_pin_exit(){
  seed();tick(1200);kidsRequestEntry(host::now);
  check(kr::pinScreen&&kr::enginePaused,"physical parent dialog pauses games");
  for(unsigned digit=0;digit<6;++digit){
    for(unsigned n=0;n<unsigned(kPin[digit]-'0');++n){host::now+=70;kidsInput(false,false,host::now);}
    host::now+=70;kidsInput(true,false,host::now);
  }
  check(kr::job.running&&kr::job.kind==kr::JobKind::Physical,"six entered digits start physical authentication");
  pumpAuth();check(!kidsActive()&&!kr::store.getBool("lock",true),"correct physical PIN exits and persists unlock");
  check(kr::parentToken.empty(),"physical PIN exit does not expose an HTTP session");
}
static void test_enrollment_power_interruption(){
  const char* stages[]={"progress1","cfg1","lock"};
  prefs.putInt("ordinary_sentinel",741);
  for(const char* stage:stages){
    host::nvs.erase("vimo_kids");resetVolatile(false);kidsRequestEntry(host::now);
    JsonDocument body=enrollment();
    check(call(HTTP_POST,"/v1/kids/enroll",&body)==202,"enrollment begins before power interruption");
    host::cutAfterKey=stage;bool interrupted=false;
    try{pumpAuth();}catch(const host::PowerLoss&){interrupted=true;}
    check(interrupted,"interruption occurs after selected durable write");
    resetVolatile(false);
    check(prefs.getInt("ordinary_sentinel",0)==741,"enrollment transaction never overwrites ordinary namespace");
    if(std::string(stage)=="progress1"){
      check(!kr::configured&&!kidsActive(),"uncommitted profile remains unconfigured after interrupted first write");
      kidsRequestEntry(host::now);check(kidsCapturingInput(),"parent can restart incomplete enrollment physically");
    }else{
      check(kr::configured&&kidsActive()&&!kr::storageFault,"committed profile recovers locked after interruption");
      check(kr::store.getBool("lock",false),"missing/new lock is durably restored");
      tick(1200);check(kr::reason==kr::Reason::Clock,"cold-boot clock cannot silently resume play");
      const String token=login();
      check(call(HTTP_POST,"/v1/kids/exit",nullptr,token)==200&&!kidsActive(),"saved PIN remains usable after enrollment interruption");
    }
  }
}
static void test_session_expiry_ticket_and_bedtime(){
  seed();String token=login();
  server.prepare(HTTP_GET,"/v1/kids/auth");server.args["request_id"]=String(32,'a');server.invoke();
  check(server.code==404,"unknown auth ticket cannot retrieve a session");
  check(call(HTTP_GET,"/v1/kids/settings",nullptr,token)==200,"fresh parent token works");
  host::now+=600001; // No tick: authorization must enforce TTL itself.
  check(call(HTTP_GET,"/v1/kids/settings",nullptr,token)==401,"parent session expires without needing a cleanup tick");
  tick();check(kr::parentToken.empty(),"expired token cleared by runtime scheduler");
  token=login();JsonDocument clock;
  clock["epoch_ms"]=kNoon+11LL*60*60*1000;clock["timezone_offset_minutes"]=0;
  check(call(HTTP_POST,"/v1/kids/time",&clock,token)==200,"parent-authorized time update succeeds");
  tick();check(kr::reason==kr::Reason::Bedtime&&kr::enginePaused,"bedtime locks games at configured time");
  check(!legacyAllowed("/v1/time",HTTP_POST)&&server.code==423,"regular app cannot move bedtime clock");
  check(call(HTTP_POST,"/v1/kids/logout",nullptr,token)==200,"explicit logout accepted");
  check(call(HTTP_GET,"/v1/kids/settings",nullptr,token)==401,"logout invalidates token immediately");
}
int main(int argc,char** argv){
  if(argc!=2){fprintf(stderr,"Pass one runtime scenario name.\n");return 2;}
  prefs.begin("nuno",false);kidsRegisterRoutes();
  try{
    const std::string name=argv[1];
    if(name=="startup")test_untouched_and_role_guards();
    else if(name=="enroll")test_enrollment_pending_and_hash();
    else if(name=="throttle")test_throttle_persists_over_reboot();
    else if(name=="clock")test_clock_lock_and_old_api_bypass();
    else if(name=="quota")test_quota_break_reboot_and_storage_failure();
    else if(name=="storage")test_corrupt_progress_and_missing_lock();
    else if(name=="pin_change")test_pin_change_duplicate_and_session_rotation();
    else if(name=="logout_pending")test_logout_cannot_revive_pending_session();
    else if(name=="physical")test_physical_pin_exit();
    else if(name=="power_loss")test_enrollment_power_interruption();
    else if(name=="session")test_session_expiry_ticket_and_bedtime();
    else throw std::runtime_error("unknown scenario");
    printf("PASS actual KidsRuntime %s: %u checks. Host adapters; no hardware claim.\n",argv[1],checks);return 0;
  }catch(const std::exception& error){fprintf(stderr,"FAIL actual KidsRuntime %s after %u checks: %s\n",argv[1],checks,error.what());return 1;}
}
