#pragma once
#include "GameContext.h"

namespace vimo_kids {
class SimonGame {
 public:
  SimonGame() : context_(0),phase_(Phase::Watch),length_(2),index_(0),
      cue_(0),lit_(false),since_(0),inputAt_(0),deadline_(5000),
      result_(TextId::None),success_(false) {
    for (uint8_t i=0;i<kMaxSimonLength;++i) sequence_[i]=0;
  }
  void init(detail::GameContext& context,uint32_t now) {
    context_=&context;
    deadline_=context.age<=6?6000:(context.age<=9?5000:4000);
    start(now);
  }
  void update(uint32_t now) {
    if (!context_) return;
    if (phase_==Phase::Watch) {
      const uint32_t interval=lit_?showMs():240u;
      if (elapsed(now,since_)<interval) return;
      since_=now;
      // Advance one visible cue per update, never skip an unseen cue after lag.
      if (lit_) lit_=false;
      else if (++cue_>=length_) {
        phase_=Phase::Repeat; index_=0; inputAt_=now;
      } else {
        lit_=true; context_->beep(sequence_[cue_]?784:523,250);
      }
    } else if (phase_==Phase::Repeat && elapsed(now,inputAt_)>=deadline_)
      finish(false,TextId::SimonTimeout,now);
  }
  void onInput(Input input,uint32_t now) {
    if (!context_) return;
    if (input==Input::Back) { exit(); return; }
    if (phase_==Phase::Result) {
      if (input==Input::Touch && elapsed(now,since_)>=700u) start(now);
      return;
    }
    if (phase_!=Phase::Repeat) return;
    // Deadline is checked here too: a late input cannot bypass update().
    if (elapsed(now,inputAt_)>=deadline_) { finish(false,TextId::SimonTimeout,now); return; }
    const uint8_t symbol=input==Input::Touch?1:0;
    if (symbol!=sequence_[index_]) { finish(false,TextId::SimonRetry,now); return; }
    context_->beep(symbol?784:523,100); ++index_; inputAt_=now;
    if (index_>=length_) finish(true,TextId::SimonWin,now);
  }
  void draw(View& v) const {
    detail::clearView(v,Game::Simon,TextId::Simon,Icon::Memory);
    if (!context_) return;
    v.phase=phase_; v.values[0]=length_; v.values[1]=deadline_/1000;
    v.values[2]=context_->data().simonWins; v.values[3]=context_->data().simonBest;
    v.maxProgress=length_;
    if (phase_==Phase::Watch) {
      v.body=TextId::SimonWatch; v.hint=TextId::BackHold;
      v.flashSymbol=lit_?sequence_[cue_]:kNoSymbol; v.progress=cue_;
    } else if (phase_==Phase::Repeat) {
      v.body=TextId::SimonRepeat; v.hint=TextId::BackHold; v.progress=index_;
    } else {
      v.body=result_; v.hint=TextId::TouchContinue; v.progress=index_;
      if (success_) v.flags|=ViewSuccess;
    }
  }
  void exit() { context_=0; }
  void shiftTime(uint32_t delta) { since_+=delta; inputAt_+=delta; }

 private:
  detail::GameContext* context_;
  Phase phase_;
  uint8_t sequence_[kMaxSimonLength];
  uint8_t length_,index_,cue_;
  bool lit_;
  uint32_t since_,inputAt_;
  uint16_t deadline_;
  TextId result_;
  bool success_;
  uint32_t showMs() const { return context_->age<=6?650u:500u; }
  void start(uint32_t now) {
    length_=context_->data().simonTarget;
    if (length_<2) length_=2;
    if (length_>kMaxSimonLength) length_=kMaxSimonLength;
    bool same=true;
    for (uint8_t i=0;i<length_;++i) {
      sequence_[i]=static_cast<uint8_t>(context_->random()&1u);
      if (i && sequence_[i]!=sequence_[0]) same=false;
    }
    if (same) sequence_[length_-1]=static_cast<uint8_t>(1u-sequence_[0]);
    phase_=Phase::Watch; index_=0; cue_=0; lit_=true; since_=now; inputAt_=now;
    success_=false; result_=TextId::None;
    context_->beep(sequence_[0]?784:523,250);
  }
  void finish(bool success,TextId result,uint32_t now) {
    Progress& p=context_->data(); success_=success; result_=result;
    phase_=Phase::Result; lit_=false; since_=now;
    if (success) {
      context_->dirty=true;
      detail::increment16(p.simonWins);
      if (length_>p.simonBest) p.simonBest=length_;
      p.simonTarget=length_<kMaxSimonLength?static_cast<uint8_t>(length_+1):kMaxSimonLength;
      context_->xp(static_cast<uint16_t>(4+length_));
      if (p.simonBest>=6) context_->badge(BadgeMemoryValue);
      context_->dailyAction(2); context_->maybeSurprise(now); context_->beep(1047,160);
    } else {
      const uint8_t next=length_>2?static_cast<uint8_t>(length_-1):2;
      if (p.simonTarget!=next) { p.simonTarget=next; context_->dirty=true; }
      context_->beep(392,100); // A soft cue only; no loss of earned progress.
    }
  }
};
}  // namespace vimo_kids
