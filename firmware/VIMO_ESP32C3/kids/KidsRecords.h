#pragma once
#include <stdint.h>
#include <stddef.h>
#include <string.h>
#include "KidsGameTypes.h"
#include "KidsPolicy.h"

namespace vimo_kids {
struct Settings {
  char name[49];
  uint8_t age, language, soundLevel;
  uint16_t dailyMinutes, breakMinutes, bedtimeStart, bedtimeEnd;
  bool bedtimeEnabled;
  uint8_t salt[16], pinHash[32], nameBitmap[256];
};
inline Settings defaultSettings() {
  Settings s = {}; s.age = 8; s.language = 1; s.soundLevel = 1;
  s.dailyMinutes = 180; s.breakMinutes = 40;
  s.bedtimeEnabled = true; s.bedtimeStart = 22 * 60; s.bedtimeEnd = 7 * 60;
  return s;
}
inline bool settingsValid(const Settings& s) {
  return s.name[0] && s.name[48] == 0 && s.age >= 1 && s.age <= 14 &&
      s.language <= 1 && s.soundLevel <= 2 && s.dailyMinutes >= 15 &&
      s.dailyMinutes <= 1440 && s.breakMinutes >= 30 && s.breakMinutes <= 45 &&
      s.bedtimeStart < 1440 && s.bedtimeEnd < 1440 &&
      (!s.bedtimeEnabled || s.bedtimeStart != s.bedtimeEnd);
}
inline uint32_t crc32(const uint8_t* bytes, size_t length) {
  uint32_t crc = 0xffffffff;
  for (size_t n = 0; n < length; ++n) {
    crc ^= bytes[n];
    for (uint8_t bit = 0; bit < 8; ++bit)
      crc = (crc >> 1) ^ (0xedb88320u & (0u - (crc & 1u)));
  }
  return ~crc;
}
// Explicit little-endian serialization. No compiler padding enters NVS.
class Writer {
 public:
  Writer(uint8_t* data, size_t capacity): data_(data), capacity_(capacity) {}
  void u8(uint8_t v) { if (pos_ < capacity_) data_[pos_++] = v; else ok_ = false; }
  void u16(uint16_t v) { u8(v & 255); u8(v >> 8); }
  void u32(uint32_t v) { for (uint8_t i = 0; i < 4; ++i) u8((v >> (8 * i)) & 255); }
  void bytes(const void* data, size_t size) {
    const uint8_t* p = static_cast<const uint8_t*>(data);
    for (size_t i = 0; i < size; ++i) u8(p[i]);
  }
  size_t finish() {
    const uint32_t c = crc32(data_, pos_); u32(c);
    return ok_ ? pos_ : 0;
  }
 private:
  uint8_t* data_; size_t capacity_, pos_ = 0; bool ok_ = true;
};
class Reader {
 public:
  Reader(const uint8_t* data, size_t size): data_(data), size_(size) {}
  uint8_t u8() { if (pos_ < size_) return data_[pos_++]; ok_ = false; return 0; }
  uint16_t u16() { uint16_t v = u8(); return v | (uint16_t(u8()) << 8); }
  uint32_t u32() { uint32_t v = 0; for(uint8_t i=0;i<4;++i) v |= uint32_t(u8()) << (8*i); return v; }
  void bytes(void* data, size_t size) {
    uint8_t* p = static_cast<uint8_t*>(data);
    for (size_t i = 0; i < size; ++i) p[i] = u8();
  }
  bool finish() {
    if (!ok_ || pos_ + 4 != size_) return false;
    uint32_t expected = crc32(data_, pos_);
    const uint32_t saved = u32(); return ok_ && expected == saved;
  }
 private:
  const uint8_t* data_; size_t size_, pos_ = 0; bool ok_ = true;
};
static const size_t kSettingsBytes = 373;
static const size_t kProgressBytes = 57;
inline size_t encodeSettings(const Settings& s, uint8_t* out, size_t capacity) {
  if (!settingsValid(s)) return 0;
  Writer w(out, capacity); w.u32(0x3143464b); // KFC1
  w.bytes(s.name,49); w.u8(s.age); w.u8(s.language); w.u8(s.soundLevel);
  w.u16(s.dailyMinutes); w.u16(s.breakMinutes); w.u16(s.bedtimeStart);
  w.u16(s.bedtimeEnd); w.u8(s.bedtimeEnabled ? 1 : 0);
  w.bytes(s.salt,16); w.bytes(s.pinHash,32); w.bytes(s.nameBitmap,256);
  return w.finish();
}
inline bool decodeSettings(const uint8_t* bytes, size_t size, Settings& out) {
  Settings s = {}; Reader r(bytes,size);
  if (r.u32()!=0x3143464b) return false;
  r.bytes(s.name,49); s.age=r.u8(); s.language=r.u8(); s.soundLevel=r.u8();
  s.dailyMinutes=r.u16(); s.breakMinutes=r.u16(); s.bedtimeStart=r.u16();
  s.bedtimeEnd=r.u16(); const uint8_t bedtimeFlag=r.u8();
  s.bedtimeEnabled=bedtimeFlag==1;
  r.bytes(s.salt,16); r.bytes(s.pinHash,32); r.bytes(s.nameBitmap,256);
  if (!r.finish() || bedtimeFlag>1 || !settingsValid(s)) return false;
  out=s; return true;
}
inline bool progressValid(const Progress& p, const BudgetState& b) {
  return p.version==kProgressVersion && p.xp<=kMaxXP && p.petFood<=100 &&
    p.petJoy<=100 && p.petEnergy<=100 && p.petStage<=3 &&
    p.level>=1 && p.level<=10 && p.tricksMask<=7 &&
    p.trickPractice[0]<=3 && p.trickPractice[1]<=3 && p.trickPractice[2]<=3 &&
    p.storyChapter<=6 && p.simonBest<=12 && p.simonTarget>=2 && p.simonTarget<=12 &&
    p.dailyKind<=2 && p.dailyClaimed<=1 && p.surpriseCount<=2 && p.secretUnlocked<=1 &&
    b.prepaidSeconds<=86400 && b.breakPrepaidSeconds<=86400 &&
    (b.day==INT32_MIN || (b.day>=19722 && b.day<=47483));
}
inline size_t encodeProgress(const Progress& p, const BudgetState& b,
                             uint8_t* out, size_t capacity) {
  if(!progressValid(p,b)) return 0;
  Writer w(out,capacity); w.u32(0x3150474b); // KGP1
  w.u16(p.version); w.u16(p.xp); w.u32(p.badges);
  w.u16(p.carePoints); w.u16(p.simonWins);
  w.u8(p.petFood);w.u8(p.petJoy);w.u8(p.petEnergy);w.u8(p.petStage);
  w.u8(p.level);w.u8(p.tricksMask);w.bytes(p.trickPractice,3);
  w.u8(p.storyChapter);w.u8(p.simonBest);w.u8(p.simonTarget);
  w.u8(p.dailyKind);w.u8(p.dailyCount);w.u8(p.dailyClaimed);
  w.u8(p.surpriseCount);w.u8(p.secretUnlocked);
  w.u32(uint32_t(p.dailyDay));w.u32(uint32_t(p.lastRewardDay));
  w.u32(uint32_t(b.day));w.u32(b.prepaidSeconds);w.u32(b.breakPrepaidSeconds);
  return w.finish();
}
inline bool decodeProgress(const uint8_t* bytes,size_t size,Progress& out,BudgetState& budget) {
  Progress p={}; BudgetState b={};Reader r(bytes,size);
  if(r.u32()!=0x3150474b)return false;
  p.version=r.u16();p.xp=r.u16();p.badges=r.u32();p.carePoints=r.u16();p.simonWins=r.u16();
  p.petFood=r.u8();p.petJoy=r.u8();p.petEnergy=r.u8();p.petStage=r.u8();p.level=r.u8();p.tricksMask=r.u8();
  r.bytes(p.trickPractice,3);p.storyChapter=r.u8();p.simonBest=r.u8();p.simonTarget=r.u8();
  p.dailyKind=r.u8();p.dailyCount=r.u8();p.dailyClaimed=r.u8();p.surpriseCount=r.u8();p.secretUnlocked=r.u8();
  p.dailyDay=int32_t(r.u32());p.lastRewardDay=int32_t(r.u32());b.day=int32_t(r.u32());
  b.prepaidSeconds=r.u32();b.breakPrepaidSeconds=r.u32();
  if(!r.finish()||!progressValid(p,b))return false;
  out=p;budget=b;return true;
}
} // namespace vimo_kids
