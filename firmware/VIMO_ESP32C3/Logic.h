#pragma once
#include <stdint.h>

// No Arduino dependencies: the exact timer logic is also exercised by host tests.
namespace nuno {
enum class Phase : uint8_t { Idle, Focus, Break };
enum Event : uint8_t { NoEvent = 0, FocusDone = 1, BreakDone = 2 };
struct FocusTimer {
  Phase phase = Phase::Idle;
  bool paused = false;
  uint32_t since = 0, budget = 0, breakDuration = 0;
  unsigned completed = 0;
  bool active() const { return phase != Phase::Idle; }
  uint32_t remaining(uint32_t now) const {
    if (!active()) return 0;
    if (paused) return budget;
    const uint32_t elapsed = now - since; // rollover-safe for these bounded sessions
    return elapsed >= budget ? 0 : budget - elapsed;
  }
  void start(uint32_t focusMs, uint32_t breakMs, uint32_t now) {
    phase = Phase::Focus; paused = false; budget = focusMs;
    breakDuration = breakMs; since = now;
  }
  void cancel() { phase = Phase::Idle; paused = false; budget = 0; }
  uint8_t tick(uint32_t now) {
    if (!active() || paused) return NoEvent;
    uint32_t elapsed = now - since;
    if (elapsed < budget) return NoEvent;
    const uint32_t overrun = elapsed - budget;
    if (phase == Phase::Break) { cancel(); return BreakDone; }
    ++completed;
    if (breakDuration == 0) { cancel(); return FocusDone; }
    phase = Phase::Break; since = now; paused = false;
    if (overrun >= breakDuration) { cancel(); return FocusDone | BreakDone; }
    budget = breakDuration - overrun;
    return FocusDone;
  }
  void togglePause(uint32_t now) {
    if (!active()) return;
    if (paused) { since = now; paused = false; }
    else { budget = remaining(now); paused = true; }
  }
};
inline bool validMinutes(int n, int maximum) { return n >= 1 && n <= maximum; }
inline int localMinute(int64_t epoch, int offsetMinutes) {
  return int(((epoch + int64_t(offsetMinutes) * 60) % 86400) / 60);
}
inline int64_t localDay(int64_t epoch, int offsetMinutes) {
  return (epoch + int64_t(offsetMinutes) * 60) / 86400;
}
inline int weekdayMondayZero(int64_t day) { return int((day + 3) % 7); }
inline bool routineDue(bool enabled, int minute, int daysMask,
                       int64_t lastDay, int64_t epoch, int offsetMinutes) {
  if (!enabled || epoch < 1704067200LL) return false;
  const int64_t day = localDay(epoch, offsetMinutes);
  return day != lastDay && localMinute(epoch, offsetMinutes) == minute &&
         (daysMask & (1 << weekdayMondayZero(day)));
}
}
