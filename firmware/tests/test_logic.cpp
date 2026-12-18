#include <cassert>
#include <iostream>
#include "../VIMO_ESP32C3/Logic.h"
int main(){
  using namespace nuno;
  FocusTimer f;
  assert(!f.active() && f.remaining(100)==0);
  f.start(60000,30000,1000);
  assert(f.remaining(16000)==45000);
  f.togglePause(16000);assert(f.paused && f.remaining(900000)==45000);
  f.togglePause(1000000);assert(!f.paused && f.remaining(1010000)==35000);
  assert(f.tick(1045000)==FocusDone && f.completed==1 && f.phase==Phase::Break);
  assert(f.remaining(1045000)==30000);
  assert(f.tick(1075000)==BreakDone && !f.active());
  assert(f.tick(2000000)==NoEvent && f.completed==1);
  f.start(1000,2000,0);assert(f.tick(1500)==FocusDone);assert(f.remaining(1500)==1500);
  assert(f.tick(3000)==BreakDone);
  f.start(1000,2000,0);assert(f.tick(6000)==(FocusDone|BreakDone));assert(!f.active());
  f.start(1000,0,0);assert(f.tick(1000)==FocusDone && !f.active());
  f.start(1000,2000,0xfffffff0U);
  assert(f.remaining(0x00000054U)==900);
  assert(f.tick(0x000003d8U)==FocusDone);
  f.cancel();assert(!f.paused && f.remaining(0)==0);
  assert(!validMinutes(0,120) && validMinutes(120,120) && !validMinutes(121,120));
  // 2024-01-01 is Monday. UTC 06:00 is local 09:00 at UTC+3.
  constexpr int64_t epoch=1704088800LL;
  assert(localMinute(epoch,180)==540);
  assert(weekdayMondayZero(localDay(epoch,180))==0);
  assert(routineDue(true,540,1,-1,epoch,180));
  assert(!routineDue(true,540,2,-1,epoch,180));
  assert(!routineDue(true,540,127,localDay(epoch,180),epoch,180));
  assert(!routineDue(false,540,127,-1,epoch,180));
  assert(!routineDue(true,540,127,-1,0,180));
  assert(!routineDue(true,541,127,-1,epoch,180));
  assert(localMinute(1704067200LL,-60)==1380);
  std::cout<<"PASS: timer pause/resume, focus/break transitions, late polling, millis rollover, schedule/day/timezone guards.\n";
}
