#pragma once
#include <stdint.h>
namespace nuno_sound {
enum class Pattern : uint8_t { Notice, Message, Timer };
struct Note { uint16_t hz, ms; };
class Sequencer {
 public:
  void start(Pattern p,uint32_t now){ pattern_=p; index_=0; since_=now; active_=true; }
  void stop(){active_=false;}
  bool active() const{return active_;}
  uint16_t tick(uint32_t now){
    if(!active_)return 0;
    const Note* notes=pattern_==Pattern::Timer?timer:pattern_==Pattern::Message?message:notice;
    const uint8_t count=pattern_==Pattern::Timer?7:pattern_==Pattern::Message?3:1;
    while(active_ && uint32_t(now-since_)>=notes[index_].ms){
      since_+=notes[index_].ms;if(++index_>=count)active_=false;
    }
    return active_?notes[index_].hz:0;
  }
 private:
  Pattern pattern_=Pattern::Notice;uint8_t index_=0;uint32_t since_=0;bool active_=false;
  static constexpr Note notice[1]={{2200,110}};
  static constexpr Note message[3]={{1800,100},{0,70},{2400,140}};
  static constexpr Note timer[7]={{1800,160},{0,90},{2200,160},{0,90},{2600,240},{0,100},{2600,180}};
};
constexpr Note Sequencer::notice[1];constexpr Note Sequencer::message[3];constexpr Note Sequencer::timer[7];
}
