#pragma once
#include "GameContext.h"

namespace vimo_kids {
class PetGame {
 public:
  PetGame() : context_(0), phase_(Phase::Menu), selection_(0), trick_(0),
      step_(0), teachMenu_(false), hasAction_(false), since_(0), lastAction_(0),
      notice_(TextId::None), noticeIcon_(Icon::Pet) {}

  void init(detail::GameContext& context, uint32_t now) {
    context_ = &context; phase_ = Phase::Menu; selection_ = 0; trick_ = 0;
    step_ = 0; teachMenu_ = false; hasAction_ = false; since_ = now;
    lastAction_ = now; notice_ = TextId::None; noticeIcon_ = Icon::Pet;
  }
  void update(uint32_t now) {
    if (!context_) return;
    setNow(now);
    if (phase_ == Phase::Notice && elapsed(now,since_) >= 1600u)
      phase_ = Phase::Menu;
    if (phase_ == Phase::Rest && elapsed(now,since_) >= 8000u) {
      Progress& p = context_->data(); p.petEnergy = detail::addStat(p.petEnergy,35);
      const bool grew = context_->care(); context_->xp(2); context_->dailyAction(0);
      context_->maybeSurprise(now); context_->beep(660,120);
      show(grew ? TextId::PetGrowing : TextId::PetRested,Icon::Moon,now);
    } else if (phase_ == Phase::Practice && elapsed(now,since_) >= 7000u) {
      step_ = 0; since_ = now; // Gentle restart, no lost XP or learned trick.
    }
  }
  void onInput(Input input, uint32_t now) {
    if (!context_) return;
    if (input == Input::Back) {
      phase_ = Phase::Menu; teachMenu_ = false; selection_ = 0; return;
    }
    if (phase_ == Phase::Rest) return;
    if (phase_ == Phase::Practice) { practice(input,now); return; }
    if (phase_ == Phase::Notice) {
      if (elapsed(now,since_) < 500u) return;
      phase_ = Phase::Menu;
      return; // A dismissing touch cannot also activate the next action.
    }
    if (input == Input::Button) {
      selection_ = static_cast<uint8_t>((selection_ + 1) % (teachMenu_ ? 3 : 4));
      return;
    }
    if (input != Input::Touch) return;
    if (teachMenu_) {
      trick_ = selection_; step_ = 0;
      if (context_->data().tricksMask & (1u << trick_))
        show(TextId::TrickKnown,trickIcon(),now);
      else { phase_ = Phase::Practice; since_ = now; }
      return;
    }
    if (selection_ == 3) { teachMenu_ = true; selection_ = 0; return; }
    if (hasAction_ && elapsed(now,lastAction_) < 1500u) return;
    Progress& p = context_->data();
    if (selection_ == 0) {
      if (p.petFood >= 100) { show(TextId::PetFull,Icon::Food,now); return; }
      p.petFood = detail::addStat(p.petFood,18); p.petJoy = detail::addStat(p.petJoy,3);
      completeCare(TextId::PetFed,Icon::Food,now);
    } else if (selection_ == 1) {
      if (p.petEnergy < 10) { show(TextId::PetNeedsRest,Icon::Moon,now); return; }
      p.petJoy = detail::addStat(p.petJoy,15);
      p.petEnergy = detail::subtractStat(p.petEnergy,8);
      p.petFood = detail::subtractStat(p.petFood,3);
      completeCare(TextId::PetPlayed,Icon::Ball,now);
    } else if (selection_ == 2) {
      if (p.petEnergy >= 100) { show(TextId::PetRested,Icon::Moon,now); return; }
      phase_ = Phase::Rest; since_ = now; lastAction_ = now; hasAction_ = true;
    }
  }
  void draw(View& v) const {
    detail::clearView(v,Game::Pet,teachMenu_ ? TextId::Teach : TextId::Pet,Icon::Pet);
    if (!context_) return;
    const Progress& p = context_->data(); v.phase = phase_;
    v.values[0]=p.petFood; v.values[1]=p.petJoy; v.values[2]=p.petEnergy;
    v.values[3]=p.petStage; v.values[4]=p.tricksMask; v.values[5]=p.carePoints;
    if (phase_ == Phase::Menu) {
      v.count = teachMenu_ ? 3 : 4; v.selection = selection_;
      if (teachMenu_) {
        v.options[0]=TextId::TrickWave; v.options[1]=TextId::TrickSpin;
        v.options[2]=TextId::TrickBow;
      } else {
        v.options[0]=TextId::Feed; v.options[1]=TextId::Play;
        v.options[2]=TextId::Rest; v.options[3]=TextId::Teach;
      }
    } else if (phase_ == Phase::Rest) {
      v.body=TextId::PetResting; v.icon=Icon::Moon; v.hint=TextId::BackHold;
      v.progress=restProgress_; v.maxProgress=8;
    } else if (phase_ == Phase::Practice) {
      v.body=TextId::Practice; v.icon=trickIcon(); v.hint=TextId::BackHold;
      v.flashSymbol=pattern(trick_,step_);
      v.progress=static_cast<uint16_t>(p.trickPractice[trick_]*length(trick_)+step_);
      v.maxProgress=static_cast<uint16_t>(3*length(trick_));
    } else {
      v.body=notice_; v.icon=noticeIcon_; v.hint=TextId::TouchContinue;
      if (notice_==TextId::Practice || notice_==TextId::TrickLearned || notice_==TextId::TrickKnown) {
        v.progress=static_cast<uint16_t>(p.trickPractice[trick_]*length(trick_));
        v.maxProgress=static_cast<uint16_t>(3*length(trick_));
      }
      if (notice_==TextId::TrickLearned || notice_==TextId::PetGrowing)
        v.flags |= ViewSuccess;
    }
  }
  void exit() { context_=0; }
  bool atRoot() const { return phase_==Phase::Menu && !teachMenu_; }
  void shiftTime(uint32_t delta) { since_+=delta; lastAction_+=delta; }
  void setNow(uint32_t now) {
    if (phase_==Phase::Rest) {
      const uint32_t seconds=elapsed(now,since_)/1000u;
      restProgress_=static_cast<uint8_t>(seconds>8?8:seconds);
    } else restProgress_=0;
  }

