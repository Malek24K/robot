#pragma once
#include <stdint.h>
#include <math.h>
#include <string.h>

// Shared by the actual firmware and pixel-level host previews/tests.
// Canvas is 128x42; the compositor places it BELOW the yellow status strip.
namespace nuno_face {
enum class Mood { Neutral, Happy, Love, Sleepy, Sad, Angry };
inline Mood moodFrom(const char* s) {
  if(!strcmp(s,"happy"))return Mood::Happy;
  if(!strcmp(s,"love"))return Mood::Love;
  if(!strcmp(s,"sleepy"))return Mood::Sleepy;
  if(!strcmp(s,"sad"))return Mood::Sad;
  if(!strcmp(s,"angry"))return Mood::Angry;
  return Mood::Neutral;
}
inline float smooth(float x){return x*x*(3-2*x);}
inline float maximum(float a,float b){return a>b?a:b;}
inline float minimum(float a,float b){return a<b?a:b;}
inline bool pill(float x,float y,float hw,float hh,float radius){
  const float r=minimum(radius,hh);
  const float dx=maximum(fabsf(x)-hw+r,0),dy=maximum(fabsf(y)-hh+r,0);
  return fabsf(x)<=hw && fabsf(y)<=hh && dx*dx+dy*dy<=r*r;
}

class Animator {
 public:
  void seed(uint32_t value){rng_=value?value:0x13579bdfU;}
  template<class Canvas> void draw(Canvas& c,uint32_t now,Mood wanted,const char* personality){
    if(!started_){started_=true;last_=now;nextBlink_=now+2300;nextLook_=now+1900;shown_=target_=wanted;}
    const uint32_t elapsed=now-last_;last_=now;
    const float dt=float(elapsed>100?100:elapsed);
    if(wanted!=target_){target_=wanted;transition_=true;blinking_=true;blinkAt_=now;}
    if(!blinking_ && int32_t(now-nextBlink_)>=0){blinking_=true;blinkAt_=now;transition_=false;}
    float openness=1;
    if(blinking_){
      const uint32_t t=now-blinkAt_;
      if(t<95)openness=1-smooth(t/95.f);
      else if(t<140){openness=0;if(transition_)shown_=target_;}
      else if(t<280){if(transition_)shown_=target_;openness=smooth((t-140)/140.f);}
      else{shown_=target_;blinking_=false;nextBlink_=now+2500+next()%3600;}
    }
    const bool playful=!strcmp(personality,"playful"),calm=!strcmp(personality,"calm");
    if(int32_t(now-nextLook_)>=0){
      targetX_=float(int(next()%5)-2)*(playful?1.35f:calm?.45f:1.f);
      targetY_=float(int(next()%3)-1)*.6f;
      nextLook_=now+(calm?5200:playful?1500:2800)+next()%1500;
    }
    const float a=dt/(140.f+dt);
    gazeX_+=(targetX_-gazeX_)*a;gazeY_+=(targetY_-gazeY_)*a;
    const float phase=float(now%12000)*.0062831853f;
    const float breath=sinf(phase/(playful?1.6f:3.8f));
    const float cy=20.5f+gazeY_+breath*(playful?.35f:.18f);
    const float pulse=shown_==Mood::Love ? 1.f+.035f*sinf(phase/1.3f):1.f;
    for(int eye=0;eye<2;++eye){
      const float cx=(eye?94.f:34.f)+gazeX_;
      // Limit scanning to this eye; compute the vertical transform once per row.
      const int left=int(cx)-24,right=int(cx)+25;
      for(int y=2;y<40;++y){
        const float dy=y+.5f-cy,yy=dy/maximum(openness,.08f);
        for(int x=left;x<right;++x){
        const float dx=x+.5f-cx;
        bool lit=false;
        if(openness<.08f)lit=pill(dx,dy,22,1.25f,1.25f);
        else {
          if(shown_==Mood::Love){
            const float hx=dx/(19.5f*pulse),hy=(1.f-yy)/(14.f*pulse);
            const float k=hx*hx+hy*hy-1;
            lit=k*k*k-hx*hx*hy*hy*hy<=0;
          }else if(shown_==Mood::Happy){
            const float curve=-10.f+.021f*dx*dx;
            lit=fabsf(dx)<=22 && yy>=curve && yy<=curve+9.5f;
          }else{
            const float hh=shown_==Mood::Sleepy?5.5f:16.f;
            lit=pill(dx,yy,22,hh,11);
            const float inward=eye?-dx:dx;
            if(shown_==Mood::Angry)lit=lit && yy>=-9.f+inward*.36f;
            if(shown_==Mood::Sad)lit=lit && yy>=-9.f-inward*.30f;
          }
        }
        if(lit)c.drawPixel(x,y,1);
        }
      }
    }
  }
 private:
  uint32_t next(){rng_^=rng_<<13;rng_^=rng_>>17;rng_^=rng_<<5;return rng_;}
  uint32_t rng_=0x13579bdfU,last_=0,nextBlink_=0,blinkAt_=0,nextLook_=0;
  bool started_=false,blinking_=false,transition_=false;
  Mood shown_=Mood::Neutral,target_=Mood::Neutral;
  float gazeX_=0,gazeY_=0,targetX_=0,targetY_=0;
};
}
