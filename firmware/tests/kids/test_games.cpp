#include "../../VIMO_ESP32C3/kids/KidsGames.h"
#include <assert.h>
#include <stdio.h>
#include <type_traits>

using namespace vimo_kids;

struct Harness {
  Progress progress;
  Engine engine;
  uint32_t now;
  explicit Harness(uint32_t start=100, uint8_t age=8)
      : progress(initialProgress()),now(start) {
    engine.init(progress,age,0x1234abcd,now);
  }
  View view() const { View v; engine.draw(v); return v; }
  void advance(uint32_t milliseconds) { now+=milliseconds; engine.update(now); }
  void press(Input input,uint32_t after=100) { now+=after; engine.onInput(input,now); }
  void home() {
    for (int i=0;i<4 && view().game!=Game::Home;++i) press(Input::Back);
    assert(view().game==Game::Home);
  }
  void select(TextId target) {
    View v=view(); assert(v.count>0);
    for (uint8_t i=0;i<v.count;++i) {
      v=view();
      if (v.options[v.selection]==target) { press(Input::Touch); return; }
      press(Input::Button);
    }
    assert(!"Requested menu item missing");
  }
  void open(TextId target) { home(); select(target); }
};

static void test_contract_defaults_and_flags() {
  static_assert(std::is_pod<Progress>::value,"Progress must remain a POD");
  static_assert(sizeof(Engine)+sizeof(Progress)+sizeof(View)<4096,"RAM budget");
  Harness h;
  const View v=h.view();
  const uint8_t games=KIDS_ENABLE_PET+KIDS_ENABLE_STORY+KIDS_ENABLE_SIMON;
  assert(v.count==games+2+(games?1:0));
  assert(h.progress.level==1 && h.progress.simonTarget==2);
  assert(h.progress.dailyDay==kUnknownDay);
  for (uint8_t i=0;i<v.count;++i) {
    if (!KIDS_ENABLE_PET) assert(v.options[i]!=TextId::Pet);
    if (!KIDS_ENABLE_STORY) assert(v.options[i]!=TextId::Explorer);
    if (!KIDS_ENABLE_SIMON) assert(v.options[i]!=TextId::Simon);
  }
  h.select(TextId::Parents);
  assert(h.engine.takeRequest()==Request::Parents);
  assert(h.engine.takeRequest()==Request::None);
  h.press(Input::Back);
  assert(h.engine.takeRequest()==Request::Parents);
  const Tone tone=h.engine.takeTone(); assert(tone.hz==0 && tone.durationMs==0);
}

static void test_normalization() {
  Progress p=initialProgress();
  p.xp=UINT16_MAX; p.petFood=255; p.petEnergy=254; p.petJoy=253;
  p.tricksMask=255; p.trickPractice[0]=255; p.storyChapter=255;
  p.simonTarget=255; p.simonBest=1; p.level=0; p.petStage=255;
  p.dailyDay=-8; p.lastRewardDay=-3; p.badges=UINT32_MAX;
  Engine e; e.init(p,0,0,UINT32_MAX-10u);
  assert(p.xp==kMaxXP && p.level==10);
  assert(p.petFood==100 && p.petJoy==100 && p.petEnergy==100);
  assert(p.storyChapter==6 && p.simonTarget==12 && p.simonBest==0);
  assert(p.tricksMask==7 && p.trickPractice[0]==3);
  assert(p.dailyDay==kUnknownDay && p.lastRewardDay==kUnknownDay);
  assert(p.badges==31 && p.petStage==0);
  assert(e.takeDirty()); assert(!e.takeDirty());
  p.version=999; e.init(p,8,1,0);
  assert(p.version==kProgressVersion && p.xp==0 && p.petFood==65);
}

#if KIDS_ENABLE_PET
static void test_pet_care_growth_and_no_absence_penalty() {
  Harness h; h.open(TextId::Pet); h.select(TextId::Feed);
  assert(h.progress.petFood==83 && h.progress.carePoints==1 && h.progress.xp==2);
  h.advance(1700); h.select(TextId::Feed);
  assert(h.progress.petFood==100);
  h.advance(1700); const uint16_t xp=h.progress.xp;
  h.select(TextId::Feed); assert(h.progress.xp==xp); // Full feeding gives no free XP.
  h.advance(1700); h.select(TextId::Play);
  assert(h.progress.petEnergy==62 && h.progress.petFood==97);
  h.advance(1700);
  // Actions, not time away, grow the pet. Rest can refill depleted energy.
  while (h.progress.carePoints<30) {
    if (h.progress.petEnergy<10) { h.select(TextId::Rest); h.advance(8000); }
    else h.select(TextId::Play);
    h.advance(1700);
  }
  assert(h.progress.petStage==3);
  assert(h.progress.badges&BadgeCareValue);
  const uint8_t food=h.progress.petFood, joy=h.progress.petJoy, energy=h.progress.petEnergy;
  const uint16_t care=h.progress.carePoints, savedXp=h.progress.xp;
  h.engine.exit(); h.advance(4u*60u*60u*1000u);
  h.engine.init(h.progress,8,4,h.now);
  assert(h.progress.petFood==food && h.progress.petJoy==joy && h.progress.petEnergy==energy);
  assert(h.progress.carePoints==care && h.progress.xp==savedXp);
}