 private:
  detail::GameContext* context_;
  Phase phase_;
  uint8_t selection_,trick_,step_;
  bool teachMenu_,hasAction_;
  uint32_t since_,lastAction_;
  TextId notice_;
  Icon noticeIcon_;
  uint8_t restProgress_ = 0;

  static uint8_t length(uint8_t trick) { return trick==0?2:3; }
  static uint8_t pattern(uint8_t trick,uint8_t step) {
    static const uint8_t symbols[3][3]={{1,0,0},{0,1,0},{1,1,0}};
    return symbols[trick][step];
  }
  Icon trickIcon() const { return trick_==0?Icon::Wave:(trick_==1?Icon::Spin:Icon::Bow); }
  void show(TextId id,Icon icon,uint32_t now) {
    notice_=id; noticeIcon_=icon; phase_=Phase::Notice; since_=now;
  }
  void completeCare(TextId id,Icon icon,uint32_t now) {
    lastAction_=now; hasAction_=true;
    const bool grew=context_->care(); context_->xp(2); context_->dailyAction(0);
    context_->maybeSurprise(now); context_->beep(660,120);
    show(grew?TextId::PetGrowing:id,icon,now);
  }
  void practice(Input input,uint32_t now) {
    const uint8_t symbol=input==Input::Touch?1:0;
    if (symbol!=pattern(trick_,step_)) { step_=0; since_=now; return; }
    ++step_; since_=now; context_->beep(symbol?784:523,100);
    if (step_<length(trick_)) return;
    Progress& p=context_->data();
    if (p.trickPractice[trick_]<3) ++p.trickPractice[trick_];
    context_->care(); context_->xp(2); context_->dailyAction(0);
    p.petJoy=detail::addStat(p.petJoy,3);
    if (p.trickPractice[trick_]>=3) {
      p.tricksMask|=static_cast<uint8_t>(1u<<trick_);
      context_->badge(BadgeTeacherValue); context_->xp(6);
      show(TextId::TrickLearned,trickIcon(),now);
    } else show(TextId::Practice,trickIcon(),now);
    context_->maybeSurprise(now);
  }
};
}  // namespace vimo_kids
