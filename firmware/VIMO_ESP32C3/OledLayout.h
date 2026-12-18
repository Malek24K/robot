#pragma once
#include <stdint.h>
#include <string.h>

namespace nuno_oled {
constexpr int Width=128,Height=64,StatusHeight=16,BodyTop=20,BodyHeight=42;
constexpr int BodyBytes=Width*BodyHeight/8;
static_assert(BodyTop>=StatusHeight+4 && BodyTop+BodyHeight<=Height-2,"OLED margins");

template<class Canvas> void status(Canvas& c,bool connected,bool unread,bool notice){
  // Compact 11x9 icon, entirely inside the physical yellow strip.
  c.drawLine(6,4,12,4,1);c.drawLine(4,6,6,4,1);c.drawLine(12,4,14,6,1);
  c.drawLine(7,7,11,7,1);c.drawPixel(6,8,1);c.drawPixel(12,8,1);
  c.fillRect(9,10,2,2,1);
  if(!connected)c.drawLine(5,3,13,12,1);
  if(unread){
    c.drawRect(108,3,16,10,1);
    c.drawLine(108,3,115,9,1);c.drawLine(123,3,116,9,1);
  }
  if(notice){
    c.fillRoundRect(60,5,8,7,3,1);c.drawFastHLine(58,12,12,1);
    c.drawFastHLine(63,14,2,1);c.drawPixel(64,3,1);
  }
}

// ASCII fallback for system notices and native API clients; browser messages
// use the phone's Unicode shaping and measured auto-fit text layout instead.
inline int wrapAscii(const char* text,int columns,char lines[8][121]){
  int row=0,len=0;lines[0][0]=0;
  for(const char* p=text;*p;){
    if(*p=='\r'){++p;continue;}
    if(*p=='\n'){
      if(++row>=8)return 99;
      len=0;lines[row][0]=0;++p;continue;
    }
    if(*p==' ' || *p=='\t'){++p;continue;}
    const char* word=p;int n=0;
    while(p[n] && p[n]!=' ' && p[n]!='\t' && p[n]!='\n' && p[n]!='\r')++n;
    if(n>columns)return 99;
    if(len && len+1+n>columns){if(++row>=8)return 99;len=0;lines[row][0]=0;}
    if(len)lines[row][len++]=' ';
    memcpy(lines[row]+len,word,n);len+=n;lines[row][len]=0;p+=n;
  }
  return row+1;
}
template<class Canvas> void textFit(Canvas& c,const char* text){
  char lines[8][121];int count=0,size=1;bool fits=false;
  for(int candidate=5;candidate>=1;--candidate){
    count=wrapAscii(text,(120+candidate)/(6*candidate),lines);
    if(count<8 && count*8*candidate+(count-1)*2<=38){size=candidate;fits=true;break;}
  }
  if(!fits){ // Defensive fallback, never draw outside the lower canvas.
    count=1;size=1;strcpy(lines[0],"MESSAGE TOO LONG");
  }
  const int height=count*8*size+(count-1)*2;
  int y=(BodyHeight-height)/2;
  c.setTextWrap(false);c.setTextSize(size);c.setTextColor(1);
  for(int i=0;i<count;++i){
    const int width=int(strlen(lines[i]))*6*size-(lines[i][0]?size:0);
    c.setCursor((Width-width)/2,y);c.print(lines[i]);y+=8*size+2;
  }
}

// Accept the earlier full-screen bitmap format without allowing it into status.
inline void legacyBitmapToBody(const uint8_t* source,uint8_t* dest){
  memset(dest,0,BodyBytes);
  for(int y=0;y<38;++y)for(int x=0;x<76;++x){
    const int sx=x*128/76,sy=y*64/38;
    const int p=sy*128+sx;
    if(source[p>>3] & (128>>(p&7))){
      const int q=(y+2)*128+(x+26);dest[q>>3]|=128>>(q&7);
    }
  }
}
}