static void test_pet_rest_pauses_and_all_three_tricks() {
  Harness h(UINT32_MAX-1000u); h.open(TextId::Pet); h.select(TextId::Rest);
  assert(h.view().phase==Phase::Rest);
  h.advance(4000); const uint8_t energy=h.progress.petEnergy;
  h.engine.pause(h.now); h.advance(3u*60u*60u*1000u+3000u);
  assert(h.view().phase==Phase::Rest && h.progress.petEnergy==energy);
  h.engine.resume(h.now); h.advance(3999); assert(h.view().phase==Phase::Rest);
  h.advance(1); assert(h.progress.petEnergy==100 && h.view().phase==Phase::Notice);
  h.advance(1700); h.select(TextId::Teach);
  const TextId names[3]={TextId::TrickWave,TextId::TrickSpin,TextId::TrickBow};
  for (uint8_t trick=0;trick<3;++trick) {
    for (uint8_t practice=0;practice<3;++practice) {
      h.select(names[trick]);
      assert(h.view().phase==Phase::Practice);
      if (practice==0) {
        const uint8_t expected=h.view().flashSymbol;
        h.press(expected?Input::Button:Input::Touch); // Wrong input restarts kindly.
        assert(h.view().progress==0);
        h.advance(7001); assert(h.view().progress==0); // No loss of prior training.
      }
      for (int safety=0;safety<4 && h.view().phase==Phase::Practice;++safety)
        h.press(h.view().flashSymbol?Input::Touch:Input::Button);
      assert(h.view().phase==Phase::Notice);
      assert(h.progress.trickPractice[trick]==practice+1);
      h.advance(1700);
    }
    assert(h.progress.tricksMask&(1u<<trick));
    const uint16_t xp=h.progress.xp;
    h.select(names[trick]); assert(h.view().body==TextId::TrickKnown);
    assert(h.progress.xp==xp); h.advance(1700);
  }
  assert(h.progress.tricksMask==7 && (h.progress.badges&BadgeTeacherValue));
}
#endif

#if KIDS_ENABLE_STORY
static void finish_story_task(Harness& h) {
  assert(h.view().phase==Phase::Story);
  h.press(Input::Touch); assert(h.view().phase==Phase::Task);
  if (h.view().body==TextId::TaskPause) h.advance(8000);
  else if (h.view().flashSymbol!=kNoSymbol) {
    for (int i=0;i<5 && h.view().phase==Phase::Task;++i)
      h.press(h.view().flashSymbol?Input::Touch:Input::Button);
  } else h.press(Input::Touch); // Explicit child confirmation, not sensor proof.
  assert(h.view().phase==Phase::Result && (h.view().flags&ViewSuccess));
}
static void test_story_unlocks_six_milestones_and_no_repeat_xp() {
  Harness h; h.open(TextId::Explorer);
  assert(h.view().lockedMask==62);
  h.select(TextId::Chapter6);
  assert(h.view().body==TextId::ChapterLocked && h.progress.xp==0);
  h.press(Input::Back);
  for (uint8_t chapter=0;chapter<6;++chapter) {
    const TextId id=static_cast<TextId>(static_cast<uint8_t>(TextId::Chapter1)+chapter);
    h.select(id); finish_story_task(h);
    assert(h.progress.storyChapter==chapter+1);
    assert(h.progress.xp==(chapter+1)*12);
    h.advance(600); h.press(Input::Touch); assert(h.view().phase==Phase::Menu);
  }
  assert(h.progress.level==3 && (h.progress.badges&BadgeExplorerValue));
  const uint16_t xp=h.progress.xp;
  h.select(TextId::Chapter1); finish_story_task(h);
  assert(h.progress.storyChapter==6 && h.progress.xp==xp);
}
static void test_story_pause_and_daily_claim_integration() {
  Harness h; h.progress.storyChapter=3; h.progress.xp=36; h.progress.level=2;
  h.open(TextId::Explorer); h.select(TextId::Chapter4); h.press(Input::Touch);
  assert(h.view().body==TextId::TaskPause);
  h.advance(3000); h.engine.pause(h.now); h.advance(200000); h.engine.resume(h.now);
  h.advance(4999); assert(h.progress.storyChapter==3);
  h.advance(1); assert(h.progress.storyChapter==4);
  h.engine.setDay(100); // With all flags on this is the story mission.
  // Select a day that maps to the enabled story feature in feature-delta builds.
  int32_t day=100;
  while (detail::missionForDay(day)!=1) ++day;
  h.engine.setDay(day);
  h.home(); h.open(TextId::Explorer); h.select(TextId::Chapter1); finish_story_task(h);
  assert(h.progress.dailyCount==1);
  h.open(TextId::Mission); assert(h.view().flags&ViewCanClaim);
  const uint16_t xp=h.progress.xp;
  h.press(Input::Touch); assert(h.progress.xp==xp+10 && h.progress.dailyClaimed==1);
  h.press(Input::Touch); assert(h.progress.xp==xp+10);
  h.engine.setDay(day-1); assert(h.progress.dailyDay==day);
  h.engine.exit(); h.engine.init(h.progress,8,1,h.now); h.engine.setDay(day);
  h.open(TextId::Mission); h.press(Input::Touch);
  assert(h.progress.xp==xp+10 && h.view().body==TextId::DailyClaimed);
}
#endif

