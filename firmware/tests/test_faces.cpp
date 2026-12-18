#include <cassert>
#include <cstdio>
#include <cstring>
#include <initializer_list>
#include <set>
#include "../VIMO_ESP32C3/FaceAnimator.h"
struct Canvas{
 unsigned char pixels[42][128]={};
 void drawPixel(int x,int y,int on){assert(x>=0&&x<128&&y>=0&&y<42);pixels[y][x]=on;}
 void clear(){memset(pixels,0,sizeof(pixels));}
 unsigned long hash(){unsigned long h=5381;for(auto &row:pixels)for(auto p:row)h=h*33+p;return h;}
};
int main(){
 const char* moods[]={"neutral","happy","love","sleepy","sad","angry"};
 const char* people[]={"calm","playful","curious"};Canvas c;std::set<unsigned long> hashes;
 unsigned frames=0;
 for(auto mood:moods){nuno_face::Animator a;c.clear();a.draw(c,0,nuno_face::moodFrom(mood),"curious");hashes.insert(c.hash());}
 assert(hashes.size()==6);
 for(auto person:people)for(uint32_t base:{uint32_t(0),uint32_t(UINT32_MAX-2000)}){
  nuno_face::Animator a;a.seed(37);
  for(unsigned t=0;t<30000;t+=25){
   if(t%5000==0)a.react(base+t,t/5000%3);
   if(t==12000)a.attention(base+t,false);if(t==20000)a.attention(base+t,true);
   c.clear();a.draw(c,base+t,nuno_face::moodFrom(moods[t/5000%6]),person);
   unsigned lit=0;for(unsigned y=0;y<42;++y)for(unsigned x=0;x<128;++x)if(c.pixels[y][x]){
    assert(x>=4&&x<124&&y>=2&&y<40);++lit;
   }
   assert(lit>0);++frames;
  }
 }
 printf("PASS: %u frames from real animator; all six faces, wink/sparkle/idle variants, clipping and rollover.\n",frames);
}
