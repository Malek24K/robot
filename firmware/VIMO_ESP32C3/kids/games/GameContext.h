#pragma once
#include "../KidsGameTypes.h"

namespace vimo_kids {
namespace detail {

inline uint8_t addStat(uint8_t value, uint8_t amount) {
  const uint16_t sum = static_cast<uint16_t>(value) + amount;
  return static_cast<uint8_t>(sum > 100 ? 100 : sum);
}
inline uint8_t subtractStat(uint8_t value, uint8_t amount) {
  return value > amount ? static_cast<uint8_t>(value - amount) : 0;
}
inline void increment16(uint16_t& value) { if (value < UINT16_MAX) ++value; }
inline void clearView(View& view, Game game, TextId title, Icon icon) {
  view = View{};
  view.game = game; view.title = title; view.icon = icon;
  view.hint = TextId::ChooseTouch; view.flashSymbol = kNoSymbol;
}
inline uint8_t missionTarget(uint8_t kind) { return kind == 0 ? 3 : 1; }
inline bool missionEnabled(uint8_t kind) {
  return (kind == 0 && KIDS_ENABLE_PET) ||
         (kind == 1 && KIDS_ENABLE_STORY) ||
         (kind == 2 && KIDS_ENABLE_SIMON);
}
inline uint8_t missionForDay(int32_t day) {
  uint8_t choices[3] = {}; uint8_t count = 0;
  if (KIDS_ENABLE_PET) choices[count++] = 0;
  if (KIDS_ENABLE_STORY) choices[count++] = 1;
  if (KIDS_ENABLE_SIMON) choices[count++] = 2;
  return count ? choices[static_cast<uint32_t>(day) % count] : 0;
}

// P1 never decays the pet with wall time, time away, or loss of power.
inline bool normalize(Progress& p) {
  if (p.version != kProgressVersion) { p = initialProgress(); return true; }
  bool changed = false;
#define KIDS_CLAMP_FIELD(field, maximum) \
  do { if (p.field > (maximum)) { p.field = (maximum); changed = true; } } while (0)
  KIDS_CLAMP_FIELD(xp, kMaxXP);
  KIDS_CLAMP_FIELD(petFood, 100); KIDS_CLAMP_FIELD(petJoy, 100);
  KIDS_CLAMP_FIELD(petEnergy, 100); KIDS_CLAMP_FIELD(storyChapter, 6);
  KIDS_CLAMP_FIELD(simonBest, kMaxSimonLength);
  KIDS_CLAMP_FIELD(simonTarget, kMaxSimonLength);
  KIDS_CLAMP_FIELD(dailyKind, 2); KIDS_CLAMP_FIELD(dailyClaimed, 1);
  KIDS_CLAMP_FIELD(surpriseCount, 2); KIDS_CLAMP_FIELD(secretUnlocked, 1);
#undef KIDS_CLAMP_FIELD
  if (p.simonBest == 1) { p.simonBest = 0; changed = true; }
  if (p.simonTarget < 2) { p.simonTarget = 2; changed = true; }
  if (p.dailyCount > missionTarget(p.dailyKind)) {
    p.dailyCount = missionTarget(p.dailyKind); changed = true;
  }
  if (p.tricksMask & ~7u) { p.tricksMask &= 7u; changed = true; }
  for (uint8_t i = 0; i < 3; ++i) {
    if (p.trickPractice[i] > 3) { p.trickPractice[i] = 3; changed = true; }
    if ((p.tricksMask & (1u << i)) && p.trickPractice[i] != 3) {
      p.trickPractice[i] = 3; changed = true;
    }
    if (p.trickPractice[i] == 3 && !(p.tricksMask & (1u << i))) {
      p.tricksMask |= static_cast<uint8_t>(1u << i); changed = true;
    }
  }
  if (p.badges & ~31u) { p.badges &= 31u; changed = true; }
  const uint8_t level = levelForXP(p.xp), stage = stageForCare(p.carePoints);
  if (p.level != level) { p.level = level; changed = true; }
  if (p.petStage != stage) { p.petStage = stage; changed = true; }
  if (p.dailyDay < 0 && p.dailyDay != kUnknownDay) {
    p.dailyDay = kUnknownDay; changed = true;
  }
  if (p.lastRewardDay < 0 && p.lastRewardDay != kUnknownDay) {
    p.lastRewardDay = kUnknownDay; changed = true;
  }
  return changed;
}

struct GameContext {
  Progress* progress;
  uint32_t randomState;
  uint32_t lastSurpriseAt;
  uint8_t age;
  bool dirty;
  bool dayConfirmed;
  Tone tone;
  TextId surprise;