#if KIDS_ENABLE_SIMON
static uint8_t watch_simon(Harness& h,uint8_t* sequence) {
  assert(h.view().phase==Phase::Watch);
  const uint8_t length=static_cast<uint8_t>(h.view().values[0]);
  assert(length>=2 && length<=12);
  uint16_t seen=0;
  for (unsigned i=0;i<300 && h.view().phase==Phase::Watch;++i) {
    const View v=h.view();
    if (v.flashSymbol!=kNoSymbol) {
      assert(v.flashSymbol<2 && v.progress<length);
      sequence[v.progress]=v.flashSymbol; seen|=static_cast<uint16_t>(1u<<v.progress);
    }
    h.engine.takeTone(); h.advance(100);
  }
  assert(seen==(1u<<length)-1 && h.view().phase==Phase::Repeat);
  bool different=false;
  for (uint8_t i=1;i<length;++i) if (sequence[i]!=sequence[0]) different=true;
  assert(different); // Two actual symbols, not an accidental all-identical round.
  return length;
}
static void win_simon(Harness& h,const uint8_t* sequence,uint8_t length) {
  for (uint8_t i=0;i<length;++i) h.press(sequence[i]?Input::Touch:Input::Button);
  assert(h.view().phase==Phase::Result && h.view().body==TextId::SimonWin);
}
static void test_simon_adapts_two_to_twelve_and_wrong_input() {
  Harness h; h.open(TextId::Simon); uint8_t sequence[12]={};
  for (uint8_t length=2;length<=12;++length) {
    assert(watch_simon(h,sequence)==length); win_simon(h,sequence,length);
    assert(h.progress.simonBest==length);
    assert(h.progress.simonTarget==(length<12?length+1:12));
    h.advance(800); h.press(Input::Touch);
  }
  assert(h.progress.simonWins==11 && (h.progress.badges&BadgeMemoryValue));
  assert(watch_simon(h,sequence)==12);
  const uint16_t xp=h.progress.xp;
  h.press(sequence[0]?Input::Button:Input::Touch);
  assert(h.view().body==TextId::SimonRetry && h.progress.simonTarget==11);
  assert(h.progress.xp==xp && h.progress.simonWins==11 && h.progress.simonBest==12);
}
static void test_simon_timeout_age_pause_and_millis_wrap() {
  Harness h(UINT32_MAX-2500u,5); h.open(TextId::Simon); uint8_t sequence[12]={};
  const uint8_t length=watch_simon(h,sequence); assert(h.view().values[1]==6);
  h.press(sequence[0]?Input::Touch:Input::Button);
  h.engine.pause(h.now); h.advance(3u*60u*60u*1000u+1000u);
  h.press(Input::Button); assert(h.view().phase==Phase::Repeat && h.view().progress==1);
  h.engine.resume(h.now);
  for (uint8_t i=1;i<length;++i) h.press(sequence[i]?Input::Touch:Input::Button);
  assert(h.view().body==TextId::SimonWin);
  h.advance(800); h.press(Input::Touch); watch_simon(h,sequence);
  const uint16_t xp=h.progress.xp;
  // Direct late input checks its own deadline, even without an intervening tick.
  h.now+=6000; h.engine.onInput(sequence[0]?Input::Touch:Input::Button,h.now);
  assert(h.view().body==TextId::SimonTimeout && h.progress.xp==xp);
  Harness older(100,12); older.open(TextId::Simon);
  assert(older.view().values[1]==4);
  older.advance(100000); // Watch cues are not skipped by a stalled main loop.
  assert(older.view().phase==Phase::Watch);
}
#endif

