#pragma once
// HOST TEST ADAPTER ONLY. JSON/ESP/Wi-Fi/OLED are simulated; SHA/RSA use OpenSSL.
// Never include this directory in a firmware build.
#include <algorithm>
#include <cassert>
#include <cstdarg>
#include <cstdio>
#include <cstdint>
#include <cstring>
#include <map>
#include <string>
#include <type_traits>
#include <variant>
#include <vector>
#include <openssl/evp.h>
#include <openssl/pem.h>
#include <openssl/rsa.h>
using String=std::string;
struct Value {
 std::variant<std::monostate,bool,int64_t,std::string> data;
 Value& operator=(const char* s){data=std::string(s);return *this;}
 Value& operator=(const std::string& s){data=s;return *this;}
 Value& operator=(bool b){data=b;return *this;}
 template<class T,typename std::enable_if<std::is_integral<T>::value&&!std::is_same<T,bool>::value,int>::type=0>
 Value& operator=(T n){data=int64_t(n);return *this;}
 template<class T>bool is()const{
  if constexpr(std::is_same<T,const char*>::value)return std::holds_alternative<std::string>(data);
  if constexpr(std::is_same<T,bool>::value)return std::holds_alternative<bool>(data);
  if constexpr(std::is_same<T,uint32_t>::value){auto p=std::get_if<int64_t>(&data);return p&&*p>=0&&*p<=UINT32_MAX;}
  if constexpr(std::is_same<T,int>::value){auto p=std::get_if<int64_t>(&data);return p&&*p>=INT32_MIN&&*p<=INT32_MAX;}
  return false;
 }
 template<class T>T as()const{
  if constexpr(std::is_same<T,const char*>::value){auto p=std::get_if<std::string>(&data);return p?p->c_str():nullptr;}
  else if constexpr(std::is_same<T,bool>::value)return std::get<bool>(data);
  else return T(std::get<int64_t>(data));
 }
 operator const char*()const{return as<const char*>();}
 const char* operator|(const char* fallback)const{const char* p=as<const char*>();return p?p:fallback;}
};
struct JsonDocument {
 std::map<std::string,Value> values;
 Value& operator[](const char* name){return values[name];}
 const Value& operator[](const char* name)const{auto i=values.find(name);static const Value missing;return i==values.end()?missing:i->second;}
};
static JsonDocument requestDoc,responseDoc;
static int responseCode=0;
static std::string responseError;
static bool authorized=true,originAllowed=true,requestValid=true;
static uint32_t nowMs=100;
uint32_t millis(){return nowMs;}
bool allowWrite(){return originAllowed;}
bool authorizeDevice(){return authorized;}
bool readRequest(JsonDocument& j){j=requestDoc;return requestValid;}
void jsonReply(int code,JsonDocument& j){responseCode=code;responseDoc=j;responseError="";}
void replyError(int code,const char* s){responseCode=code;responseError=s;}
void replyOK(){responseCode=200;responseError="";}
constexpr int HTTP_GET=0,HTTP_POST=1,BUTTON_PIN=3,LOW=0;
struct ServerStub {template<class F>void on(const char*,int,F){}} server;
struct {void reset(bool,uint32_t,bool){}} powerButton;
int digitalRead(int){return 1;}
void calibrateTouch(){}
static bool screenSleeping=false,cloudInFlight=false,networkPending=false,sleepPending=false,buttonPowerOffPending=false;
[[maybe_unused]] static bool prefsOk=true;
static uint32_t lastInteraction=0;
static bool pairing=false;
bool pairingActive(){return pairing;}
struct {bool activeValue=false;bool active(){return activeValue;}} focus;
struct {void touch(uint32_t){}} idleCompanion;
void setScreenSleeping(bool v){screenSleeping=v;}
void soundOff(){}
static int content=0;
namespace nuno_oled {inline void textFit(int&,const char*){}}
struct SerialStub {
 void println(const char*){}void flush(){}
 void printf(const char* f,...){va_list a;va_start(a,f);vprintf(f,a);va_end(a);}
} Serial;
static std::string hardwareId="abc123";
constexpr char FIRMWARE_VERSION[]="1.6.0",VIMO_OTA_IMAGE_IDENTITY[]="test-only";
static bool restarted=false,layoutEnabled=true,targetIsRunning=false;
struct {uint32_t getFlashChipSize(){return 0x400000;}void restart(){restarted=true;}} ESP;
using esp_err_t=int;using esp_ota_handle_t=uint32_t;
constexpr int ESP_OK=0,ESP_PARTITION_TYPE_APP=0,ESP_PARTITION_TYPE_DATA=1;
constexpr int ESP_PARTITION_SUBTYPE_APP_OTA_0=0x10,ESP_PARTITION_SUBTYPE_APP_OTA_1=0x11,ESP_PARTITION_SUBTYPE_DATA_OTA=0;
struct esp_partition_t {uint32_t address,size;};
static esp_partition_t app0{0x10000,0x1e0000},app1{0x1f0000,0x1e0000},otaData{0xe000,0x2000};
const esp_partition_t* esp_partition_find_first(int type,int sub,const char*){
 if(!layoutEnabled)return nullptr;
 if(type==0&&sub==0x10)return &app0;if(type==0&&sub==0x11)return &app1;if(type==1&&sub==0)return &otaData;return nullptr;
}
const esp_partition_t* esp_ota_get_running_partition(){return &app0;}
const esp_partition_t* esp_ota_get_next_update_partition(const void*){return targetIsRunning?&app0:&app1;}
struct esp_app_desc_t{uint8_t app_elf_sha256[32]={};};
static esp_app_desc_t description;
const esp_app_desc_t* esp_ota_get_app_description(){return &description;}
static unsigned begins=0,writes=0,ends=0,commits=0,aborts=0;
static bool beginFails=false,writeFails=false,endFails=false,commitFails=false,flashOpen=false;
static std::vector<uint8_t> flashBytes;
esp_err_t esp_ota_begin(const esp_partition_t* p,size_t,esp_ota_handle_t* h){assert(p==&app1);++begins;if(beginFails)return -1;flashOpen=true;flashBytes.clear();*h=7;return 0;}
esp_err_t esp_ota_write(esp_ota_handle_t,const void* p,size_t n){assert(flashOpen);++writes;if(writeFails)return -1;const auto* b=(const uint8_t*)p;flashBytes.insert(flashBytes.end(),b,b+n);return 0;}
esp_err_t esp_ota_abort(esp_ota_handle_t){assert(flashOpen);++aborts;flashOpen=false;return 0;}
esp_err_t esp_ota_end(esp_ota_handle_t){assert(flashOpen);++ends;flashOpen=false;return endFails?-1:0;}
esp_err_t esp_ota_set_boot_partition(const esp_partition_t* p){assert(p==&app1);++commits;return commitFails?-1:0;}
// Crypto API adapter to real host OpenSSL operations, not a mock signature pass.
constexpr int MBEDTLS_MD_SHA256=1,MBEDTLS_PK_RSA=1;
using mbedtls_md_info_t=EVP_MD;
struct mbedtls_md_context_t{EVP_MD_CTX* ctx=nullptr;};
const mbedtls_md_info_t* mbedtls_md_info_from_type(int){return EVP_sha256();}
void mbedtls_md_init(mbedtls_md_context_t* c){c->ctx=nullptr;}
int mbedtls_md_setup(mbedtls_md_context_t* c,const EVP_MD*,int){c->ctx=EVP_MD_CTX_new();return c->ctx?0:-1;}
int mbedtls_md_starts(mbedtls_md_context_t* c){return EVP_DigestInit_ex(c->ctx,EVP_sha256(),nullptr)==1?0:-1;}
int mbedtls_md_update(mbedtls_md_context_t* c,const uint8_t* p,size_t n){return EVP_DigestUpdate(c->ctx,p,n)==1?0:-1;}
int mbedtls_md_finish(mbedtls_md_context_t* c,uint8_t* b){unsigned n=0;return EVP_DigestFinal_ex(c->ctx,b,&n)==1&&n==32?0:-1;}
void mbedtls_md_free(mbedtls_md_context_t* c){EVP_MD_CTX_free(c->ctx);c->ctx=nullptr;}
int mbedtls_md(const EVP_MD*,const uint8_t* p,size_t n,uint8_t* b){unsigned l=0;return EVP_Digest(p,n,b,&l,EVP_sha256(),nullptr)==1&&l==32?0:-1;}
struct mbedtls_pk_context{EVP_PKEY* key=nullptr;};
void mbedtls_pk_init(mbedtls_pk_context* c){c->key=nullptr;}
int mbedtls_pk_parse_public_key(mbedtls_pk_context* c,const uint8_t* b,size_t n){BIO* bio=BIO_new_mem_buf(b,int(n));c->key=PEM_read_bio_PUBKEY(bio,nullptr,nullptr,nullptr);BIO_free(bio);return c->key?0:-1;}
int mbedtls_pk_can_do(mbedtls_pk_context* c,int){return c->key&&EVP_PKEY_base_id(c->key)==EVP_PKEY_RSA;}
size_t mbedtls_pk_get_bitlen(mbedtls_pk_context* c){return size_t(EVP_PKEY_bits(c->key));}
int mbedtls_pk_verify(mbedtls_pk_context* c,int,const uint8_t* digest,size_t n,const uint8_t* signature,size_t length){
 EVP_PKEY_CTX* ctx=EVP_PKEY_CTX_new(c->key,nullptr);if(!ctx)return -1;
 const bool ok=EVP_PKEY_verify_init(ctx)>0&&EVP_PKEY_CTX_set_rsa_padding(ctx,RSA_PKCS1_PADDING)>0
  &&EVP_PKEY_CTX_set_signature_md(ctx,EVP_sha256())>0&&EVP_PKEY_verify(ctx,signature,length,digest,n)==1;
 EVP_PKEY_CTX_free(ctx);return ok?0:-1;
}
void mbedtls_pk_free(mbedtls_pk_context* c){EVP_PKEY_free(c->key);c->key=nullptr;}
int mbedtls_base64_decode(uint8_t* out,size_t cap,size_t* used,const uint8_t* p,size_t n){
 if(!n||n%4)return -1;std::vector<uint8_t> temp(n/4*3+1);int size=EVP_DecodeBlock(temp.data(),p,int(n));if(size<0)return -1;
 if(p[n-1]=='=')--size;if(p[n-2]=='=')--size;if(size<0||size_t(size)>cap)return -1;
 memcpy(out,temp.data(),size_t(size));*used=size_t(size);return 0;
}
std::string encode64(const uint8_t* p,size_t n){std::string s((n+2)/3*4,'\0');EVP_EncodeBlock((unsigned char*)s.data(),p,int(n));return s;}
bool otaBusy();
