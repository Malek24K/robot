#include <cassert>
#include <cstdio>
#include <initializer_list>
#include "../VIMO_ESP32C3/Buzzer.h"
int main(){
 using namespace nuno_sound;Sequencer s;
 assert(!s.active()&&s.tick(0)==0);
 s.start(Pattern::Notice,10);assert(s.tick(10)==2700);assert(s.tick(190)==0);
 assert(s.tick(245)==3300);assert(s.tick(465)==0&&!s.active());
 s.start(Pattern::Message,0);assert(s.tick(0)==2400);assert(s.tick(190)==0);
 assert(s.tick(255)==3000);assert(s.tick(800)==0&&!s.active());
 for(auto p:{Pattern::IdleGentle,Pattern::IdleStrong}){
  for(uint32_t origin:{uint32_t(100),uint32_t(UINT32_MAX-800)}){
   const uint32_t limit=p==Pattern::IdleGentle?2000:5000;
   assert(s.start(p,origin,limit));
   unsigned on=0;for(uint32_t dt=0;dt<limit;++dt){on+=s.tick(origin+dt)>0;assert(s.active());}
   assert(on>limit*3/4);assert(s.tick(origin+limit)==0&&!s.active());
  }
 }
 s.start(Pattern::IdleStrong,0,10000);assert(s.tick(9999)>0);assert(s.tick(10000)==0);
 for(unsigned variation=0;variation<3;++variation){
  s.start(Pattern::Touch,0,0,variation);assert(s.tick(0)>0);assert(s.tick(10000)==0);
 }
 s.start(Pattern::Timer,0);assert(!s.start(Pattern::Touch,5));
 assert(!s.start(Pattern::IdleStrong,10));assert(s.pattern()==Pattern::Timer);
 s.stop();assert(s.tick(20)==0);
 s.start(Pattern::IdleGentle,0);assert(s.start(Pattern::Message,100));
 assert(s.pattern()==Pattern::Message);
 s.stop();s.start(Pattern::IdleStrong,10);assert(s.tick(9)>0&&s.active()); // stale caller
 assert(s.tick(20000)==0&&!s.active());
 s.start(Pattern::Timer,UINT32_MAX-50);assert(s.tick(UINT32_MAX-50)==2600);
 assert(s.tick(5000)==0&&!s.active());
 puts("PASS: exact 2s/5s/10s deadlines, all melodies, silence, priorities, stop, stale timestamps and rollover.");
}
