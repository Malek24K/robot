#pragma once
// Authenticated LAN-only, owner-signed application OTA. No partition/NVS writes.
// Small acknowledged JSON chunks keep the Arduino WebServer heap bounded.
#include <esp_ota_ops.h>
#include <esp_partition.h>
#include <esp_app_format.h>
#include <mbedtls/md.h>
#include <mbedtls/pk.h>
#include "OtaFormat.h"
#include "OtaSigningKey.h"
namespace vimo_update {
enum class Phase:uint8_t{Idle,Receiving,Verified,Rebooting};
static Phase phase=Phase::Idle;
static vimo_ota::Metadata metadata;
static vimo_ota::Cursor cursor;
static String uploadId,lastError;
static const esp_partition_t* target=nullptr;
static esp_ota_handle_t handle=0;
static bool handleOpen=false,hashOpen=false,screenWasSleeping=false;
static mbedtls_md_context_t hash;
static uint32_t rebootAt=0;
static uint8_t chunk[vimo_ota::ChunkBytes];
static const mbedtls_md_info_t* sha(){return mbedtls_md_info_from_type(MBEDTLS_MD_SHA256);}
static bool keyReady(){return strlen(VIMO_OTA_PUBLIC_KEY_PEM)>64&&vimo_ota::lowerHex(VIMO_OTA_KEY_ID,16);}
static bool layoutReady(){
 const auto* a=esp_partition_find_first(ESP_PARTITION_TYPE_APP,ESP_PARTITION_SUBTYPE_APP_OTA_0,nullptr);
 const auto* b=esp_partition_find_first(ESP_PARTITION_TYPE_APP,ESP_PARTITION_SUBTYPE_APP_OTA_1,nullptr);
 const auto* data=esp_partition_find_first(ESP_PARTITION_TYPE_DATA,ESP_PARTITION_SUBTYPE_DATA_OTA,nullptr);
 return ESP.getFlashChipSize()==0x400000 && a&&b&&data&&a->address==0x10000&&b->address==0x1F0000
   &&a->size==vimo_ota::MaxImageBytes&&b->size==vimo_ota::MaxImageBytes&&data->address==0xe000&&data->size==0x2000;
}
static void freeHash(){if(hashOpen){mbedtls_md_free(&hash);hashOpen=false;}}
static void leave(const char* error){
 if(handleOpen){esp_ota_abort(handle);handleOpen=false;}freeHash();
 phase=Phase::Idle;lastError=error;uploadId="";target=nullptr;
 // Consume held inputs: cancelling/finishing OTA must not suddenly switch power off.
 powerButton.reset(digitalRead(BUTTON_PIN)==LOW,millis(),true);
 calibrateTouch();lastInteraction=millis();idleCompanion.touch(lastInteraction);
 if(screenWasSleeping)setScreenSleeping(true);
}
static void fail(int code,const char* error){leave(error);replyError(code,error);}
static void progressReply(){
 JsonDocument j;j["ok"]=true;j["upload_id"]=uploadId;j["received"]=cursor.received;
 j["total"]=metadata.imageSize;j["version"]=metadata.version;
 j["phase"]=phase==Phase::Verified?"verified":phase==Phase::Rebooting?"rebooting":"receiving";
 jsonReply(200,j);
}
static bool auth(){return allowWrite()&&authorizeDevice();}
static bool matching(const JsonDocument& j){
 const char* id=j["upload_id"]|"";
 if(phase==Phase::Idle||!vimo_ota::lowerHex(id,32)||uploadId!=id){replyError(409,"upload_mismatch");return false;}
 return true;
}
static bool parseMetadata(const JsonDocument& j,vimo_ota::Metadata& m){
 if(!j["format"].is<int>()||j["format"].as<int>()!=1||String(j["product"]|"")!=vimo_ota::Product
   ||String(j["board"]|"")!=vimo_ota::Board||String(j["layout"]|"")!=vimo_ota::Layout
   ||!j["image_size"].is<uint32_t>()||!j["version"].is<const char*>()
   ||!j["sha256"].is<const char*>()||!j["elf_sha256"].is<const char*>()||!j["key_id"].is<const char*>())return false;
 const char* v=j["version"],*s=j["sha256"],*e=j["elf_sha256"],*k=j["key_id"];
 if(strlen(v)>=sizeof(m.version)||strlen(s)!=64||strlen(e)!=64||strlen(k)!=16)return false;
 strcpy(m.version,v);strcpy(m.imageSha,s);strcpy(m.elfSha,e);strcpy(m.keyId,k);m.imageSize=j["image_size"].as<uint32_t>();
 return vimo_ota::validMetadata(m);
}
static bool verifySignature(const JsonDocument& j,const vimo_ota::Metadata& m){
 const char* encoded=j["signature"]|"";if(strlen(encoded)!=344)return false;
 uint8_t signature[256],digest[32];size_t length=0;char canonical[384];
 if(!vimo_ota::canonical(m,canonical,sizeof(canonical))
   ||mbedtls_base64_decode(signature,sizeof(signature),&length,(const uint8_t*)encoded,strlen(encoded))!=0||length!=256
   ||mbedtls_md(sha(),(const uint8_t*)canonical,strlen(canonical),digest)!=0)return false;
 mbedtls_pk_context pk;mbedtls_pk_init(&pk);
 const int parsed=mbedtls_pk_parse_public_key(&pk,(const uint8_t*)VIMO_OTA_PUBLIC_KEY_PEM,strlen(VIMO_OTA_PUBLIC_KEY_PEM)+1);
 const bool valid=parsed==0&&mbedtls_pk_can_do(&pk,MBEDTLS_PK_RSA)&&mbedtls_pk_get_bitlen(&pk)==2048
   &&mbedtls_pk_verify(&pk,MBEDTLS_MD_SHA256,digest,sizeof(digest),signature,sizeof(signature))==0;
 mbedtls_pk_free(&pk);return valid;
}
static void status(){
 if(!auth())return;
 JsonDocument j;j["ok"]=true;j["ota_protocol"]=1;j["firmware"]=FIRMWARE_VERSION;j["hardware_id"]=hardwareId;
 j["product"]=vimo_ota::Product;j["board"]=vimo_ota::Board;j["layout"]=vimo_ota::Layout;
 j["identity"]=VIMO_OTA_IMAGE_IDENTITY; // retain marker in compiled image for release tooling
 j["key_id"]=VIMO_OTA_KEY_ID;j["signing_ready"]=keyReady();j["layout_ready"]=layoutReady();
 j["available"]=keyReady()&&layoutReady();j["max_image_size"]=vimo_ota::MaxImageBytes;j["chunk_size"]=vimo_ota::ChunkBytes;
 j["busy"]=phase!=Phase::Idle;j["robot_busy"]=focus.active()||cloudInFlight||networkPending||sleepPending||buttonPowerOffPending;
 j["phase"]=phase==Phase::Idle?"idle":phase==Phase::Receiving?"receiving":phase==Phase::Verified?"verified":"rebooting";
 j["received"]=cursor.received;j["total"]=metadata.imageSize;j["last_error"]=lastError;
 char elf[65];vimo_ota::hex(esp_ota_get_app_description()->app_elf_sha256,32,elf);j["running_elf_sha256"]=elf;
 #if defined(CONFIG_BOOTLOADER_APP_ROLLBACK_ENABLE) && CONFIG_BOOTLOADER_APP_ROLLBACK_ENABLE
 j["rollback_supported"]=true;
 #else
 j["rollback_supported"]=false;
 #endif
 jsonReply(200,j);
}
static void start(){
 if(!auth())return;JsonDocument j;if(!readRequest(j))return;
 const char* id=j["upload_id"]|"";vimo_ota::Metadata candidate;
 if(!vimo_ota::lowerHex(id,32)||!parseMetadata(j,candidate)){replyError(400,"bad_package");return;}
 if(phase!=Phase::Idle){
  if(uploadId==id&&String(metadata.imageSha)==candidate.imageSha&&String(metadata.version)==candidate.version
    &&metadata.imageSize==candidate.imageSize&&String(metadata.elfSha)==candidate.elfSha
    &&String(metadata.keyId)==candidate.keyId){progressReply();return;}
  replyError(409,"ota_busy");return;
 }
 if(!layoutReady()){replyError(409,"no_ota_partition");return;}
 if(!keyReady()){replyError(503,"signing_key_missing");return;}
 if(String(candidate.keyId)!=VIMO_OTA_KEY_ID){replyError(400,"key_mismatch");return;}
 uint32_t oldVersion=0,newVersion=0;
 if(!vimo_ota::versionCode(FIRMWARE_VERSION,oldVersion)||!vimo_ota::versionCode(candidate.version,newVersion)||newVersion<=oldVersion){replyError(409,"old_version");return;}
 if(!verifySignature(j,candidate)){replyError(400,"invalid_signature");return;}
 if(focus.active()||cloudInFlight||networkPending||sleepPending||buttonPowerOffPending||pairingActive()){
  replyError(409,"robot_busy");return;
 }
 target=esp_ota_get_next_update_partition(nullptr);
 const auto* running=esp_ota_get_running_partition();
 if(!target||!running||target->address==running->address||candidate.imageSize>target->size){replyError(409,"no_ota_partition");target=nullptr;return;}
 screenWasSleeping=screenSleeping;metadata=candidate;uploadId=id;lastError="";
 mbedtls_md_init(&hash);hashOpen=true;
 if(mbedtls_md_setup(&hash,sha(),0)!=0||mbedtls_md_starts(&hash)!=0){fail(500,"hash_failed");return;}
 // The old active app is never erased. Full image validation precedes boot selection.
 if(esp_ota_begin(target,candidate.imageSize,&handle)!=ESP_OK){fail(500,"flash_begin_failed");return;}
 handleOpen=true;phase=Phase::Receiving;cursor.begin(candidate.imageSize,millis());
 soundOff();setScreenSleeping(false);progressReply();
}
static void writeChunk(){
 if(!auth())return;JsonDocument j;if(!readRequest(j)||!matching(j))return;
 if(phase!=Phase::Receiving){replyError(409,"upload_phase");return;}
 if(cursor.expired(millis())){fail(408,"upload_expired");return;}
 if(!j["offset"].is<uint32_t>()||!j["data"].is<const char*>()){replyError(400,"invalid_chunk");return;}
 const char* encoded=j["data"];const size_t encodedSize=strlen(encoded);size_t count=0;uint8_t digest[32];
 if(!encodedSize||encodedSize>5464||mbedtls_base64_decode(chunk,sizeof(chunk),&count,(const uint8_t*)encoded,encodedSize)!=0||count==0){replyError(400,"invalid_chunk");return;}
 if(mbedtls_md(sha(),chunk,count,digest)!=0){fail(500,"hash_failed");return;}
 const uint32_t offset=j["offset"].as<uint32_t>();const int decision=cursor.accept(offset,count,digest);
 if(decision==1){cursor.lastActivity=millis();progressReply();return;}
 if(decision==-2){fail(409,"chunk_mismatch");return;}
 if(decision!=0){replyError(409,"offset_mismatch");return;}
 if(offset==0&&!vimo_ota::appPrefix(chunk,count,metadata)){fail(400,"image_invalid");return;}
 if(esp_ota_write(handle,chunk,count)!=ESP_OK){fail(500,"flash_write_failed");return;}
 if(mbedtls_md_update(&hash,chunk,count)!=0){fail(500,"hash_failed");return;}
 cursor.written(count,digest,millis());progressReply();
}
static void finish(){
 if(!auth())return;JsonDocument j;if(!readRequest(j)||!matching(j))return;
 if(phase==Phase::Verified||phase==Phase::Rebooting){progressReply();return;}
 if(cursor.expired(millis())){fail(408,"upload_expired");return;}
 if(!cursor.complete()){replyError(409,"image_incomplete");return;}
 uint8_t digest[32];char hex[65];
 if(mbedtls_md_finish(&hash,digest)!=0){fail(500,"hash_failed");return;}
 freeHash();vimo_ota::hex(digest,32,hex);
 if(strcmp(hex,metadata.imageSha)!=0){fail(400,"image_hash_mismatch");return;}
 const esp_err_t result=esp_ota_end(handle);handleOpen=false;
 if(result!=ESP_OK){fail(400,"image_invalid");return;}
 phase=Phase::Verified;cursor.lastActivity=millis();progressReply();
}
static void commit(){
 if(!auth())return;JsonDocument j;if(!readRequest(j)||!matching(j))return;
 if(phase==Phase::Rebooting){progressReply();return;}
 if(phase!=Phase::Verified){replyError(409,"upload_phase");return;}
 if(cursor.expired(millis())){fail(408,"upload_expired");return;}
 if(esp_ota_set_boot_partition(target)!=ESP_OK){fail(500,"commit_failed");return;}
 phase=Phase::Rebooting;rebootAt=millis()+1200;progressReply();
}
static void cancel(){
 if(!auth())return;JsonDocument j;if(!readRequest(j))return;
 if(phase==Phase::Idle){replyOK();return;}
 if(!matching(j))return;
 if(phase==Phase::Rebooting){replyError(409,"commit_in_progress");return;}
 leave("cancelled");replyOK();
}
} // namespace vimo_update
bool otaBusy(){return vimo_update::phase!=vimo_update::Phase::Idle;}
void otaTick(uint32_t now){
 using namespace vimo_update;
 if(phase==Phase::Rebooting){if(int32_t(now-rebootAt)>=0){Serial.println("[OTA] Verified image committed; restarting.");Serial.flush();ESP.restart();}return;}
 if(phase!=Phase::Idle&&cursor.expired(now)){Serial.println("[OTA] Upload timed out; previous app retained.");leave("upload_expired");}
}
bool drawOtaScreen(uint32_t now){
 (void)now;using namespace vimo_update;if(!otaBusy())return false;
 const unsigned percent=metadata.imageSize?unsigned((uint64_t(cursor.received)*100)/metadata.imageSize):0;
 char text[80];snprintf(text,sizeof(text),"UPDATING VIMO\n%u%%  %s\nKeep power ON",percent,
   phase==Phase::Rebooting?"RESTART":phase==Phase::Verified?"VERIFIED":"UPLOAD");
 nuno_oled::textFit(content,text);return true;
}
void registerOtaRoutes(){
 server.on("/v1/ota/status",HTTP_GET,vimo_update::status);
 server.on("/v1/ota/start",HTTP_POST,vimo_update::start);
 server.on("/v1/ota/chunk",HTTP_POST,vimo_update::writeChunk);
 server.on("/v1/ota/finish",HTTP_POST,vimo_update::finish);
 server.on("/v1/ota/commit",HTTP_POST,vimo_update::commit);
 server.on("/v1/ota/cancel",HTTP_POST,vimo_update::cancel);
}
void otaBootConfirm(){
 // Does NOT enable rollback in a prebuilt bootloader. Only acknowledge it when
 // that capability was actually built in and the local startup checks passed.
 #if defined(CONFIG_BOOTLOADER_APP_ROLLBACK_ENABLE) && CONFIG_BOOTLOADER_APP_ROLLBACK_ENABLE
 esp_ota_img_states_t state;
 const auto* running=esp_ota_get_running_partition();
 if(running&&esp_ota_get_state_partition(running,&state)==ESP_OK&&state==ESP_OTA_IMG_PENDING_VERIFY){
  if(prefsOk&&vimo_update::layoutReady()&&vimo_update::keyReady())esp_ota_mark_app_valid_cancel_rollback();
  else esp_ota_mark_app_invalid_rollback_and_reboot();
 }
 #endif
 Serial.printf("[OTA] layout=%s signing=%s firmware=%s\n",vimo_update::layoutReady()?"OK":"USB migration needed",vimo_update::keyReady()?"OK":"key missing",FIRMWARE_VERSION);
}