static void test_confirmed_day_rewards_and_bounded_surprises() {
  Progress p=initialProgress(); detail::GameContext c; c.init(p,8,1,0);
  for (unsigned i=0;i<100;++i) c.maybeSurprise((i+1)*21000u);
  assert(p.xp==0 && p.surpriseCount==0); // No clock, no daily rewards.
  c.setDay(300); assert(p.dailyDay==300);
#if KIDS_ENABLE_PET || KIDS_ENABLE_STORY || KIDS_ENABLE_SIMON
  for (uint8_t i=0;i<3;++i) c.dailyAction(p.dailyKind);
  assert(c.canClaim()); c.claim(); assert(p.xp==10 && p.lastRewardDay==300);
  c.claim(); assert(p.xp==10);
  c.setDay(299); assert(p.dailyDay==300 && !c.canClaim());
  c.setDay(301); assert(p.dailyDay==301 && p.dailyCount==0 && !p.dailyClaimed);
#else
  assert(!c.canClaim());
#endif
  const uint16_t xp=p.xp;
  for (unsigned i=0;i<300;++i) {
    c.maybeSurprise((i+1)*21000u); assert(p.surpriseCount<=2);
  }
  assert(p.surpriseCount==2 && p.xp==xp+4);
  for (unsigned i=0;i<300;++i) c.maybeSurprise((i+301)*21000u);
  assert(p.xp==xp+4 && p.surpriseCount==2);
}

static void test_discoverable_secret_and_four_hour_update_run() {
  Harness h(UINT32_MAX-60000u); h.open(TextId::Progress);
  h.press(Input::Touch); h.advance(1601); h.press(Input::Touch); h.press(Input::Button);
  assert(!h.progress.secretUnlocked);
  h.press(Input::Touch); h.press(Input::Touch); h.press(Input::Button);
  assert(h.progress.secretUnlocked && h.progress.xp==15);
  assert(h.progress.badges&BadgeSecretValue);
  h.press(Input::Touch); h.press(Input::Touch); h.press(Input::Button);
  assert(h.progress.xp==15);
  h.home(); const uint8_t food=h.progress.petFood,joy=h.progress.petJoy,energy=h.progress.petEnergy;
  // 14,400 real engine updates over four simulated hours, crossing uint32 wrap.
  for (unsigned i=0;i<14400;++i) { h.advance(1000); assert(h.view().count<=kMaxOptions); }
  assert(h.progress.xp==15 && h.progress.petFood==food && h.progress.petJoy==joy && h.progress.petEnergy==energy);
  h.engine.exit(); const uint16_t xp=h.progress.xp;
  h.press(Input::Touch); h.advance(10000); assert(h.progress.xp==xp);
}

int main() {
  test_contract_defaults_and_flags(); test_normalization();
#if KIDS_ENABLE_PET
  test_pet_care_growth_and_no_absence_penalty(); test_pet_rest_pauses_and_all_three_tricks();
#endif
#if KIDS_ENABLE_STORY
  test_story_unlocks_six_milestones_and_no_repeat_xp(); test_story_pause_and_daily_claim_integration();
#endif
#if KIDS_ENABLE_SIMON
  test_simon_adapts_two_to_twelve_and_wrong_input(); test_simon_timeout_age_pause_and_millis_wrap();
#endif
  test_confirmed_day_rewards_and_bounded_surprises();
  test_discoverable_secret_and_four_hour_update_run();
  printf("PASS kids games P1 (pet=%d story=%d simon=%d); Engine=%zu Progress=%zu View=%zu; total=%zu bytes\n",
    KIDS_ENABLE_PET,KIDS_ENABLE_STORY,KIDS_ENABLE_SIMON,sizeof(Engine),sizeof(Progress),sizeof(View),
    sizeof(Engine)+sizeof(Progress)+sizeof(View));
  return 0;
}
