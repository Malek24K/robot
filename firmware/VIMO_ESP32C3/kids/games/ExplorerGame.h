#pragma once
#include "GameContext.h"

namespace vimo_kids {
class ExplorerGame {
 public:
  ExplorerGame() : context_(0),phase_(Phase::Menu),selection_(0),step_(0),
      since_(0),waitSeconds_(0),result_(TextId::None),success_(false) {}
  void init(detail::GameContext& context,uint32_t now) {
    context_=&context; phase_=Phase::Menu;
    selection_=context.data().storyChapter<6?context.data().storyChapter:5;
    step_=0; since_=now; waitSeconds_=0; result_=TextId::None; success_=false;
  }
  void update(uint32_t now) {
    if (!context_ || phase_!=Phase::Task || selection_!=3) return;
    const uint32_t seconds=elapsed(now,since_)/1000u;
    waitSeconds_=static_cast<uint8_t>(seconds>8?8:seconds);
    if (seconds>=8) complete(now);
  }
  void onInput(Input input,uint32_t now) {
    if (!context_) return;
    if (input==Input::Back) { phase_=Phase::Menu; return; }
    if (phase_==Phase::Menu) {
      if (input==Input::Button) { selection_=static_cast<uint8_t>((selection_+1)%6); return; }
      if (input!=Input::Touch) return;
      if (locked(selection_)) {
        phase_=Phase::Result; result_=TextId::ChapterLocked; success_=false;
      } else phase_=Phase::Story;
      since_=now; return;
    }
    if (phase_==Phase::Story) {
      if (input==Input::Touch) { phase_=Phase::Task; step_=0; since_=now; waitSeconds_=0; }
      return;
    }
    if (phase_==Phase::Result) {
      if (input==Input::Touch && elapsed(now,since_)>=500u) {
        phase_=Phase::Menu;
        if (success_ && selection_<5) ++selection_;
      }
      return;
    }
    if (phase_!=Phase::Task) return;
    if (selection_==0 || selection_==2 || selection_==5) {
      if (input==Input::Touch) complete(now);
    } else if (selection_==1 || selection_==4) {
      const uint8_t symbol=input==Input::Touch?1:0;
      if (symbol!=pattern(selection_,step_)) { step_=0; return; }
      ++step_; context_->beep(symbol?784:523,100);
      if (step_>=taskLength(selection_)) complete(now);
    }
  }
  void draw(View& v) const {
    detail::clearView(v,Game::Explorer,TextId::Explorer,chapterIcon(selection_));
    if (!context_) return;
    v.phase=phase_;
    v.values[0]=selection_+1; v.values[1]=requiredLevel(selection_);
    v.values[2]=context_->data().level; v.values[3]=context_->data().storyChapter;
    if (phase_==Phase::Menu) {
      v.count=6; v.selection=selection_;
      for (uint8_t i=0;i<6;++i) {
        v.options[i]=chapterText(i);
        if (locked(i)) v.lockedMask|=static_cast<uint8_t>(1u<<i);
      }
    } else {
      v.title=chapterText(selection_); v.hint=TextId::TouchContinue;
      if (phase_==Phase::Story) v.body=storyText(selection_);
      else if (phase_==Phase::Result) {
        v.body=result_; if (success_) v.flags|=ViewSuccess;
      } else {
        v.body=taskText(selection_);
        if (selection_==1 || selection_==4) {
          v.flashSymbol=pattern(selection_,step_); v.progress=step_;
          v.maxProgress=taskLength(selection_); v.hint=TextId::BackHold;
        } else if (selection_==3) {
          v.progress=waitSeconds_; v.maxProgress=8; v.hint=TextId::BackHold;
        }
      }
    }
  }
  void exit() { context_=0; }
  bool atRoot() const { return phase_==Phase::Menu; }
  void shiftTime(uint32_t delta) { since_+=delta; }
  static uint8_t requiredLevel(uint8_t chapter) {
    static const uint8_t levels[6]={1,1,2,2,3,3};
    return levels[chapter<6?chapter:5];
  }

 private:
  detail::GameContext* context_;
  Phase phase_;
  uint8_t selection_,step_;
  uint32_t since_;
  uint8_t waitSeconds_;
  TextId result_;
  bool success_;
  bool locked(uint8_t chapter) const {
    const Progress& p=context_->data();
    return chapter>p.storyChapter || p.level<requiredLevel(chapter);
  }
  static TextId chapterText(uint8_t chapter) {
    return static_cast<TextId>(static_cast<uint8_t>(TextId::Chapter1)+chapter);
  }
  static TextId storyText(uint8_t chapter) {
    return static_cast<TextId>(static_cast<uint8_t>(TextId::Story1)+chapter);
  }
  static TextId taskText(uint8_t chapter) {
    static const TextId ids[6]={TextId::TaskTidy,TextId::TaskPattern,TextId::TaskObserve,
      TextId::TaskPause,TextId::TaskSort,TextId::TaskHelp};
    return ids[chapter];
  }
  static Icon chapterIcon(uint8_t chapter) {
    static const Icon icons[6]={Icon::Map,Icon::Bridge,Icon::Leaf,Icon::Light,Icon::Book,Icon::Mountain};
    return icons[chapter];
  }
  static uint8_t taskLength(uint8_t chapter) { return chapter==1?3:4; }
  static uint8_t pattern(uint8_t chapter,uint8_t step) {
    static const uint8_t bridge[3]={0,1,0};
    static const uint8_t library[4]={1,0,1,0};
    return chapter==1?bridge[step]:library[step];
  }
  void complete(uint32_t now) {
    Progress& p=context_->data();
    if (selection_==p.storyChapter && p.storyChapter<6) {
      ++p.storyChapter; context_->dirty=true; context_->xp(12);
      if (p.storyChapter==6) context_->badge(BadgeExplorerValue);
      result_=TextId::StoryComplete;
    } else result_=TextId::ChapterDone;
    // Replaying a task can satisfy today's mission; chapter XP is never repeated.
    context_->dailyAction(1); context_->maybeSurprise(now); context_->beep(880,160);
    phase_=Phase::Result; success_=true; since_=now;
  }
};
}  // namespace vimo_kids
