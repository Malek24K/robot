#pragma once
// Host adapters for the *actual* KidsRuntime.h. No physical device is accessed.
// HTTP/NVS/clock/display are simulated; JSON and HMAC use real library code.
#include <algorithm>
#include <stdint.h>
#include <stddef.h>
#include <string.h>
#include <stdio.h>
#include <time.h>
#include <sys/time.h>
#include <string>
#include <map>
#include <vector>
#include <functional>
#include <stdexcept>
#include <openssl/hmac.h>
#include <openssl/evp.h>

#define VIMO_KIDS_ENABLED 1
#define ESP_ARDUINO_VERSION_MAJOR 2
#define BUZZER_PIN 5
#define BUTTON_PIN 3
#define LOW 0
#define HIGH 1
#define MALLOC_CAP_8BIT 1
#define PROGMEM

using std::min;
using std::max;
class String : public std::string {
 public:
  using std::string::string;
  using std::string::operator=;
  String() = default;
  String(const std::string& s) : std::string(s) {}
  bool isEmpty() const { return empty(); }
  bool startsWith(const char* s) const { return compare(0,strlen(s),s)==0; }
  void trim() {
    const size_t begin=find_first_not_of(" \r\n\t"),end=find_last_not_of(" \r\n\t");
    if(begin==npos) clear(); else *this=substr(begin,end-begin+1);
  }
};
#include <ArduinoJson.h>

namespace runtime_host {
static uint32_t now=100,clockAt=100,rng=0x5b01a3cdu;
static int64_t clockMs=0;
static bool homeNetwork=true,pairing=false,ota=false;
static bool failOpen=false;
static std::string failWriteKey;
static std::string cutAfterKey;
struct PowerLoss : std::runtime_error { PowerLoss():std::runtime_error("simulated power interruption"){} };
static unsigned writes=0;
typedef std::map<std::string,std::vector<uint8_t> > Store;
static std::map<std::string,Store> nvs;
}
inline uint32_t millis(){return runtime_host::now;}
inline time_t runtimeTime(time_t* result) {
  const time_t value=static_cast<time_t>((runtime_host::clockMs+
    uint32_t(runtime_host::now-runtime_host::clockAt))/1000);
  if(result)*result=value;
  return value;
}
inline int runtimeSettimeofday(const timeval* value,const void*) {
  runtime_host::clockMs=int64_t(value->tv_sec)*1000+value->tv_usec/1000;
  runtime_host::clockAt=runtime_host::now;return 0;
}
inline uint32_t esp_random(){uint32_t& x=runtime_host::rng;x^=x<<13;x^=x>>17;x^=x<<5;return x;}
inline void esp_fill_random(void* pointer,size_t count) {
  uint8_t* p=static_cast<uint8_t*>(pointer);
  for(size_t i=0;i<count;++i)p[i]=static_cast<uint8_t>(esp_random());
}
inline String randomHex(size_t bytes) {
  static const char hex[]="0123456789abcdef";String out;
  for(size_t i=0;i<bytes;++i){const uint8_t b=uint8_t(esp_random());out+=hex[b>>4];out+=hex[b&15];}
  return out;
}

