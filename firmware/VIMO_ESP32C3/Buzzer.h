#pragma once
#include <stdint.h>
namespace nuno_sound {
enum class Pattern : uint8_t { Notice, Message, Timer, Touch, IdleGentle, IdleStrong };
struct Note { uint16_t hz,ms; };
class Sequencer {
 public:
  bool start(Pattern p,uint32_t now,uint32_t duration=0,uint8_t variation=0){
    tick(now);
    if(active_ && priority(p)<priority(pattern_))return false;
    pattern_=p;index_=0;since_=started_=now;variation_=variation%3;
    limit_=duration?duration:(p==Pattern::IdleGentle?2000:p==Pattern::IdleStrong?5000:0);
    active_=true;return true;
  }
  void stop(){active_=false;}
  bool active()const{return active_;}
  bool idle()const{return pattern_==Pattern::IdleGentle || pattern_==Pattern::IdleStrong;}
  Pattern pattern()const{return pattern_;}
  uint16_t tick(uint32_t now){
    if(!active_)return 0;
    const Note* n=notes();const uint8_t count=noteCount();
    // A caller may have captured 'now' just before start() used millis().
    if(int32_t(now-started_)<0)return n[index_].hz;
    if(limit_ && uint32_t(now-started_)>=limit_){stop();return 0;}
    if(idle()){
      uint32_t phase=uint32_t(now-started_)%1000;index_=0;
      while(index_+1<count && phase>=n[index_].ms){phase-=n[index_].ms;++index_;}
      return n[index_].hz;
    }
    while(active_ && uint32_t(now-since_)>=n[index_].ms){
      since_+=n[index_].ms;if(++index_>=count)active_=false;
    }
    return active_?n[index_].hz:0;
  }
 private:
  static uint8_t priority(Pattern p){return p==Pattern::Timer?3:p==Pattern::Message?2:1;}
  const Note* notes()const {
    switch(pattern_){
      case Pattern::Timer:return timer;
      case Pattern::Message:return message;
      case Pattern::Touch:return variation_==0?touch0:variation_==1?touch1:touch2;
      case Pattern::IdleGentle:return gentle;
      case Pattern::IdleStrong:return strong;
      default:return notice;
    }
  }
  uint8_t noteCount()const {
    switch(pattern_){case Pattern::Timer:return 9;case Pattern::Message:return 5;
      case Pattern::Touch:return 5;case Pattern::IdleGentle:return 5;
      case Pattern::IdleStrong:return 7;default:return 3;}
  }
  Pattern pattern_=Pattern::Notice;uint8_t index_=0,variation_=0;
  uint32_t since_=0,started_=0,limit_=0;bool active_=false;
  // Longer, articulated patterns. The passive output is still a safe 50% PWM,
  // not a false software 'volume boost'. Active buzzers follow only the rhythm.
  static constexpr Note notice[3]={{2700,180},{0,55},{3300,220}};
  static constexpr Note message[5]={{2400,190},{0,65},{3000,220},{0,65},{3600,260}};
  static constexpr Note timer[9]={{2600,240},{0,70},{3200,240},{0,70},{3800,300},
                                 {0,100},{3200,260},{0,70},{3800,320}};
  static constexpr Note touch0[5]={{2400,90},{3000,110},{0,35},{3600,150},{3000,100}};
  static constexpr Note touch1[5]={{3300,100},{2700,100},{0,35},{3300,130},{3900,120}};
  static constexpr Note touch2[5]={{2700,120},{0,40},{3600,140},{3000,100},{3600,110}};
  // Each attention motif is exactly 1000 ms; duration caps the full sequence.
  static constexpr Note gentle[5]={{3000,240},{2600,240},{2200,300},{0,80},{2600,140}};
  static constexpr Note strong[7]={{3000,140},{3600,160},{0,60},{3300,160},
                                  {3900,180},{0,60},{2800,240}};
};
constexpr Note Sequencer::notice[3];constexpr Note Sequencer::message[5];
constexpr Note Sequencer::timer[9];constexpr Note Sequencer::touch0[5];
constexpr Note Sequencer::touch1[5];constexpr Note Sequencer::touch2[5];
constexpr Note Sequencer::gentle[5];constexpr Note Sequencer::strong[7];
}
