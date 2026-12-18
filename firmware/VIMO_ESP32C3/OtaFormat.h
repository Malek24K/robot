#pragma once
// Portable wire-format checks; shared by firmware and host tests. No heap use.
#include <stdint.h>
#include <stddef.h>
#include <string.h>
#include <stdio.h>
namespace vimo_ota {
constexpr uint32_t MaxImageBytes = 0x1E0000; // min_spiffs: 1,966,080 bytes/slot
constexpr uint32_t ChunkBytes = 4096;
constexpr uint32_t IdleTimeoutMs = 120000;
constexpr uint32_t TotalTimeoutMs = 600000;
constexpr char Product[] = "VIMO";
constexpr char Board[] = "esp32c3-supermini-4mb";
constexpr char Layout[] = "esp32c3-4m-min-spiffs-v1";
inline bool lowerHex(const char* s, size_t n) {
  if (!s || strlen(s) != n) return false;
  for (size_t i=0;i<n;++i) if (!((s[i]>='0'&&s[i]<='9')||(s[i]>='a'&&s[i]<='f'))) return false;
  return true;
}
inline bool versionCode(const char* s, uint32_t& result) {
  if (!s || !*s || strlen(s)>11) return false;
  uint32_t parts[3]={}; const char* p=s;
  for (unsigned n=0;n<3;++n) {
    const char* start=p;
    while (*p>='0' && *p<='9') { parts[n]=parts[n]*10+unsigned(*p++-'0'); if(parts[n]>999)return false; }
    if(p==start || (p-start>1 && *start=='0')) return false;
    if(n<2) { if(*p++!='.')return false; } else if(*p!='\0')return false;
  }
  result=parts[0]*1000000UL+parts[1]*1000UL+parts[2]; return true;
}
inline bool constantSame(const uint8_t* a,const uint8_t* b,size_t n) {
  uint8_t d=0;for(size_t i=0;i<n;++i)d|=a[i]^b[i];return d==0;
}
inline void hex(const uint8_t* p,size_t n,char* out) {
  static const char digits[]="0123456789abcdef";
  for(size_t i=0;i<n;++i){out[i*2]=digits[p[i]>>4];out[i*2+1]=digits[p[i]&15];}out[n*2]=0;
}
struct Metadata {
  char version[12]={}; uint32_t imageSize=0;
  char imageSha[65]={},elfSha[65]={},keyId[17]={};
};
inline bool validMetadata(const Metadata& m) {
  uint32_t v=0;return versionCode(m.version,v)&&m.imageSize>=1024&&m.imageSize<=MaxImageBytes
    &&lowerHex(m.imageSha,64)&&lowerHex(m.elfSha,64)&&lowerHex(m.keyId,16);
}
inline bool canonical(const Metadata& m,char* out,size_t capacity) {
  if(!validMetadata(m))return false;
  const int n=snprintf(out,capacity,"VIMO-OTA-1\nVIMO\n%s\n%s\n%s\n%lu\n%s\n%s\n%s\n",
    Board,Layout,m.version,(unsigned long)m.imageSize,m.imageSha,m.elfSha,m.keyId);
  return n>0&&size_t(n)<capacity;
}
inline bool appPrefix(const uint8_t* bytes,size_t n,const Metadata& m) {
  if(n<256 || bytes[0]!=0xE9 || bytes[1]<1 || bytes[1]>16 || bytes[12]!=5 || bytes[13]!=0) return false;
  // ESP32-C3 app descriptor starts at 24-byte image header + 8-byte segment header.
  if(bytes[32]!=0x32 || bytes[33]!=0x54 || bytes[34]!=0xCD || bytes[35]!=0xAB) return false;
  char digest[65];hex(bytes+176,32,digest);return strcmp(digest,m.elfSha)==0;
}
// Only the immediately previous, byte-identical chunk can be retried. This avoids
// a second flash write after a response is lost. Other offsets never overwrite.
struct Cursor {
  uint32_t expected=0,received=0,lastOffset=0,lastLength=0,started=0,lastActivity=0;
  uint8_t lastDigest[32]={};
  void begin(uint32_t size,uint32_t now){expected=size;received=lastOffset=lastLength=0;started=lastActivity=now;memset(lastDigest,0,32);}
  bool expired(uint32_t now)const{return uint32_t(now-lastActivity)>=IdleTimeoutMs||uint32_t(now-started)>=TotalTimeoutMs;}
  int accept(uint32_t offset,uint32_t length,const uint8_t* digest)const {
    if(!length||length>ChunkBytes||offset>expected||length>expected-offset)return -1;
    if(lastLength && offset==lastOffset && length==lastLength) return constantSame(digest,lastDigest,32)?1:-2;
    return offset==received?0:-1;
  }
  void written(uint32_t length,const uint8_t* digest,uint32_t now){lastOffset=received;lastLength=length;received+=length;memcpy(lastDigest,digest,32);lastActivity=now;}
  bool complete()const{return expected>0&&received==expected;}
};
} // namespace vimo_ota
