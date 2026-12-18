#include "runtime.h"
#include "fixture.h"
#include "OtaUpdate.h"
static const char* id="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
static void reset(){
 if(vimo_update::phase!=vimo_update::Phase::Idle)vimo_update::leave("");
 responseCode=0;responseError="";requestDoc=JsonDocument();responseDoc=JsonDocument();
 nowMs=100;authorized=originAllowed=requestValid=layoutEnabled=true;
 targetIsRunning=cloudInFlight=networkPending=sleepPending=buttonPowerOffPending=pairing=focus.activeValue=false;
 beginFails=writeFails=endFails=commitFails=flashOpen=restarted=false;
 begins=writes=ends=commits=aborts=0;flashBytes.clear();
}
static void start(){requestDoc=manifest();requestDoc["upload_id"]=id;vimo_update::start();}
static void chunkAt(size_t offset,size_t length,bool corrupt=false){
 std::vector<uint8_t> b(fixtureImage+offset,fixtureImage+offset+length);if(corrupt)b.back()^=1;
 requestDoc=JsonDocument();requestDoc["upload_id"]=id;requestDoc["offset"]=offset;requestDoc["data"]=encode64(b.data(),b.size());vimo_update::writeChunk();
}
static void uploadAll(bool corrupt=false){
 for(size_t offset=0;offset<sizeof(fixtureImage);offset+=4096){nowMs+=10;chunkAt(offset,std::min(size_t(4096),sizeof(fixtureImage)-offset),corrupt&&offset==4096);assert(responseCode==200);}
}
static void command(void(*handler)()){requestDoc=JsonDocument();requestDoc["upload_id"]=id;handler();}
int main(){
 unsigned cases=0;
 reset();authorized=false;start();assert(begins==0&&!otaBusy());++cases;
 reset();originAllowed=false;start();assert(begins==0&&!otaBusy());++cases;
 reset();requestDoc=manifest();requestDoc["upload_id"]=id;
 auto signature=requestDoc["signature"].as<const char*>();std::string bad=signature;bad[10]=bad[10]=='A'?'B':'A';requestDoc["signature"]=bad;
 vimo_update::start();assert(responseError=="invalid_signature"&&begins==0);++cases;
 reset();requestDoc=manifest();requestDoc["upload_id"]=id;requestDoc["key_id"]="0000000000000000";
 vimo_update::start();assert(responseError=="key_mismatch"&&begins==0);++cases;
 reset();requestDoc=manifest();requestDoc["upload_id"]=id;requestDoc["version"]="1.5.0";
 vimo_update::start();assert(responseError=="old_version"&&begins==0);++cases;
 reset();cloudInFlight=true;start();assert(responseError=="robot_busy"&&begins==0);++cases;
 reset();layoutEnabled=false;start();assert(responseError=="no_ota_partition"&&begins==0);++cases;
 reset();targetIsRunning=true;start();assert(responseError=="no_ota_partition"&&begins==0);++cases;
 reset();beginFails=true;start();assert(!otaBusy()&&responseError=="flash_begin_failed"&&!vimo_update::hashOpen);++cases;
 reset();start();assert(otaBusy()&&responseCode==200&&begins==1);start();assert(begins==1);
 chunkAt(4096,4096);assert(responseError=="offset_mismatch"&&writes==0);
 chunkAt(0,4096);assert(responseCode==200&&writes==1);
 chunkAt(0,4096);assert(responseCode==200&&writes==1&&vimo_update::cursor.received==4096);
 chunkAt(0,4096,true);assert(responseError=="chunk_mismatch"&&!otaBusy()&&aborts==1&&commits==0);++cases;
 reset();start();writeFails=true;chunkAt(0,4096);assert(responseError=="flash_write_failed"&&!otaBusy()&&aborts==1);++cases;
 reset();start();command(vimo_update::finish);assert(responseError=="image_incomplete"&&ends==0&&commits==0);command(vimo_update::cancel);assert(!otaBusy()&&aborts==1);++cases;
 reset();start();uploadAll(true);command(vimo_update::finish);assert(responseError=="image_hash_mismatch"&&!otaBusy()&&ends==0&&aborts==1&&commits==0);++cases;
 reset();start();uploadAll();endFails=true;command(vimo_update::finish);assert(responseError=="image_invalid"&&!otaBusy()&&ends==1&&aborts==0&&commits==0);++cases;
 reset();start();uploadAll();command(vimo_update::finish);commitFails=true;command(vimo_update::commit);assert(responseError=="commit_failed"&&!otaBusy()&&!restarted);++cases;
 reset();start();nowMs+=vimo_ota::IdleTimeoutMs;otaTick(nowMs);assert(!otaBusy()&&aborts==1&&commits==0);++cases;
 reset();start();uploadAll();command(vimo_update::finish);assert(responseCode==200&&ends==1&&commits==0&&vimo_update::phase==vimo_update::Phase::Verified);
 command(vimo_update::finish);assert(ends==1&&responseCode==200);
 command(vimo_update::commit);assert(responseCode==200&&commits==1&&vimo_update::phase==vimo_update::Phase::Rebooting);
 command(vimo_update::commit);assert(commits==1);
 command(vimo_update::cancel);assert(responseError=="commit_in_progress"&&otaBusy());
 otaTick(nowMs+1199);assert(!restarted);otaTick(nowMs+1200);assert(restarted);++cases;
 printf("PASS: %u exact OTA handler scenarios; real RSA/SHA through OpenSSL, SIMULATED flash/network/JSON/OLED\n",cases);
}
