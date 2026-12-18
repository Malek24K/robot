#pragma once
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <Adafruit_GFX.h>
#include "KidsGameTypes.h"
#include "KidsTextAssets.h"

// Full 128x64 KIDS canvas. Rendering owns no timers, heap, state or hardware.
// The caller presents at its existing 50 ms cadence (~20 fps).
namespace vimo_kids {

enum class OverlayKind : uint8_t {
  Entry, Enroll, Pin, Break, Bedtime, DailyLimit, StorageError, Cooldown,
  ClockRequired, Busy
};
struct Overlay {
  OverlayKind kind = OverlayKind::Entry;
  const char* code = nullptr;              // Six-digit, temporary enrollment PoP.
  uint8_t entered = 0, cursor = 0, digit = 0;
  bool revealDigit = false;
  bool error = false;
  uint32_t remainingSeconds = 0;
  uint16_t minutes = 0;
  const uint8_t* nameBitmap = nullptr;      // Optional RAM bitmap: 128x16, 256 B.
};

namespace kids_display {
using vimo_kids_assets::Bitmap;
using vimo_kids_assets::UiText;

inline const Bitmap& asset(TextId id, bool arabic) {
  unsigned index = static_cast<unsigned>(id);
  if (index >= static_cast<unsigned>(TextId::Count)) index = 0;
  return vimo_kids_assets::texts[arabic ? 0 : 1][index];
}
inline const Bitmap& asset(UiText id, bool arabic) {
  return vimo_kids_assets::overlays[arabic ? 0 : 1][static_cast<unsigned>(id)];
}
inline void text(Adafruit_GFX& c, const Bitmap& b, int x, int y,
                 uint16_t ink=1) {
  c.drawBitmap(x,y,vimo_kids_assets::textData+b.offset,b.width,b.height,ink);
}
inline void centered(Adafruit_GFX& c, TextId id, bool ar, int y,
                     uint16_t ink=1) {
  const Bitmap& b=asset(id,ar);text(c,b,(128-b.width)/2,y,ink);
}
inline void centered(Adafruit_GFX& c, UiText id, bool ar, int y,
                     uint16_t ink=1) {
  const Bitmap& b=asset(id,ar);text(c,b,(128-b.width)/2,y,ink);
}
inline void number(Adafruit_GFX& c, uint32_t value, int x, int y,
                   uint8_t size=1, uint16_t ink=1) {
  char valueText[12];snprintf(valueText,sizeof(valueText),"%lu",static_cast<unsigned long>(value));
  c.setTextSize(size);c.setTextColor(ink);c.setCursor(x,y);c.print(valueText);
}
inline void icon(Adafruit_GFX& c, Icon id, int x, int y,uint16_t ink=1) {
  const unsigned n=static_cast<unsigned>(id);
  if(n>static_cast<unsigned>(Icon::Bow))return;
  c.drawBitmap(x,y,vimo_kids_assets::icons[n],16,16,ink);
}
inline void smallIcon(Adafruit_GFX& c, Icon id, int x, int y,uint16_t ink=1) {
  const unsigned n=static_cast<unsigned>(id);
  if(n>static_cast<unsigned>(Icon::Bow))return;
  const uint8_t* pixels=vimo_kids_assets::icons[n];
  for(uint8_t dy=0;dy<10;++dy)for(uint8_t dx=0;dx<10;++dx){
    const uint8_t sx=dx*16/10,sy=dy*16/10;
#ifdef ARDUINO
    const uint8_t bits=pgm_read_byte(pixels+sy*2+sx/8);
#else
    const uint8_t bits=pixels[sy*2+sx/8];
#endif
    if(bits&(128>>(sx%8)))c.drawPixel(x+dx,y+dy,ink);
  }
}
inline Icon optionIcon(TextId id) {
  switch(id){
    case TextId::Pet:return Icon::Pet;
    case TextId::Explorer:case TextId::Chapter1:return Icon::Map;
    case TextId::Simon:return Icon::Memory;
    case TextId::Mission:return Icon::Gift;
    case TextId::Progress:return Icon::Trophy;
    case TextId::Parents:return Icon::Lock;
    case TextId::Feed:return Icon::Food;
    case TextId::Play:return Icon::Ball;
    case TextId::Rest:return Icon::Moon;
    case TextId::Teach:return Icon::Star;
    case TextId::TrickWave:return Icon::Wave;
    case TextId::TrickSpin:return Icon::Spin;
    case TextId::TrickBow:return Icon::Bow;
    case TextId::Chapter2:return Icon::Bridge;
    case TextId::Chapter3:return Icon::Leaf;
    case TextId::Chapter4:return Icon::Light;
    case TextId::Chapter5:return Icon::Book;
    case TextId::Chapter6:return Icon::Mountain;
    default:return Icon::Star;
  }
}
inline void frame(Adafruit_GFX& c) {
  c.fillScreen(0);c.setFont(nullptr);c.setTextWrap(false);c.setTextSize(1);c.setTextColor(1);
}
inline void title(Adafruit_GFX& c,TextId id,bool ar) {
  centered(c,id,ar,1);c.drawFastHLine(5,13,118,1);
}
inline void title(Adafruit_GFX& c,UiText id,bool ar) {
  centered(c,id,ar,1);c.drawFastHLine(5,13,118,1);
}
inline void hint(Adafruit_GFX& c,TextId id,bool ar) {
  if(id!=TextId::None){const Bitmap& b=asset(id,ar);centered(c,id,ar,64-b.height);}
}
inline void hint(Adafruit_GFX& c,UiText id,bool ar) {
  const Bitmap& b=asset(id,ar);centered(c,id,ar,64-b.height);
}
inline void pet(Adafruit_GFX& c,int x,int y,uint32_t now,bool asleep=false) {
  static const int8_t bob[8]={0,0,-1,-1,0,0,1,1};
  const uint32_t cycle=now%4800u;
  const uint8_t frame=asleep||cycle<110u?2:(cycle>3100u&&cycle<3600u?1:0);
  c.drawBitmap(x,y+(asleep?0:bob[(now/160u)%8]),vimo_kids_assets::petFrames[frame],32,26,1);
}
inline void explorer(Adafruit_GFX& c,int x,int y,uint32_t now) {
  // Fit between the body line and the footer; preserve the 1-bit source sprite.
  const uint8_t* pixels=vimo_kids_assets::explorerFrames[(now/350u)%2];
  for(uint8_t dy=0;dy<23;++dy)for(uint8_t dx=0;dx<20;++dx){
    const uint8_t sx=dx*24/20,sy=dy*28/23;
#ifdef ARDUINO
    const uint8_t bits=pgm_read_byte(pixels+sy*3+sx/8);
#else
    const uint8_t bits=pixels[sy*3+sx/8];
#endif
    if(bits&(128>>(sx%8)))c.drawPixel(x+dx,y+dy,1);
  }
}
inline void bar(Adafruit_GFX& c,uint16_t value,uint16_t maximum,int x,int y,int w) {
  c.drawRoundRect(x,y,w,5,2,1);
  if(!maximum)return;
  const uint16_t clipped=value>maximum?maximum:value;
  const int fill=static_cast<uint32_t>(w-4)*clipped/maximum;
  if(fill)c.fillRect(x+2,y+2,fill,1,1);
}
inline void menu(Adafruit_GFX& c,const View& v,bool ar) {
  const uint8_t count=v.count>kMaxOptions?kMaxOptions:v.count;
  if(!count)return;
  const uint8_t selected=v.selection<count?v.selection:0;
  uint8_t first=selected>1?selected-1:0;
  if(count>3&&first>count-3)first=count-3;
  for(uint8_t row=0;row<3&&first+row<count;++row){
    const uint8_t item=first+row;const int y=15+row*13;
    const bool chosen=item==selected;const uint16_t ink=chosen?0:1;
    if(chosen)c.fillRoundRect(3,y-1,119,13,3,1);
    smallIcon(c,optionIcon(v.options[item]),ar?109:7,y+1,ink);
    const Bitmap& label=asset(v.options[item],ar);
    text(c,label,ar?103-label.width:22,y+(11-label.height)/2,ink);
    if(v.lockedMask&(1u<<item))smallIcon(c,Icon::Lock,ar?7:109,y+1,ink);
  }
  if(count>3){c.drawFastVLine(125,15,37,1);c.fillRect(124,15+(selected*30)/(count-1),3,7,1);}
  hint(c,v.hint,ar);
}
inline void symbols(Adafruit_GFX& c,const View& v,bool ar) {
  // No decorative flashing: highlighting follows the game's exact cue state.
  for(uint8_t symbol=0;symbol<2;++symbol){
    const int x=symbol?75:23;const bool lit=v.flashSymbol==symbol;
    if(lit)c.fillRoundRect(x,29,30,22,5,1);else c.drawRoundRect(x,29,30,22,5,1);
    icon(c,symbol?Icon::Touch:Icon::Button,x+7,32,lit?0:1);
  }
  if(v.maxProgress){
    const uint8_t count=v.maxProgress>12?12:v.maxProgress;
    const int start=(128-count*6)/2;
    for(uint8_t i=0;i<count;++i){if(i<v.progress)c.fillCircle(start+i*6+2,52,1,1);else c.drawPixel(start+i*6+2,52,1);}
  }
  (void)ar;
}
inline void stats(Adafruit_GFX& c,const View& v,bool ar) {
  c.drawRoundRect(5,16,56,22,4,1);c.drawRoundRect(67,16,56,22,4,1);
  const Bitmap& level=asset(UiText::Level,ar);text(c,level,7,18);
  number(c,v.values[1],45,26);
  const Bitmap& xp=asset(UiText::XP,ar);text(c,xp,69,18);
  char value[8];snprintf(value,sizeof(value),"%u",v.values[0]);
  c.setCursor(119-int(strlen(value))*6,28);c.print(value);
  const Icon badges[5]={Icon::Pet,Icon::Memory,Icon::Map,Icon::Wave,Icon::Star};
  for(uint8_t i=0;i<5;++i){const int x=11+i*23;if(v.values[2]&(1u<<i)){c.fillRoundRect(x-2,40,14,13,3,1);smallIcon(c,badges[i],x,42,0);}else{c.drawRoundRect(x-2,40,14,13,3,1);c.drawPixel(x+4,46,1);}}
  hint(c,v.body==TextId::SecretHint?TextId::SecretHint:v.hint,ar);
}
inline void timer(Adafruit_GFX& c,uint32_t seconds,int y) {
  if(seconds>5999)seconds=5999;
  char value[8];snprintf(value,sizeof(value),"%02lu:%02lu",static_cast<unsigned long>(seconds/60),static_cast<unsigned long>(seconds%60));
  c.setTextSize(2);c.setCursor(35,y);c.print(value);c.setTextSize(1);
}
} // namespace kids_display

inline void drawKids(Adafruit_GFX& c,const View& v,bool arabic,uint32_t now) {
  using namespace kids_display;
  frame(c);title(c,v.title,arabic);
  if(v.count){menu(c,v,arabic);return;}
  if(v.game==Game::Progress && v.body!=TextId::SecretFound){stats(c,v,arabic);return;}
  const bool cue=v.phase==Phase::Watch||v.phase==Phase::Repeat||v.phase==Phase::Practice||v.flashSymbol!=kNoSymbol;
  const bool shipReady=v.body==TextId::StoryComplete && v.values[0]==6 && v.values[3]==6;
  const Bitmap& body=shipReady?asset(UiText::ShipReady,arabic):asset(v.body,arabic);
  if(cue){
    // A compact instruction leaves the two unambiguous physical symbols clear.
    if(body.height<=12)centered(c,v.body,arabic,16);
    else centered(c,UiText::RepeatSigns,arabic,16);
    symbols(c,v,arabic);hint(c,v.hint,arabic);return;
  }
  if(v.phase==Phase::Story||body.height>16){
    text(c,body,(128-body.width)/2,16+((v.maxProgress?30:36)-body.height)/2);
    if(v.maxProgress)bar(c,v.progress,v.maxProgress,18,49,92);
    hint(c,v.hint,arabic);return;
  }
  text(c,body,(128-body.width)/2,16);
  if(v.game==Game::Pet){
    pet(c,22,28,now,v.phase==Phase::Rest);
    if(v.phase==Phase::Rest){bar(c,v.progress,v.maxProgress,68,42,48);smallIcon(c,Icon::Moon,87,29);}
    else{
      const Icon kinds[3]={Icon::Food,Icon::Ball,Icon::Moon};
      for(uint8_t i=0;i<3;++i){smallIcon(c,kinds[i],70,29+i*9);bar(c,v.values[i],100,83,32+i*9,34);}
    }
  }else if(v.game==Game::Explorer){
    explorer(c,25,29,now);icon(c,v.icon,84,34);
    if(v.maxProgress)bar(c,v.progress,v.maxProgress,60,51,60);
  }else if(v.game==Game::Mission){
    icon(c,(v.flags&ViewCanClaim)?Icon::Star:Icon::Gift,55,31);
    bar(c,v.progress,v.maxProgress,18,50,92);
  }else{
    icon(c,(v.flags&ViewSuccess)?Icon::Star:v.icon,56,34);
    if(v.flags&ViewSuccess){c.drawPixel(44,32+(now/200u)%2,1);c.drawPixel(82,42-(now/200u)%2,1);}
  }
  hint(c,v.hint,arabic);
}

inline void drawOverlay(Adafruit_GFX& c,const Overlay& o,bool arabic,uint32_t now) {
  using namespace kids_display;
  frame(c);
  switch(o.kind){
    case OverlayKind::Entry:
      title(c,UiText::Welcome,arabic);
      if(o.nameBitmap){c.drawBitmap(0,18,o.nameBitmap,128,16,1);centered(c,UiText::EntryBody,arabic,40);}
      else{pet(c,48,18,now);hint(c,UiText::EntryBody,arabic);}break;
    case OverlayKind::Enroll:{
      title(c,UiText::ParentSetup,arabic);
      char code[7]={'-','-','-','-','-','-',0};
      if(o.code)for(uint8_t i=0;i<6&&o.code[i];++i)if(o.code[i]>='0'&&o.code[i]<='9')code[i]=o.code[i];
      c.setTextSize(2);c.setCursor(29,22);c.print(code);c.setTextSize(1);
      centered(c,UiText::OpenParentPage,arabic,41);hint(c,UiText::CodeTemporary,arabic);break;}
    case OverlayKind::Pin:
      title(c,o.error?UiText::PinIncorrect:UiText::ParentPin,arabic);
      for(uint8_t i=0;i<6;++i){
        const int x=7+i*19;c.drawRoundRect(x,23,17,22,3,1);
        if(i==o.cursor&&o.revealDigit)number(c,o.digit%10,x+6,30);
        else if(i<o.entered)c.fillCircle(x+8,34,2,1);
        if(i==o.cursor)c.fillRect(x+3,47,11,2,1);
      }
      hint(c,UiText::PinControls,arabic);break;
    case OverlayKind::Break:
      title(c,UiText::RestTime,arabic);icon(c,Icon::Moon,56,17);
      timer(c,o.remainingSeconds?o.remainingSeconds:uint32_t(o.minutes)*60,35);hint(c,UiText::RestBody,arabic);break;
    case OverlayKind::Bedtime:
      title(c,UiText::Bedtime,arabic);pet(c,48,21,now,true);smallIcon(c,Icon::Moon,94,20);hint(c,UiText::BedtimeBody,arabic);break;
    case OverlayKind::DailyLimit:
      title(c,UiText::DailyLimit,arabic);centered(c,UiText::DailyBody,arabic,18);
      if(asset(UiText::DailyBody,arabic).height<=16)icon(c,Icon::Trophy,56,36);
      else c.drawFastHLine(52,47,24,1);
      hint(c,UiText::Tomorrow,arabic);break;
    case OverlayKind::StorageError:
      title(c,UiText::HelpTitle,arabic);icon(c,Icon::Lock,56,15);
      centered(c,UiText::StorageBody,arabic,62-asset(UiText::StorageBody,arabic).height);break;
    case OverlayKind::Cooldown:
      title(c,UiText::WaitTitle,arabic);timer(c,o.remainingSeconds,25);hint(c,UiText::RetryLater,arabic);break;
    case OverlayKind::ClockRequired:
      title(c,UiText::ClockTitle,arabic);centered(c,UiText::ClockBody,arabic,20);hint(c,UiText::ClockHint,arabic);break;
    case OverlayKind::Busy:
      title(c,UiText::Processing,arabic);icon(c,Icon::Lock,56,22);
      for(uint8_t i=0;i<3;++i){const int x=52+i*12;if(i==(now/240u)%3)c.fillCircle(x,48,2,1);else c.drawCircle(x,48,2,1);}
      break;
  }
}
} // namespace vimo_kids
