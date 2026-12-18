#pragma once
#include "KidsGameTypes.h"
#include "games/GameContext.h"
#include "games/PetGame.h"
#include "games/ExplorerGame.h"
#include "games/SimonGame.h"

namespace vimo_kids {

class Engine {
 public:
  Engine() : current_(Game::Home),homeSelection_(0),secretStep_(0),
      active_(false),paused_(false),surpriseVisible_(false),pauseAt_(0),
      secretAt_(0),surpriseAt_(0),surpriseText_(TextId::None),request_(Request::None) {}

  void init(Progress& progress,uint8_t age,uint32_t seed,uint32_t now) {
    context_.init(progress,age,seed,now); current_=Game::Home;
    homeSelection_=0; secretStep_=0; active_=true; paused_=false;
    surpriseVisible_=false; pauseAt_=now; secretAt_=now; surpriseAt_=now;
    surpriseText_=TextId::None; request_=Request::None;
  }
  void update(uint32_t now) {
    if (!active_ || paused_) return;
#if KIDS_ENABLE_PET
    if (current_==Game::Pet) pet_.update(now);
#endif
#if KIDS_ENABLE_STORY
    if (current_==Game::Explorer) story_.update(now);
#endif
#if KIDS_ENABLE_SIMON
    if (current_==Game::Simon) simon_.update(now);
#endif
    if (secretStep_ && elapsed(now,secretAt_)>1500u) secretStep_=0;
    collectSurprise(now);
    if (surpriseVisible_ && elapsed(now,surpriseAt_)>=1600u) surpriseVisible_=false;
  }
  void onInput(Input input,uint32_t now) {
    if (!active_ || paused_) return;
    update(now);
    if (input==Input::Back) {
      secretStep_=0; surpriseVisible_=false;
#if KIDS_ENABLE_PET
      if (current_==Game::Pet && !pet_.atRoot()) { pet_.onInput(input,now); return; }
#endif
#if KIDS_ENABLE_STORY
      if (current_==Game::Explorer && !story_.atRoot()) { story_.onInput(input,now); return; }
#endif
      if (current_==Game::Home) request_=Request::Parents;
      else home();
      return;
    }
    switch (current_) {
      case Game::Home: homeInput(input,now); break;
      case Game::Progress: secretInput(input,now); break;
      case Game::Mission:
        if (input==Input::Touch) context_.claim();
        break;
      case Game::Pet:
#if KIDS_ENABLE_PET
        pet_.onInput(input,now);
#endif
        break;
      case Game::Explorer:
#if KIDS_ENABLE_STORY
        story_.onInput(input,now);
#endif
        break;
      case Game::Simon:
#if KIDS_ENABLE_SIMON
        simon_.onInput(input,now);
#endif
        break;
    }
    collectSurprise(now);
  }
  void draw(View& v) const {
    detail::clearView(v,Game::Home,TextId::KidsHome,Icon::Pet);
    if (!active_ || !context_.progress) return;
    const Progress& p=context_.data();
    switch (current_) {
      case Game::Home:
        v.count=homeOptions(v.options); v.selection=homeSelection_;
        overview(v); break;
      case Game::Progress:
        detail::clearView(v,Game::Progress,TextId::Progress,Icon::Trophy);
        v.body=p.secretUnlocked?TextId::XPAndBadges:TextId::SecretHint;
        v.hint=TextId::BackHold; overview(v);
        if (p.secretUnlocked) v.flags|=ViewSecretFound;
        if (surpriseVisible_) { v.body=TextId::SecretFound; v.flags|=ViewSuccess; }
        break;
      case Game::Mission: drawMission(v); break;
      case Game::Pet:
#if KIDS_ENABLE_PET
        pet_.draw(v);
#endif
        break;
      case Game::Explorer:
#if KIDS_ENABLE_STORY
        story_.draw(v);
#endif
        break;
      case Game::Simon:
#if KIDS_ENABLE_SIMON
        simon_.draw(v);
#endif
        break;
    }
    if (surpriseVisible_ && surpriseText_!=TextId::None && current_!=Game::Home) {
      v.body=surpriseText_; v.icon=Icon::Gift; v.flags|=ViewSuccess;
    }
  }
  void exit() {
#if KIDS_ENABLE_PET
    pet_.exit();
#endif
#if KIDS_ENABLE_STORY
    story_.exit();
#endif
#if KIDS_ENABLE_SIMON
    simon_.exit();
#endif
    active_=false; paused_=false; surpriseVisible_=false;
    context_.tone=Tone{0,0}; request_=Request::None;
  }
  void pause(uint32_t now) {
    if (!active_ || paused_) return;
    paused_=true; pauseAt_=now; context_.tone=Tone{0,0};
  }
  void resume(uint32_t now) {
    if (!active_ || !paused_) return;
    const uint32_t delta=elapsed(now,pauseAt_);
#if KIDS_ENABLE_PET
    if (current_==Game::Pet) pet_.shiftTime(delta);
#endif
#if KIDS_ENABLE_STORY
    if (current_==Game::Explorer) story_.shiftTime(delta);
#endif
#if KIDS_ENABLE_SIMON
    if (current_==Game::Simon) simon_.shiftTime(delta);
#endif
    context_.lastSurpriseAt+=delta; secretAt_+=delta; surpriseAt_+=delta;
    paused_=false;
  }
  void setDay(int32_t confirmedDay) {
    if (context_.progress) context_.setDay(confirmedDay);
  }
  bool takeDirty() {
    const bool result=context_.dirty; context_.dirty=false; return result;
  }
  Tone takeTone() {
    const Tone tone=context_.tone; context_.tone=Tone{0,0}; return tone;
  }
  Request takeRequest() {
    const Request request=request_; request_=Request::None; return request;
  }

