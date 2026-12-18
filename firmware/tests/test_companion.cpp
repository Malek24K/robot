#include <cassert>
#include <cstdio>
#include <cstring>
#include <initializer_list>
#include "../VIMO_ESP32C3/Companion.h"
#include "../VIMO_ESP32C3/Config.h"
int main(){
 using namespace vimo;
 assert(IDLE_GENTLE_AFTER_MS==1800000 && IDLE_STRONG_AFTER_MS==5400000);
 for(uint32_t base:{uint32_t(100),uint32_t(UINT32_MAX-1000)}){
  IdleCompanion c;c.touch(base);
  auto tick=[&](uint32_t delta,bool allowed=true){return c.tick(base+delta,allowed,IDLE_GENTLE_AFTER_MS,IDLE_STRONG_AFTER_MS);};
  assert(tick(1799999)==IdleEvent::None);assert(tick(1800000)==IdleEvent::Gentle);
  assert(tick(1800001)==IdleEvent::None);assert(tick(3600000)==IdleEvent::None);
  assert(tick(5399999)==IdleEvent::None);assert(tick(5400000)==IdleEvent::Strong);
  assert(tick(10000000)==IdleEvent::None);assert(c.stage()==2);
  c.touch(base+10000000);assert(c.stage()==0);
  assert(c.tick(base+10000000+1800000,true,1800000,5400000)==IdleEvent::Gentle);
  c.touch(base);assert(tick(1800000,false)==IdleEvent::None);
  assert(tick(5400000,false)==IdleEvent::None);assert(c.stage()==0);
  assert(tick(5500000)==IdleEvent::Strong); // skip stale gentle alert after a busy period
  c.touch(base);assert(c.tick(base-1,true,1800000,5400000)==IdleEvent::None);
 }
 const char* names[]={"happy","love","neutral","sleepy","sad","angry"};
 for(auto current:names){bool seen[6]={};
  for(uint32_t e=0;e<10000;++e){const char* choice=randomMood(e,current);
   assert(strcmp(choice,current));for(int i=0;i<6;++i)if(!strcmp(choice,names[i]))seen[i]=true;}
  for(int i=0;i<6;++i)assert(seen[i]==bool(strcmp(names[i],current)));
 }
 for(uint32_t e=0;e<6;++e)assert(randomMood(e,"unknown"));
 puts("PASS: 30min + 60min semantics, one-shot alerts, mute/busy deferral, resets, no-repeat six-face selection and rollover.");
}
