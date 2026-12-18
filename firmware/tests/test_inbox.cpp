#include <cassert>
#include <cstdio>
#include <cstring>
#include <initializer_list>
#include "../VIMO_ESP32C3/Inbox.h"
int main(){
 using vimo::Inbox;Inbox m;assert(!m.available());assert(!m.visible(0));
 m.text("Hello");assert(m.available()&&!m.hasBitmap()&&m.count()==1);
 assert(!m.visible(10));assert(!m.visible(2009));assert(m.visible(2010));
 m.text("Unread");assert(!m.visible(0));m.leave();assert(!m.visible(9000));
 assert(!m.visible(10999));assert(m.visible(11000));
 uint8_t data[8][Inbox::FrameBytes];for(int i=0;i<8;++i)memset(data[i],i+1,Inbox::FrameBytes);
 assert(!m.frames(nullptr,1));assert(!m.frames(&data[0][0],0));assert(!m.frames(&data[0][0],9));
 for(uint32_t base:{uint32_t(0),uint32_t(UINT32_MAX-2000)}){
  assert(m.frames(&data[0][0],8));
  for(uint32_t page=0;page<8;++page){
   assert(!m.visible(base+page*4000));assert(m.page()==page);
   assert(m.frame()[0]==page+1);
   assert(m.visible(base+page*4000+2000)==(page==7));
  }
  assert(m.visible(base+32000));assert(m.page()==0);
 }
 char huge[900];memset(huge,'x',899);huge[899]=0;m.text(huge);assert(strlen(m.text())==400);
 m.clear();assert(!m.available()&&m.count()==0&&!m.visible(0));
 puts("PASS: latest-message retention, eight-page reader, bounds, no false reads when hidden, 2s/page dwell and rollover.");
}
