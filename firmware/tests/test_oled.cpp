#include <cassert>
#include <cstdio>
#include <string>
#include <Adafruit_GFX.h>
#include "../VIMO_ESP32C3/FaceAnimator.h"
#include "../VIMO_ESP32C3/OledLayout.h"
void save(GFXcanvas1& c,const std::string& path){
 FILE* f=fopen(path.c_str(),"wb");assert(f);fprintf(f,"P4\n%d %d\n",c.width(),c.height());
 fwrite(c.getBuffer(),1,((c.width()+7)/8)*c.height(),f);fclose(f);
}
void margin(GFXcanvas1& c){
 for(int y=0;y<42;++y)for(int x=0;x<128;++x)
  if(c.getPixel(x,y))assert(x>=4 && x<124 && y>=2 && y<40);
}
int main(int argc,char** argv){
 assert(argc==2);std::string dir=argv[1];
 const char* names[]={"neutral","happy","love","sleepy","sad","angry"};
 const char* people[]={"calm","playful","curious"};
 GFXcanvas1 body(128,42),frame(128,64);unsigned frames=0;
 for(auto name:names){
  nuno_face::Animator a;body.fillScreen(0);a.draw(body,0,nuno_face::moodFrom(name),"curious");margin(body);
  frame.fillScreen(0);frame.drawBitmap(0,20,body.getBuffer(),128,42,1);nuno_oled::status(frame,true,true,false);
  save(frame,dir+"/"+name+".pbm");
 }
 for(auto person:people)for(uint32_t offset:{uint32_t(0),UINT32_MAX-5000}){
  nuno_face::Animator a;
  for(uint32_t t=0;t<30000;t+=33){
   body.fillScreen(0);a.draw(body,t+offset,nuno_face::moodFrom(names[(t/4000)%6]),person);margin(body);++frames;
  }
 }
 // Compact Wi-Fi icon bounds, with and without the disconnected slash.
 for(bool connected:{false,true}){
  frame.fillScreen(0);nuno_oled::status(frame,connected,false,false);
  for(int y=0;y<64;++y)for(int x=0;x<128;++x)if(frame.getPixel(x,y))assert(x>=4 && x<=14 && y>=3 && y<=12);
 }
 // Status alone may only illuminate yellow rows, for every icon combination.
 for(int bits=0;bits<8;++bits){
  frame.fillScreen(0);nuno_oled::status(frame,bits&1,bits&2,bits&4);
  for(int y=16;y<64;++y)for(int x=0;x<128;++x)assert(!frame.getPixel(x,y));
  if(bits==0)save(frame,dir+"/wifi_off.pbm");
 }
 for(const char* text:{"Hello","DRINK WATER","FIRST\nSECOND","ONE\n\nTWO","SLEEP IN 3 SEC\nRelease the head","BREAK COMPLETE\nReady when you are"}){
  body.fillScreen(0);nuno_oled::textFit(body,text);margin(body);
 }
 // Legacy frame downsampling cannot enter either safety margin.
 uint8_t legacy[1024],converted[672];memset(legacy,255,sizeof(legacy));
 nuno_oled::legacyBitmapToBody(legacy,converted);
 body.fillScreen(0);body.drawBitmap(0,0,converted,128,42,1);margin(body);
 // Animated preview runs the same C++ renderer as the firmware.
 nuno_face::Animator animated;
 for(int i=0;i<480;++i){
  body.fillScreen(0);animated.draw(body,i*33,nuno_face::moodFrom(names[(i/80)%6]),"playful");
  frame.fillScreen(0);frame.drawBitmap(0,20,body.getBuffer(),128,42,1);nuno_oled::status(frame,i>=40,i>=100 && i<350,false);
  char name[64];snprintf(name,sizeof(name),"/frame_%03d.pbm",i);save(frame,dir+name);
 }
 printf("PASS: %u animated frames, all moods/personalities, rollover, body margins, status isolation and legacy bitmap.\n",frames);
}
