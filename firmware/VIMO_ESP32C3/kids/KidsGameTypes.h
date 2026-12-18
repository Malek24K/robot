#pragma once

// Hardware-free P1 contracts. C++11, fixed storage, no Arduino or allocation.
#include <stdint.h>
#include <limits.h>

#ifndef KIDS_ENABLE_PET
#define KIDS_ENABLE_PET 1
#endif
#ifndef KIDS_ENABLE_STORY
#define KIDS_ENABLE_STORY 1
#endif
#ifndef KIDS_ENABLE_SIMON
#define KIDS_ENABLE_SIMON 1
#endif

namespace vimo_kids {

enum class Input : uint8_t { Button, Touch, Back };
enum class Request : uint8_t { None, Parents };
enum class Game : uint8_t { Home, Pet, Explorer, Simon, Progress, Mission };
enum class Phase : uint8_t {
  Menu, Notice, Rest, Practice, Story, Task, Watch, Repeat, Result
};
enum class Icon : uint8_t {
  None, Pet, Food, Ball, Moon, Star, Map, Leaf, Bridge, Book, Light,
  Mountain, Memory, Button, Touch, Trophy, Gift, Lock, Wave, Spin, Bow
};

// Text is rendered by KidsUI from precompiled AR/EN one-bit assets.
// Comments are semantic guidance; no run-time font/string storage is needed.
enum class TextId : uint8_t {
  None,
  KidsHome, Pet, Explorer, Simon, Mission, Progress, Parents,
  ChooseTouch, BackHold, TouchContinue,
  Feed, Play, Rest, Teach,
  PetHappy, PetFed, PetPlayed, PetResting, PetRested, PetFull,
  PetNeedsRest, PetGrowing,
  TrickWave, TrickSpin, TrickBow, Practice, TrickLearned, TrickKnown,
  Chapter1, Chapter2, Chapter3, Chapter4, Chapter5, Chapter6,
  ChapterLocked, ChapterDone,
  Story1, // A little explorer prepares a map.
  Story2, // A bridge opens one careful step at a time.
  Story3, // Notice the small details in the garden.
  Story4, // The lighthouse needs a quiet short pause.
  Story5, // Put the library's signs in their order.
  Story6, // The summit is brighter when we help.
  TaskTidy, // Put one item in its place, then touch. Child self-report.
  TaskPattern, // Follow the displayed button/head signs.
  TaskObserve, // Count three things nearby, then touch. Child self-report.
  TaskPause, // Watch the light for eight seconds.
  TaskSort, // Follow the four displayed signs.
  TaskHelp, // Do a small helpful act, then touch. Child self-report.
  StoryComplete,
  SimonWatch, SimonRepeat, SimonWin, SimonRetry, SimonTimeout,
  DailyCare, DailyStory, DailySimon, DailyReady, DailyClaimed, DailyClock,
  XPAndBadges,
  SurpriseStar, SurpriseVisit,
  SecretHint, // On this progress page: touch twice, then press the button.
  SecretFound,
  BadgeCare, BadgeMemory, BadgeExplorer, BadgeTeacher, BadgeSecret,
  Count
};

enum Badge : uint32_t {
  BadgeCareValue = 1u << 0,
  BadgeMemoryValue = 1u << 1,
  BadgeExplorerValue = 1u << 2,
  BadgeTeacherValue = 1u << 3,
  BadgeSecretValue = 1u << 4
};

static const uint8_t kNoSymbol = 255;
static const uint8_t kMaxOptions = 6;
static const uint8_t kMaxSimonLength = 12;
static const uint16_t kProgressVersion = 1;
static const int32_t kUnknownDay = INT32_MIN;
static const uint16_t kMaxXP = 60000;

// The owner serializes this POD. Do not persist raw padding or put credentials,
// the child's name, PIN, or parent budget in this game progress structure.
struct Progress {
  uint16_t version;
  uint16_t xp;
  uint32_t badges;
  uint16_t carePoints;
  uint16_t simonWins;
  uint8_t petFood;
  uint8_t petJoy;
  uint8_t petEnergy;
  uint8_t petStage;           // 0..3, derived from carePoints.
  uint8_t level;              // 1..10, derived from xp.
  uint8_t tricksMask;         // Bit 0 wave, bit 1 spin, bit 2 bow.
  uint8_t trickPractice[3];   // 0..3 completed practice sequences.
  uint8_t storyChapter;       // Number completed, 0..6; no repeat XP.
  uint8_t simonBest;          // Best completed sequence, 0 or 2..12.
  uint8_t simonTarget;        // Next difficulty, 2..12.
  uint8_t dailyKind;          // 0 care, 1 story task, 2 Simon success.
  uint8_t dailyCount;
  uint8_t dailyClaimed;
  uint8_t surpriseCount;      // At most two reward events per confirmed day.
  uint8_t secretUnlocked;
  int32_t dailyDay;           // Monotonic confirmed local day or kUnknownDay.
  int32_t lastRewardDay;      // Stops re-claim after clock rollback.
};

struct Tone {
  uint16_t hz;
  uint16_t durationMs;
};

struct View {
  TextId title;
  TextId body;
  TextId hint;
  TextId options[kMaxOptions];
  Game game;
  Phase phase;
  Icon icon;
  uint8_t count;
  uint8_t selection;
  uint8_t lockedMask;       // Bit i: option i currently locked.
  uint8_t flashSymbol;      // 0 = physical button; 1 = head touch; 255 = off.
  uint8_t flags;            // ViewFlags below.
  uint16_t values[6];       // Screen-specific numbers, documented below.
  uint16_t progress;
  uint16_t maxProgress;
};

enum ViewFlags : uint8_t {
  ViewSuccess = 1u << 0,
  ViewCanClaim = 1u << 1,
  ViewSecretFound = 1u << 2
};

// View.values: Home/Progress [xp, level, badge bits, story completed,
// simon best, pet stage]; Pet [food, joy, energy, stage, tricks mask, care];
// Explorer [chapter 1..6, required level, current level, completed, 0, 0];
// Simon [target length, age-adjusted deadline seconds, wins, best, 0, 0];
// Mission [count, target, reward XP, kind, claimed, 0].

inline uint32_t elapsed(uint32_t now, uint32_t then) { return now - then; }
inline bool reached(uint32_t now, uint32_t due) {
  return static_cast<int32_t>(now - due) >= 0;
}
inline uint8_t levelForXP(uint16_t xp) {
  static const uint16_t thresholds[9] = {20,45,80,125,180,245,320,405,500};
  uint8_t level = 1;
  while (level < 10 && xp >= thresholds[level - 1]) ++level;
  return level;
}
inline uint8_t stageForCare(uint16_t care) {
  return care >= 30 ? 3 : (care >= 12 ? 2 : (care >= 4 ? 1 : 0));
}
inline Progress initialProgress() {
  Progress p = {};
  p.version = kProgressVersion;
  p.petFood = 65; p.petJoy = 65; p.petEnergy = 70;
  p.level = 1; p.simonTarget = 2;
  p.dailyDay = kUnknownDay; p.lastRewardDay = kUnknownDay;
  return p;
}

// Every game type implements init/update/draw/onInput/exit. Engine owns routing,
// rewards, daily accounting and effect queues; only the root owns hardware/time.
// Engine API in KidsGames.h:
// init(Progress&, uint8_t age, uint32_t seed, uint32_t now)
// update(uint32_t now); onInput(Input,uint32_t now); draw(View&) const; exit();
// pause(uint32_t now); resume(uint32_t now); setDay(int32_t confirmedDay);
// bool takeDirty(); Tone takeTone(); Request takeRequest();

}  // namespace vimo_kids
