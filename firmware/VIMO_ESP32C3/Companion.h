#pragma once
#include <stdint.h>
#include <string.h>
namespace vimo {
enum class IdleEvent : uint8_t { None, Gentle, Strong };
class IdleCompanion {
 public:
  void touch(uint32_t now) { since_=now; stage_=0; }
  uint32_t elapsed(uint32_t now) const { return uint32_t(now-since_); }
  uint8_t stage() const { return stage_; }
  IdleEvent tick(uint32_t now, bool allowed, uint32_t gentle, uint32_t strong) {
    if(!allowed || stage_==2 || int32_t(now-since_)<0)return IdleEvent::None;
    const uint32_t age=elapsed(now);
    // A busy robot that becomes free after 90 min emits ONE alert, not a burst.
    if(age>=strong){stage_=2;return IdleEvent::Strong;}
    if(stage_==0 && age>=gentle){stage_=1;return IdleEvent::Gentle;}
    return IdleEvent::None;
  }
 private: uint32_t since_=0; uint8_t stage_=0;
};
// Existing six expressions; do not repeat the currently displayed mood.
inline const char* randomMood(uint32_t entropy, const char* current) {
  static const char* const names[]={"happy","love","neutral","sleepy","sad","angry"};
  int excluded=-1;
  for(int i=0;i<6;++i)if(!strcmp(current,names[i])){excluded=i;break;}
  unsigned index=entropy%(excluded<0?6:5);
  if(excluded>=0 && index>=unsigned(excluded))++index;
  return names[index];
}
}
