#pragma once
#include <stdint.h>
#include <stddef.h>
#include <string.h>
#include "KidsPolicy.h"

namespace vimo_kids {
// RFC 8018 PBKDF2-HMAC-SHA256, one 32-byte block. The adapter holds the HMAC
// key and processes just 32 rounds per normal loop; no blocking password loop.
class PinDerivation {
 public:
  typedef bool (*Hmac)(const uint8_t*, size_t, uint8_t*, void*);
  enum class State : uint8_t { Idle, Working, Done, Error };
  bool begin(const uint8_t salt[16], uint32_t iterations, Hmac hmac, void* context) {
    clear();
    if (!hmac || iterations == 0) return false;
    memcpy(saltBlock_, salt, 16); saltBlock_[19] = 1;
    iterations_ = iterations; callback_ = hmac; context_ = context;
    state_ = State::Working; return true;
  }
  State step(uint8_t rounds = 32) {
    if (state_ != State::Working) return state_;
    if (rounds > 32) rounds = 32;
    while (rounds-- && completed_ < iterations_) {
      uint8_t next[32];
      const uint8_t* data = completed_ ? u_ : saltBlock_;
      const size_t size = completed_ ? sizeof(u_) : sizeof(saltBlock_);
      if (!callback_(data, size, next, context_)) {
        wipe(next, sizeof(next)); clear(); state_ = State::Error; return state_;
      }
      memcpy(u_, next, sizeof(u_));
      for (uint8_t i = 0; i < 32; ++i) result_[i] ^= next[i];
      wipe(next, sizeof(next)); ++completed_;
    }
    if (completed_ == iterations_) state_ = State::Done;
    return state_;
  }
  const uint8_t* result() const { return result_; }
  uint32_t completed() const { return completed_; }
  State state() const { return state_; }
  void clear() {
    wipe(saltBlock_, sizeof(saltBlock_)); wipe(u_, sizeof(u_));
    wipe(result_, sizeof(result_)); iterations_ = completed_ = 0;
    callback_ = nullptr; context_ = nullptr; state_ = State::Idle;
  }
 private:
  uint8_t saltBlock_[20] = {}, u_[32] = {}, result_[32] = {};
  uint32_t iterations_ = 0, completed_ = 0;
  Hmac callback_ = nullptr;
  void* context_ = nullptr;
  State state_ = State::Idle;
};
} // namespace vimo_kids
