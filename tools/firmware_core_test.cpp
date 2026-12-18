#include <cassert>
#include <iostream>
#include "../firmware/NunoRobot/RobotCore.h"
using namespace nuno;
int main() {
  const int64_t wall = 1800000000000LL;
  FocusEngine a;
  assert(!a.start(0, 0, 60, 0));
  assert(!a.start(0, wall, 59, 0));
  assert(!a.start(0, wall, 10801, 0));
  assert(!a.start(0, wall, 60, 1801));
  assert(a.start(0, wall, 60, 10));
  assert(!a.start(0, wall, 60, 10));
  assert(a.remainingSeconds(12500) == 48);
  assert(a.pause(12500));
  assert(a.remainingSeconds(999999) == 48);
  assert(a.resume(100000, wall + 100000));
  assert(a.remainingMs(100000) == 47500);
  assert(!a.tick(147499, wall + 147499));
  assert(a.tick(147500, wall + 147500));
  assert(a.phase == FocusPhase::rest && a.completedTotal == 1);
  assert(a.focusMinutesTotal == 1 && a.remainingSeconds(147500) == 10);
  assert(a.tick(157500, wall + 157500));
  assert(a.status == FocusStatus::completed && a.completedTotal == 1);
  assert(!a.tick(9999999, wall + 9999999));
  a.cancel(); assert(a.status == FocusStatus::idle && a.completedTotal == 1);
  assert(a.start(0, wall, 60, 10));
  assert(a.tick(70000, wall + 70000)); // Delayed loop crosses both phases.
  assert(a.status == FocusStatus::completed && a.completedTotal == 2);
  FocusEngine b;
  b.status = FocusStatus::waiting_clock; b.focusSeconds = 60; b.breakSeconds = 10;
  b.deadlineWallMs = wall + 60000;
  assert(!b.recover(0, 0));
  assert(b.recover(1000, wall + 30000));
  assert(b.remainingSeconds(1000) == 30);
  assert(b.tick(31000, wall + 60000));
  assert(b.completedTotal == 1 && b.phase == FocusPhase::rest);
  FocusEngine c;
  c.status = FocusStatus::waiting_clock; c.focusSeconds = 60; c.breakSeconds = 10;
  c.deadlineWallMs = wall + 60000;
  assert(c.recover(1000, wall + 900000));
  assert(c.status == FocusStatus::completed && c.completedTotal == 1);
  FocusEngine d;
  assert(d.start(0, wall, 60, 0));
  d.rebaseWall(5000, wall + 999999);
  assert(d.remainingSeconds(5000) == 55); // NTP cannot change an active monotonic timer.
  assert(d.tick(60000, wall + 1054999));
  assert(d.status == FocusStatus::completed && d.completedTotal == 1);
  // Monday 2026-10-05 06:00 UTC is 09:00 at UTC+3.
  const int64_t monday = 1791180000LL;
  assert(shouldFireRoutine(monday, 180, 540, 1, -1));
  assert(!shouldFireRoutine(monday, 180, 540, 2, -1));
  assert(!shouldFireRoutine(monday, 180, 541, 127, -1));
  const int64_t localDay = (monday + 180*60) / 86400;
  assert(!shouldFireRoutine(monday + 30, 180, 540, 127, localDay));
  assert(!shouldFireRoutine(monday, 180, 540, 0, -1));
  assert(!shouldFireRoutine(0, 180, 540, 127, -1));
  std::cout << "PASS: timer validation, start, duplicate-start guard, pause/resume, break, "
               "completion once, cancel, delayed loop, reboot recovery, clock changes, "
               "weekday masks and routine deduplication.\n";
}
