#include "../VIMO_ESP32C3/OtaFormat.h"
#include <cassert>
#include <cstdio>
#include <cstring>
using namespace vimo_ota;
int main(){
 uint32_t v=0;assert(versionCode("1.6.0",v)&&v==1006000);
 const char* bad[]={"","01.6.0","1.06.0","1.6","1.6.0.1","1.6.0-beta","-1.0.0","1000.0.0","1.0.0\n"};
 for(auto* s:bad){assert(!versionCode(s,v));}
 assert(versionCode("999.999.999",v)&&v==999999999);
 Metadata m;strcpy(m.version,"1.6.1");m.imageSize=1024;memset(m.imageSha,'a',64);memset(m.elfSha,'b',64);memset(m.keyId,'c',16);
 assert(validMetadata(m));char out[384];assert(canonical(m,out,sizeof(out)));
 assert(strstr(out,"VIMO-OTA-1\nVIMO\nesp32c3-supermini-4mb\nesp32c3-4m-min-spiffs-v1\n1.6.1\n1024\n")==out);
 assert(!canonical(m,out,10));m.imageSize=MaxImageBytes+1;assert(!validMetadata(m));m.imageSize=1024;
 uint8_t image[256]={};image[0]=0xe9;image[1]=1;image[12]=5;image[32]=0x32;image[33]=0x54;image[34]=0xcd;image[35]=0xab;
 memset(image+176,0xbb,32);assert(appPrefix(image,sizeof(image),m));image[12]=9;assert(!appPrefix(image,sizeof(image),m));image[12]=5;assert(!appPrefix(image,200,m));
 Cursor c;uint8_t hash[32]={1},other[32]={2};c.begin(10000,0xfffffff0U);
 assert(!c.expired(0x10));assert(c.accept(0,4096,hash)==0);c.written(4096,hash,0x10);
 assert(c.received==4096&&c.accept(0,4096,hash)==1&&c.accept(0,4096,other)==-2);
 assert(c.accept(4095,2,hash)==-1&&c.accept(9999,2,hash)==-1&&c.accept(4096,0,hash)==-1);
 assert(c.accept(4096,4096,hash)==0);c.written(4096,hash,0x20);assert(!c.complete());
 assert(c.accept(8192,1808,hash)==0);c.written(1808,hash,0x30);assert(c.complete());
 assert(c.expired(0x30+IdleTimeoutMs));
 c.begin(1024,0);for(unsigned now=50000;now<TotalTimeoutMs;now+=50000){c.lastActivity=now;assert(!c.expired(now));}
 assert(c.expired(TotalTimeoutMs));
 // Exercise boundaries and exact-size ACK behavior for all small lengths.
 unsigned cases=0;
 for(unsigned n=1;n<=4096;++n){c.begin(n,10);assert(c.accept(0,n,hash)==0);c.written(n,hash,20);assert(c.complete());assert(c.accept(0,n,hash)==1);++cases;}
 printf("PASS: format/version/header validation, overflow-safe cursor, timeout wrap and %u chunk boundaries\n",cases);
}
