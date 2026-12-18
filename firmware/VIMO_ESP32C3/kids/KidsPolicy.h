#pragma once
// Portable, allocation-free parental limits. Persistence belongs to the adapter.
#include <stdint.h>
#include <stddef.h>
#include <limits.h>

namespace vimo_kids {
static const uint32_t kLeaseSeconds = 60;
static const uint32_t kBreakSeconds = 120;
static const uint32_t kPinCooldownSeconds = 300;

struct BudgetState {
  int32_t day;
  uint32_t prepaidSeconds;
  uint32_t breakPrepaidSeconds;
};
inline BudgetState initialBudget() {
  BudgetState s = {INT32_MIN, 0, 0}; return s;
}
inline bool bedtime(uint16_t minute, uint16_t start, uint16_t end) {
  if (start == end) return true;
  return start < end ? minute >= start && minute < end
                     : minute >= start || minute < end;
}
inline bool validEpoch(int64_t epoch) {
  return epoch >= 1704067200LL && epoch <= 4102444799LL;
}
inline int32_t localDay(int64_t epoch, int16_t offset) {
  return static_cast<int32_t>((epoch + int64_t(offset) * 60) / 86400);
}
inline uint16_t localMinute(int64_t epoch, int16_t offset) {
  int64_t seconds = (epoch + int64_t(offset) * 60) % 86400;
  if (seconds < 0) seconds += 86400;
  return static_cast<uint16_t>(seconds / 60);
}
// A day may advance, never roll back. Caller must durably save before using it.
inline bool advanceDay(BudgetState& s, int32_t confirmedDay) {
  if (confirmedDay < 0 || confirmedDay <= s.day) return false;
  s.day = confirmedDay; s.prepaidSeconds = 0;
  return true;
}
inline uint32_t availableSeconds(const BudgetState& s, uint16_t dailyMinutes) {
  const uint32_t limit = uint32_t(dailyMinutes) * 60;
  return s.prepaidSeconds >= limit ? 0 : limit - s.prepaidSeconds;
}
// Reserve before granting play. A crash can lose at most the unused minute;
// it can never refund a reservation and replenish the daily balance.
inline uint32_t reserveLease(BudgetState& s, uint16_t dailyMinutes) {
  const uint32_t available = availableSeconds(s, dailyMinutes);
  const uint32_t amount = available < kLeaseSeconds ? available : kLeaseSeconds;
  s.prepaidSeconds += amount;
  s.breakPrepaidSeconds += amount;
  return amount;
}
class Lease {
 public:
  void grant(uint32_t seconds) { remainingMs_ = seconds * 1000; }
  void clear() { remainingMs_ = 0; }
  uint32_t remainingMs() const { return remainingMs_; }
  void consume(uint32_t deltaMs) {
    remainingMs_ = deltaMs >= remainingMs_ ? 0 : remainingMs_ - deltaMs;
  }
 private:
  uint32_t remainingMs_ = 0;
};

class PinThrottle {
 public:
  void restore(uint8_t failures, uint32_t now) {
    failures_ = failures > 5 ? 5 : failures;
    cooldownAt_ = now; hasAttempt_ = false;
  }
  uint8_t failures() const { return failures_; }
  uint32_t remainingSeconds(uint32_t now) const {
    if (failures_ < 5) return 0;
    const uint32_t elapsed = now - cooldownAt_;
    return elapsed >= kPinCooldownSeconds * 1000 ? 0
        : (kPinCooldownSeconds * 1000 - elapsed + 999) / 1000;
  }
  bool cooldownExpired(uint32_t now) const {
    return failures_ >= 5 && remainingSeconds(now) == 0;
  }
  bool mayAttempt(uint32_t now) const {
    return failures_ < 5 && (!hasAttempt_ || uint32_t(now - lastAttempt_) >= 1000);
  }
  void beginAttempt(uint32_t now) { hasAttempt_ = true; lastAttempt_ = now; }
  void failed(uint32_t now) {
    if (failures_ < 5) ++failures_;
    if (failures_ == 5) cooldownAt_ = now;
  }
  void clear() { failures_ = 0; hasAttempt_ = false; }
 private:
  uint8_t failures_ = 0;
  bool hasAttempt_ = false;
  uint32_t cooldownAt_ = 0, lastAttempt_ = 0;
};

inline void wipe(void* pointer, size_t size) {
  volatile uint8_t* p = static_cast<volatile uint8_t*>(pointer);
  while (size--) *p++ = 0;
}
inline bool constantEqual(const uint8_t* a, const uint8_t* b, size_t size) {
  uint8_t difference = 0;
  for (size_t i = 0; i < size; ++i) difference |= a[i] ^ b[i];
  return difference == 0;
}
inline bool validPin(const char* pin) {
  if (!pin) return false;
  for (uint8_t i = 0; i < 6; ++i) if (pin[i] < '0' || pin[i] > '9') return false;
  return pin[6] == '\0';
}
} // namespace vimo_kids
