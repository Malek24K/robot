#pragma once
#include <stdint.h>

namespace nuno {
enum class FocusStatus : uint8_t { idle, running, paused, completed, waiting_clock };
enum class FocusPhase : uint8_t { focus, rest };

// Pure C++ timer logic: tested on the host and reused unchanged by the ESP32.
// Active timers use a monotonic clock. Wall time is used ONLY for reboot recovery.
class FocusEngine {
 public:
  FocusStatus status = FocusStatus::idle;
  FocusPhase phase = FocusPhase::focus;
  uint32_t focusSeconds = 1500, breakSeconds = 300;
  uint32_t completedTotal = 0, focusMinutesTotal = 0;
  int64_t deadlineMonoMs = 0;
  int64_t deadlineWallMs = 0;
  uint64_t pausedRemainingMs = 0;

  bool active() const {
    return status == FocusStatus::running || status == FocusStatus::paused || status == FocusStatus::waiting_clock;
  }
  bool start(uint64_t mono, int64_t wall, uint32_t work, uint32_t rest) {
    if (active() || work < 60 || work > 10800 || rest > 1800 || wall < 1700000000000LL) return false;
    focusSeconds = work; breakSeconds = rest; phase = FocusPhase::focus;
    status = FocusStatus::running;
    deadlineMonoMs = static_cast<int64_t>(mono) + work * 1000LL;
    deadlineWallMs = wall + work * 1000LL;
    pausedRemainingMs = 0;
    return true;
  }
  uint64_t remainingMs(uint64_t mono) const {
    if (status == FocusStatus::paused || status == FocusStatus::waiting_clock) return pausedRemainingMs;
    if (status != FocusStatus::running || deadlineMonoMs <= static_cast<int64_t>(mono)) return 0;
    return static_cast<uint64_t>(deadlineMonoMs - static_cast<int64_t>(mono));
  }
  uint32_t remainingSeconds(uint64_t mono) const { return static_cast<uint32_t>((remainingMs(mono) + 999) / 1000); }
  uint32_t durationSeconds() const { return phase == FocusPhase::focus ? focusSeconds : breakSeconds; }
  void rebaseWall(uint64_t mono, int64_t wall) {
    if (status == FocusStatus::running) deadlineWallMs = wall + deadlineMonoMs - static_cast<int64_t>(mono);
  }
  // Return true exactly when a persisted phase/status/statistics transition occurs.
  bool tick(uint64_t mono, int64_t wall) {
    if (status != FocusStatus::running || static_cast<int64_t>(mono) < deadlineMonoMs) return false;
    if (phase == FocusPhase::focus) {
      ++completedTotal; focusMinutesTotal += focusSeconds / 60;
      if (breakSeconds > 0) {
        phase = FocusPhase::rest;
        deadlineMonoMs += breakSeconds * 1000LL;
        deadlineWallMs += breakSeconds * 1000LL;
        if (static_cast<int64_t>(mono) >= deadlineMonoMs) status = FocusStatus::completed;
      } else { status = FocusStatus::completed; }
    } else { status = FocusStatus::completed; }
    if (status == FocusStatus::completed) pausedRemainingMs = 0;
    if (wall >= 1700000000000LL) rebaseWall(mono, wall);
    return true;
  }
  bool pause(uint64_t mono) {
    if (status != FocusStatus::running || remainingMs(mono) == 0) return false;
    pausedRemainingMs = remainingMs(mono); status = FocusStatus::paused; return true;
  }
  bool resume(uint64_t mono, int64_t wall) {
    if (status != FocusStatus::paused || pausedRemainingMs == 0 || wall < 1700000000000LL) return false;
    deadlineMonoMs = static_cast<int64_t>(mono) + static_cast<int64_t>(pausedRemainingMs);
    deadlineWallMs = wall + static_cast<int64_t>(pausedRemainingMs);
    status = FocusStatus::running; return true;
  }
  void cancel() { status = FocusStatus::idle; phase = FocusPhase::focus; pausedRemainingMs = 0; deadlineMonoMs = 0; deadlineWallMs = 0; }
  bool recover(uint64_t mono, int64_t wall) {
    if (status != FocusStatus::waiting_clock || wall < 1700000000000LL) return false;
    deadlineMonoMs = static_cast<int64_t>(mono) + deadlineWallMs - wall;
    status = FocusStatus::running;
    tick(mono, wall);
    return true;
  }
  const char* statusName() const {
    switch (status) {
      case FocusStatus::running: return "running";
      case FocusStatus::paused: return "paused";
      case FocusStatus::completed: return "completed";
      case FocusStatus::waiting_clock: return "waiting_clock";
      default: return "idle";
    }
  }
  const char* phaseName() const { return phase == FocusPhase::focus ? "focus" : "break"; }
};

// Epoch day zero (1970-01-01) was Thursday, index 3 in a Monday-first week.
inline bool shouldFireRoutine(int64_t epochSeconds, int offsetMinutes,
    int minuteOfDay, int daysMask, int64_t lastLocalDay) {
  if (epochSeconds < 1700000000LL || offsetMinutes < -720 || offsetMinutes > 840 ||
      minuteOfDay < 0 || minuteOfDay > 1439 || daysMask < 1 || daysMask > 127) return false;
  const int64_t local = epochSeconds + offsetMinutes * 60LL;
  const int64_t localDay = local / 86400;
  const int weekday = static_cast<int>((localDay + 3) % 7);
  return localDay != lastLocalDay && static_cast<int>((local % 86400) / 60) == minuteOfDay &&
      (daysMask & (1 << weekday)) != 0;
}
}
