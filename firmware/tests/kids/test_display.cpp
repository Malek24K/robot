#include <cassert>
#include <cstdio>
#include <cstring>
#include <string>
#include <Adafruit_GFX.h>
#include "../../VIMO_ESP32C3/kids/KidsDisplay.h"

// Audit the *actual* GFX drawing calls, not a mirror of the layout. Every pixel
// must fit the physical display; clipping is a failure, even if GFX hides it.
class AuditCanvas : public Adafruit_GFX {
 public:
  AuditCanvas():Adafruit_GFX(128,64){}
  uint8_t pixels[1024]={}; unsigned outside=0;
  void drawPixel(int16_t x,int16_t y,uint16_t ink) override {
    if(x<0||y<0||x>=128||y>=64){++outside;return;}
    const unsigned bit=y*128+x;
    if(ink)pixels[bit/8]|=128>>(bit%8);else pixels[bit/8]&=~(128>>(bit%8));
  }
  void reset(){memset(pixels,0,sizeof(pixels));outside=0;}
  void save(const std::string& file){FILE* f=fopen(file.c_str(),"wb");assert(f);fprintf(f,"P4\n128 64\n");fwrite(pixels,1,sizeof(pixels),f);fclose(f);}
};
using namespace vimo_kids;
static View base(){View v={};v.title=TextId::KidsHome;v.hint=TextId::TouchContinue;v.flashSymbol=kNoSymbol;return v;}
int main(int argc,char** argv){
  assert(argc==2);const std::string dir=argv[1];AuditCanvas c;unsigned checked=0;
  for(bool ar:{true,false}){
    const std::string language=ar?"ar":"en";
    for(unsigned t=0;t<static_cast<unsigned>(TextId::Count);++t){
      View v=base();v.body=static_cast<TextId>(t);v.phase=Phase::Story;
      c.reset();drawKids(c,v,ar,1100);assert(c.outside==0);++checked;
    }
    View v=base();v.count=6;v.options[0]=TextId::Pet;v.options[1]=TextId::Explorer;
    v.options[2]=TextId::Simon;v.options[3]=TextId::Mission;v.options[4]=TextId::Progress;v.options[5]=TextId::Parents;
    v.hint=TextId::ChooseTouch;
    for(unsigned selected=0;selected<6;++selected){v.selection=selected;c.reset();drawKids(c,v,ar,1600);assert(c.outside==0);++checked;}
    v.selection=1;c.reset();drawKids(c,v,ar,1600);c.save(dir+"/"+language+"_home.pbm");
    v.title=TextId::Explorer;v.options[0]=TextId::Chapter1;v.options[1]=TextId::Chapter2;v.options[2]=TextId::Chapter3;
    v.options[3]=TextId::Chapter4;v.options[4]=TextId::Chapter5;v.options[5]=TextId::Chapter6;v.lockedMask=60;
    for(unsigned selected=0;selected<6;++selected){v.selection=selected;c.reset();drawKids(c,v,ar,1600);assert(c.outside==0);++checked;}
    c.save(dir+"/"+language+"_chapters.pbm");
    v=base();v.game=Game::Pet;v.title=TextId::Pet;v.phase=Phase::Notice;v.body=TextId::PetHappy;
    v.values[0]=65;v.values[1]=90;v.values[2]=70;c.reset();drawKids(c,v,ar,1600);assert(c.outside==0);c.save(dir+"/"+language+"_pet.pbm");
    for(unsigned t=0;t<5000;t+=50){c.reset();drawKids(c,v,ar,t);assert(c.outside==0);++checked;}
    v=base();v.game=Game::Explorer;v.title=TextId::Chapter1;v.phase=Phase::Story;v.body=TextId::Story1;
    c.reset();drawKids(c,v,ar,1600);assert(c.outside==0);c.save(dir+"/"+language+"_story.pbm");
    v.phase=Phase::Result;v.body=TextId::StoryComplete;v.title=TextId::Chapter6;v.values[0]=6;v.values[3]=6;
    v.flags=ViewSuccess;c.reset();drawKids(c,v,ar,1600);assert(c.outside==0);++checked;c.save(dir+"/"+language+"_ship_ready.pbm");
    v=base();v.game=Game::Explorer;v.title=TextId::Chapter4;v.phase=Phase::Task;v.body=TextId::TaskPause;v.progress=4;v.maxProgress=8;v.hint=TextId::BackHold;
    c.reset();drawKids(c,v,ar,1600);assert(c.outside==0);c.save(dir+"/"+language+"_pause.pbm");
    v=base();v.game=Game::Simon;v.title=TextId::Simon;v.phase=Phase::Watch;v.body=TextId::SimonWatch;
    v.hint=TextId::BackHold;v.flashSymbol=1;v.progress=2;v.maxProgress=5;
    c.reset();drawKids(c,v,ar,1600);assert(c.outside==0);c.save(dir+"/"+language+"_simon.pbm");
    v=base();v.game=Game::Progress;v.title=TextId::Progress;v.body=TextId::SecretHint;v.hint=TextId::BackHold;
    v.values[0]=60000;v.values[1]=10;v.values[2]=31;c.reset();drawKids(c,v,ar,1600);assert(c.outside==0);c.save(dir+"/"+language+"_progress.pbm");
    v.body=TextId::SecretFound;v.flags=ViewSuccess;c.reset();drawKids(c,v,ar,1600);assert(c.outside==0);++checked;c.save(dir+"/"+language+"_secret.pbm");
    for(unsigned index=0;index<=static_cast<unsigned>(OverlayKind::Busy);++index){
      Overlay overlay;overlay.kind=static_cast<OverlayKind>(index);overlay.code="123456";overlay.entered=3;overlay.cursor=3;overlay.digit=7;
      overlay.revealDigit=true;overlay.remainingSeconds=119;c.reset();drawOverlay(c,overlay,ar,1200);
      if(c.outside)fprintf(stderr,"Overlay %u language=%s drew %u out-of-bounds pixels\n",index,language.c_str(),c.outside);
      assert(c.outside==0);++checked;
      char suffix[32];snprintf(suffix,sizeof(suffix),"_overlay_%u.pbm",index);c.save(dir+"/"+language+suffix);
    }
    uint8_t name[256];memset(name,255,sizeof(name));Overlay entry;entry.nameBitmap=name;
    c.reset();drawOverlay(c,entry,ar,1200);assert(c.outside==0);++checked;
  }
  printf("PASS: %u actual OLED renders; AR/EN text IDs, scrolling menus, 20fps motion, PIN and all overlays inside 128x64.\n",checked);
}