typedef int esp_err_t;
typedef int nvs_handle_t;
static const int ESP_OK=0,ESP_ERR_NVS_NOT_FOUND=4354,NVS_READONLY=1;
inline esp_err_t nvs_open(const char* name,int,nvs_handle_t* handle) {
  if(runtime_host::failOpen)return -1;
  if(!runtime_host::nvs.count(name))return ESP_ERR_NVS_NOT_FOUND;
  *handle=1;return ESP_OK;
}
inline void nvs_close(nvs_handle_t){}
class Preferences {
 public:
  bool begin(const char* name,bool readOnly=false) {
    if(runtime_host::failOpen)return false;
    if(readOnly&&!runtime_host::nvs.count(name))return false;
    name_=name;readOnly_=readOnly;runtime_host::nvs[name_];return true;
  }
  bool isKey(const char* key) const {
    const auto ns=runtime_host::nvs.find(name_);
    return ns!=runtime_host::nvs.end()&&ns->second.count(key);
  }
  size_t getBytesLength(const char* key) const {
    if(!isKey(key))return 0;return runtime_host::nvs.at(name_).at(key).size();
  }
  size_t putBytes(const char* key,const void* bytes,size_t size) {
    if(name_.empty()||readOnly_||runtime_host::failWriteKey==key)return 0;
    const uint8_t* p=static_cast<const uint8_t*>(bytes);
    runtime_host::nvs[name_][key]=std::vector<uint8_t>(p,p+size);++runtime_host::writes;
    if(runtime_host::cutAfterKey==key)throw runtime_host::PowerLoss();
    return size;
  }
  size_t getBytes(const char* key,void* bytes,size_t capacity) const {
    if(!isKey(key))return 0;const auto& value=runtime_host::nvs.at(name_).at(key);
    if(capacity<value.size())return 0;memcpy(bytes,value.data(),value.size());return value.size();
  }
  size_t putBool(const char* key,bool v){const uint8_t b=v?1:0;return putBytes(key,&b,1);}
  bool getBool(const char* key,bool fallback=false)const{
    uint8_t b=0;return getBytesLength(key)==1&&getBytes(key,&b,1)==1?(b!=0):fallback;
  }
  size_t putUChar(const char* key,uint8_t v){return putBytes(key,&v,1);}
  uint8_t getUChar(const char* key,uint8_t fallback=0)const{
    uint8_t b=0;return getBytesLength(key)==1&&getBytes(key,&b,1)==1?b:fallback;
  }
  size_t putInt(const char* key,int v){return putBytes(key,&v,sizeof(v));}
  int getInt(const char* key,int fallback=0)const{
    int v=0;return getBytesLength(key)==sizeof(v)&&getBytes(key,&v,sizeof(v))==sizeof(v)?v:fallback;
  }
 private:
  std::string name_;
  bool readOnly_=false;
};

enum HTTPMethod {HTTP_GET,HTTP_POST,HTTP_PUT,HTTP_DELETE};
class HostWebServer {
 public:
  typedef std::function<void()> Handler;
  std::map<std::pair<std::string,int>,Handler> routes;
  std::map<std::string,String> headers,args;
  String path,host="192.168.1.99",response;
  int code=0;
  HTTPMethod verb=HTTP_GET;
  void on(const char* uri,HTTPMethod method,Handler handler){routes[{uri,method}]=handler;}
  String header(const char* key)const{const auto i=headers.find(key);return i==headers.end()?String():i->second;}
  bool hasHeader(const char* key)const{return headers.count(key)!=0;}
  bool hasArg(const char* key)const{return args.count(key)!=0;}
  String arg(const char* key)const{const auto i=args.find(key);return i==args.end()?String():i->second;}
  String uri()const{return path;}
  HTTPMethod method()const{return verb;}
  String hostHeader()const{return host;}
  void sendHeader(const char*,const char*){}
  void send(int status,const char*,const String& body){code=status;response=body;}
  void send_P(int status,const char*,const char* body){code=status;response=body;}
  void prepare(HTTPMethod method,const char* uri,const JsonDocument* body=nullptr,
      const String& token="",const String& deviceKey=""){
    headers.clear();args.clear();path=uri;verb=method;code=0;response.clear();
    if(body){std::string json;serializeJson(*body,json);args["plain"]=json;}
    if(!token.empty())headers["X-Kids-Session"]=token;
    if(!deviceKey.empty())headers["X-Device-Key"]=deviceKey;
  }
  void invoke(){
    const auto it=routes.find({std::string(path),verb});
    if(it==routes.end()){code=404;return;}it->second();
  }
};
static HostWebServer server;
inline void jsonReply(int status,JsonDocument& json){std::string s;serializeJson(json,s);server.send(status,"application/json",s);}
inline void replyError(int status,const char* error){JsonDocument j;j["ok"]=false;j["error"]=error;jsonReply(status,j);}
inline void replyOK(){JsonDocument j;j["ok"]=true;jsonReply(200,j);}
inline bool readRequest(JsonDocument& json){
  if(!server.hasArg("plain")){replyError(400,"JSON body required");return false;}
  if(server.arg("plain").length()>10000){replyError(413,"Request too large");return false;}
  if(deserializeJson(json,server.arg("plain").c_str())||!json.is<JsonObject>()){
    replyError(400,"Invalid JSON object");return false;}
  return true;
}
inline bool requireHomeRequest(){if(runtime_host::homeNetwork)return true;replyError(403,"home_network_only");return false;}
bool kidsGateMutation();
static String apiKey="synthetic-device-key";
inline bool otaBusy(){return runtime_host::ota;}
inline bool pairingActive(){return runtime_host::pairing;}