  GameContext() : progress(0), randomState(1), lastSurpriseAt(0), age(7),
      dirty(false), dayConfirmed(false), tone{0,0}, surprise(TextId::None) {}

  void init(Progress& p, uint8_t childAge, uint32_t seed, uint32_t now) {
    progress = &p; randomState = seed ? seed : 0x9e3779b9u;
    age = childAge < 4 ? 4 : (childAge > 17 ? 17 : childAge);
    dirty = normalize(p); dayConfirmed = false;
    tone = Tone{0,0}; surprise = TextId::None; lastSurpriseAt = now;
  }
  Progress& data() { return *progress; }
  const Progress& data() const { return *progress; }
  uint32_t random() {
    uint32_t x = randomState;
    x ^= x << 13; x ^= x >> 17; x ^= x << 5;
    randomState = x; return x;
  }
  void beep(uint16_t hz, uint16_t duration = 120) {
    tone = Tone{hz, duration}; // One bounded, latest effect; no accumulating queue.
  }
  void xp(uint16_t amount) {
    const uint32_t next = static_cast<uint32_t>(data().xp) + amount;
    const uint16_t value = static_cast<uint16_t>(next > kMaxXP ? kMaxXP : next);
    if (data().xp != value) { data().xp = value; dirty = true; }
    data().level = levelForXP(data().xp);
  }
  void badge(uint32_t badgeValue) {
    if (!(data().badges & badgeValue)) {
      data().badges |= badgeValue; dirty = true;
    }
  }
  bool care() {
    const uint8_t before = data().petStage;
    increment16(data().carePoints);
    data().petStage = stageForCare(data().carePoints); dirty = true;
    if (data().carePoints >= 10) badge(BadgeCareValue);
    return before != data().petStage;
  }
  void dailyAction(uint8_t kind) {
    if (!dayConfirmed || data().dailyDay == kUnknownDay ||
        kind != data().dailyKind || data().dailyClaimed) return;
    if (data().dailyCount < missionTarget(kind)) {
      ++data().dailyCount; dirty = true;
    }
  }
  void setDay(int32_t day) {
    if (day < 0 || (data().dailyDay != kUnknownDay && day < data().dailyDay))
      return;
    dayConfirmed = true;
    if (data().dailyDay != day) {
      data().dailyDay = day; data().dailyKind = missionForDay(day);
      data().dailyCount = 0;
      data().dailyClaimed = data().lastRewardDay >= day ? 1 : 0;
      data().surpriseCount = 0; dirty = true;
    } else if (!missionEnabled(data().dailyKind)) {
      data().dailyKind = missionForDay(day); data().dailyCount = 0; dirty = true;
    }
  }
  bool canClaim() const {
    return dayConfirmed && data().dailyDay != kUnknownDay &&
      missionEnabled(data().dailyKind) && !data().dailyClaimed &&
      data().lastRewardDay < data().dailyDay &&
      data().dailyCount >= missionTarget(data().dailyKind);
  }
  void claim() {
    if (!canClaim()) return;
    data().dailyClaimed = 1; data().lastRewardDay = data().dailyDay;
    dirty = true; xp(10); beep(880,180);
  }
  void maybeSurprise(uint32_t now) {
    if (!dayConfirmed || data().surpriseCount >= 2 ||
        elapsed(now, lastSurpriseAt) < 20000u) return;
    if ((random() & 7u) != 0u) return;
    lastSurpriseAt = now; ++data().surpriseCount; dirty = true;
    surprise = data().surpriseCount == 1 ? TextId::SurpriseStar : TextId::SurpriseVisit;
    xp(2);
  }
};

}  // namespace detail
}  // namespace vimo_kids
