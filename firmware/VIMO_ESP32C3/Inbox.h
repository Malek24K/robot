#pragma once
#include <stdint.h>
#include <string.h>
namespace vimo {
class Inbox {
 public:
  enum { FrameBytes=672, MaxPages=8 };
  void clear(){available_=viewing_=false;count_=page_=seen_=0;text_[0]=0;}
  void text(const char* value) {
    const size_t n=strlen(value);const size_t kept=n<sizeof(text_)-1?n:sizeof(text_)-1;
    memcpy(text_,value,kept);text_[kept]=0;bitmap_=false;count_=1;reset();
  }
  bool frames(const uint8_t* source,uint8_t count) {
    if(!source || !count || count>MaxPages)return false;
    memcpy(frames_,source,size_t(count)*FrameBytes);bitmap_=true;count_=count;text_[0]=0;reset();return true;
  }
  bool available()const{return available_;}
  bool hasBitmap()const{return bitmap_;}
  const uint8_t* frame()const{return frames_[page_];}
  const char* text()const{return text_;}
  uint8_t page()const{return page_;}
  uint8_t count()const{return count_;}
  // Call only while this page is actually being rendered on an ON display.
  // Every page needs a continuous two-second dwell before it is counted read.
  bool visible(uint32_t now) {
    if(!available_)return false;
    if(!viewing_){viewing_=true;since_=now;}
    const uint32_t age=uint32_t(now-since_);
    if(age>=2000)seen_|=uint8_t(1U<<page_);
    const bool complete=seen_==uint8_t((1U<<count_)-1);
    if(age>=4000 && count_>1){page_=uint8_t((page_+1)%count_);since_=now;}
    return complete;
  }
  void leave(){viewing_=false;}
 private:
  void reset(){available_=true;page_=seen_=0;viewing_=false;}
  uint8_t frames_[MaxPages][FrameBytes]={};char text_[401]={};
  uint8_t page_=0,count_=0,seen_=0;uint32_t since_=0;
  bool available_=false,bitmap_=false,viewing_=false;
};
}