// The real runtime calls mbedTLS's keyed/reset/update/finish interface. This
// bounded shim computes each HMAC with OpenSSL; PBKDF2 scheduling stays real.
struct mbedtls_md_context_t {uint8_t key[64],data[64];size_t keySize=0,dataSize=0;};
struct mbedtls_md_info_t {};
static const int MBEDTLS_MD_SHA256=1;
inline void mbedtls_md_init(mbedtls_md_context_t* c){memset(c->key,0,64);memset(c->data,0,64);c->keySize=c->dataSize=0;}
inline void mbedtls_md_free(mbedtls_md_context_t* c){mbedtls_md_init(c);}
inline const mbedtls_md_info_t* mbedtls_md_info_from_type(int){static mbedtls_md_info_t info;return &info;}
inline int mbedtls_md_setup(mbedtls_md_context_t*,const mbedtls_md_info_t*,int){return 0;}
inline int mbedtls_md_hmac_starts(mbedtls_md_context_t* c,const uint8_t* key,size_t size){
  if(size>64)return -1;memcpy(c->key,key,size);c->keySize=size;c->dataSize=0;return 0;
}
inline int mbedtls_md_hmac_reset(mbedtls_md_context_t* c){c->dataSize=0;return 0;}
inline int mbedtls_md_hmac_update(mbedtls_md_context_t* c,const uint8_t* bytes,size_t size){
  if(c->dataSize+size>64)return -1;memcpy(c->data+c->dataSize,bytes,size);c->dataSize+=size;return 0;
}
inline int mbedtls_md_hmac_finish(mbedtls_md_context_t* c,uint8_t* output){
  unsigned length=0;
  return HMAC(EVP_sha256(),c->key,int(c->keySize),c->data,c->dataSize,output,&length)&&length==32?0:-1;
}
inline int mbedtls_base64_decode(uint8_t* output,size_t cap,size_t* written,const uint8_t* input,size_t size){
  if(size>344||size%4)return -1;uint8_t temp[260];
  const int count=EVP_DecodeBlock(temp,input,int(size));if(count<0)return -1;
  size_t actual=size_t(count);if(size&&input[size-1]=='=')--actual;if(size>1&&input[size-2]=='=')--actual;
  if(actual>cap)return -1;memcpy(output,temp,actual);*written=actual;return 0;
}

// Pixels are irrelevant to this security harness; the actual GFX rendering has
// a separate test. Only an inert drawing surface is supplied here.
class Adafruit_GFX {
 public:
  template<class... T>void drawBitmap(T...){}
  template<class... T>void drawCircle(T...){}
  template<class... T>void drawFastHLine(T...){}
  template<class... T>void drawFastVLine(T...){}
  template<class... T>void drawPixel(T...){}
  template<class... T>void drawRoundRect(T...){}
  template<class... T>void fillCircle(T...){}
  template<class... T>void fillRect(T...){}
  template<class... T>void fillRoundRect(T...){}
  template<class... T>void fillScreen(T...){}
  template<class... T>void print(T...){}
  template<class... T>void setCursor(T...){}
  template<class... T>void setFont(T...){}
  template<class... T>void setTextColor(T...){}
  template<class... T>void setTextSize(T...){}
  template<class... T>void setTextWrap(T...){}
};
struct HostOLED:Adafruit_GFX {void clearDisplay(){}void display(){}};
static HostOLED oled;
struct HostFocus{bool on=false;bool active()const{return on;}};
static HostFocus focus;
struct HostEditor{void close(){}};static HostEditor focusEditor;
struct HostGestures{void reset(){}};static HostGestures touchGestures;
struct HostPower{void reset(bool,uint32_t,bool=true){}};static HostPower powerButton;
struct HostScreens{void showFace(){}};static HostScreens buttonScreens;
struct HostIdle{void touch(uint32_t){}};static HostIdle idleCompanion;
static bool displayOk=true,sleepPending=false,buttonPowerOffPending=false;
static bool soundEnabled=true,buzzerActive=false,buzzerAttached=true,prefsOk=true;
static bool facePreviewActive=false,notificationIsMessage=false,cloudShowing=false;
static uint32_t notificationDuration=0,cloudGeneration=0,lastInteraction=0;
static String shownId;
static int utcOffsetMinutes=0;
static Preferences prefs;
inline void xQueueReset(void*){}
inline void setScreenSleeping(bool){}
inline void calibrateTouch(){}
inline int digitalRead(int){return HIGH;}
inline void soundOff(){}
inline void soundWrite(uint16_t){}
inline void ledcWrite(int,int){}
inline void notifyScreen(const char*,const char*,uint32_t){}
struct HostESP{uint32_t getFreeHeap()const{return 120000;}};
static HostESP ESP;
inline uint32_t heap_caps_get_largest_free_block(int){return 80000;}