 private:
  detail::GameContext context_;
#if KIDS_ENABLE_PET
  PetGame pet_;
#endif
#if KIDS_ENABLE_STORY
  ExplorerGame story_;
#endif
#if KIDS_ENABLE_SIMON
  SimonGame simon_;
#endif
  Game current_;
  uint8_t homeSelection_,secretStep_;
  bool active_,paused_,surpriseVisible_;
  uint32_t pauseAt_,secretAt_,surpriseAt_;
  TextId surpriseText_;
  Request request_;

  static uint8_t homeOptions(TextId* options) {
    uint8_t count=0;
#if KIDS_ENABLE_PET
    options[count++]=TextId::Pet;
#endif
#if KIDS_ENABLE_STORY
    options[count++]=TextId::Explorer;
#endif
#if KIDS_ENABLE_SIMON
    options[count++]=TextId::Simon;
#endif
#if KIDS_ENABLE_PET || KIDS_ENABLE_STORY || KIDS_ENABLE_SIMON
    options[count++]=TextId::Mission;
#endif
    options[count++]=TextId::Progress; options[count++]=TextId::Parents;
    return count;
  }
  void home() {
#if KIDS_ENABLE_PET
    pet_.exit();
#endif
#if KIDS_ENABLE_STORY
    story_.exit();
#endif
#if KIDS_ENABLE_SIMON
    simon_.exit();
#endif
    current_=Game::Home; secretStep_=0; surpriseVisible_=false;
    context_.tone=Tone{0,0};
  }
  void homeInput(Input input,uint32_t now) {
    (void)now; // Valid in the all-games-disabled measurement build as well.
    TextId options[kMaxOptions]={};
    const uint8_t count=homeOptions(options);
    if (input==Input::Button) {
      homeSelection_=static_cast<uint8_t>((homeSelection_+1)%count); return;
    }
    if (input!=Input::Touch) return;
    switch (options[homeSelection_]) {
#if KIDS_ENABLE_PET
      case TextId::Pet: current_=Game::Pet; pet_.init(context_,now); break;
#endif
#if KIDS_ENABLE_STORY
      case TextId::Explorer: current_=Game::Explorer; story_.init(context_,now); break;
#endif
#if KIDS_ENABLE_SIMON
      case TextId::Simon: current_=Game::Simon; simon_.init(context_,now); break;
#endif
      case TextId::Mission: current_=Game::Mission; break;
      case TextId::Progress: current_=Game::Progress; secretStep_=0; break;
      case TextId::Parents: request_=Request::Parents; break;
      default: break;
    }
  }
  void overview(View& v) const {
    const Progress& p=context_.data();
    v.values[0]=p.xp; v.values[1]=p.level; v.values[2]=static_cast<uint16_t>(p.badges);
    v.values[3]=p.storyChapter; v.values[4]=p.simonBest; v.values[5]=p.petStage;
  }
  void drawMission(View& v) const {
    const Progress& p=context_.data();
    detail::clearView(v,Game::Mission,TextId::Mission,Icon::Gift);
    v.values[0]=p.dailyCount; v.values[1]=detail::missionTarget(p.dailyKind);
    v.values[2]=10; v.values[3]=p.dailyKind; v.values[4]=p.dailyClaimed;
    v.progress=p.dailyCount; v.maxProgress=detail::missionTarget(p.dailyKind);
    v.hint=TextId::BackHold;
    if (!context_.dayConfirmed) v.body=TextId::DailyClock;
    else if (p.dailyClaimed || p.lastRewardDay>=p.dailyDay) v.body=TextId::DailyClaimed;
    else if (context_.canClaim()) {
      v.body=TextId::DailyReady; v.hint=TextId::TouchContinue; v.flags|=ViewCanClaim;
    } else v.body=p.dailyKind==0?TextId::DailyCare:(p.dailyKind==1?TextId::DailyStory:TextId::DailySimon);
  }
  void secretInput(Input input,uint32_t now) {
    if (context_.data().secretUnlocked) return;
    if (secretStep_ && elapsed(now,secretAt_)>1500u) secretStep_=0;
    if (input==Input::Touch) {
      secretStep_=secretStep_<2?static_cast<uint8_t>(secretStep_+1):1;
      secretAt_=now;
    } else if (input==Input::Button && secretStep_==2) {
      context_.data().secretUnlocked=1; context_.dirty=true;
      context_.badge(BadgeSecretValue); context_.xp(15); context_.beep(1175,180);
      surpriseText_=TextId::SecretFound; surpriseVisible_=true; surpriseAt_=now;
      secretStep_=0;
    } else secretStep_=0;
  }
  void collectSurprise(uint32_t now) {
    if (context_.surprise==TextId::None) return;
    surpriseText_=context_.surprise; context_.surprise=TextId::None;
    surpriseAt_=now; surpriseVisible_=true;
  }
};

static_assert(sizeof(Engine)+sizeof(Progress)+sizeof(View)<4096,
              "KIDS pure game core exceeds its 4 KB RAM goal");

}  // namespace vimo_kids
