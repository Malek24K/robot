#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <vector>
#include "kids/KidsRecords.h"
using namespace vimo_kids;
static unsigned failures=0,checks=0;
static void check(bool value,const char* name){++checks;if(!value){++failures;fprintf(stderr,"FAIL: %s\n",name);}}
static void set16(std::vector<uint8_t>& b,size_t p,uint16_t value){b[p]=value&255;b[p+1]=value>>8;}
static void set32(std::vector<uint8_t>& b,size_t p,uint32_t value){for(unsigned i=0;i<4;++i)b[p+i]=uint8_t(value>>(8*i));}
static void renewCRC(std::vector<uint8_t>& b){set32(b,b.size()-4,crc32(b.data(),b.size()-4));}
static Settings sampleSettings(){Settings s=defaultSettings();strcpy(s.name,"Test Child");for(unsigned i=0;i<16;++i)s.salt[i]=i;for(unsigned i=0;i<32;++i)s.pinHash[i]=uint8_t(33+i);for(unsigned i=0;i<256;++i)s.nameBitmap[i]=uint8_t(i);return s;}
static void settingsRoundTrip(){
 Settings s=sampleSettings();std::vector<uint8_t> data(kSettingsBytes);check(encodeSettings(s,data.data(),data.size())==373,"settings wire size is exactly 373");
 Settings decoded={};check(decodeSettings(data.data(),data.size(),decoded),"settings round trip");
 check(strcmp(decoded.name,s.name)==0&&decoded.age==8&&decoded.dailyMinutes==180&&decoded.breakMinutes==40,"settings values retained");
 check(memcmp(decoded.salt,s.salt,16)==0&&memcmp(decoded.pinHash,s.pinHash,32)==0&&memcmp(decoded.nameBitmap,s.nameBitmap,256)==0,"settings full fixed arrays retained");
 std::vector<uint8_t> again(kSettingsBytes);check(encodeSettings(decoded,again.data(),again.size())==373&&again==data,"settings canonical serialization");
 for(size_t n=0;n<data.size();++n){Settings output=s;output.age=14;check(!decodeSettings(data.data(),n,output),"truncated settings rejected");check(output.age==14,"failed settings decode leaves output unchanged");}
 auto extra=data;extra.push_back(0);check(!decodeSettings(extra.data(),extra.size(),decoded),"extra settings byte rejected");
 for(size_t p=0;p<data.size();++p){auto changed=data;changed[p]^=0x80;check(!decodeSettings(changed.data(),changed.size(),decoded),"each single-byte settings corruption rejected");}
 std::vector<uint8_t> guarded(kSettingsBytes+2,0xa5);check(encodeSettings(s,guarded.data()+1,kSettingsBytes-1)==0,"short settings output capacity rejected");check(guarded.front()==0xa5&&guarded.back()==0xa5&&guarded[kSettingsBytes]==0xa5,"settings writer respects output capacity");
 struct Invalid8{size_t at;uint8_t value;};const Invalid8 invalid8[]={{4,0},{52,1},{53,0},{53,15},{54,2},{55,3},{64,2}};
 for(const auto& rule:invalid8){auto changed=data;changed[rule.at]=rule.value;renewCRC(changed);check(!decodeSettings(changed.data(),changed.size(),decoded),"CRC-valid invalid settings byte rejected");}
 struct Invalid16{size_t at;uint16_t value;};const Invalid16 invalid16[]={{56,14},{56,1441},{58,29},{58,46},{60,1440},{62,1440}};
 for(const auto& rule:invalid16){auto changed=data;set16(changed,rule.at,rule.value);renewCRC(changed);check(!decodeSettings(changed.data(),changed.size(),decoded),"CRC-valid invalid settings range rejected");}
 auto equal=data;set16(equal,60,600);set16(equal,62,600);renewCRC(equal);check(!decodeSettings(equal.data(),equal.size(),decoded),"enabled equal bedtime bounds rejected");equal[64]=0;renewCRC(equal);check(decodeSettings(equal.data(),equal.size(),decoded),"disabled bedtime need not have different bounds");
 s.age=1;s.dailyMinutes=15;s.breakMinutes=30;s.soundLevel=0;s.language=0;check(encodeSettings(s,data.data(),data.size())==373,"settings lower valid boundaries");s.age=14;s.dailyMinutes=1440;s.breakMinutes=45;s.soundLevel=2;s.language=1;check(encodeSettings(s,data.data(),data.size())==373,"settings upper valid boundaries");
}
static void progressRoundTrip(){
 Progress p=initialProgress();p.xp=345;p.petFood=100;p.storyChapter=4;p.simonBest=8;p.simonTarget=9;p.dailyDay=20000;p.lastRewardDay=19999;
 BudgetState budget={20000,10800,2400};std::vector<uint8_t> data(kProgressBytes);
 check(encodeProgress(p,budget,data.data(),data.size())==57,"progress wire size is exactly 57");
 Progress out={};BudgetState outBudget={};check(decodeProgress(data.data(),data.size(),out,outBudget),"progress round trip");
 check(out.xp==345&&out.storyChapter==4&&out.dailyDay==20000&&out.lastRewardDay==19999,"game fields retained");check(outBudget.day==20000&&outBudget.prepaidSeconds==10800&&outBudget.breakPrepaidSeconds==2400,"prepaid budget survives serialized reboot");
 std::vector<uint8_t> again(kProgressBytes);check(encodeProgress(out,outBudget,again.data(),again.size())==57&&again==data,"progress canonical serialization");
 for(size_t n=0;n<data.size();++n){out.xp=555;outBudget.day=20001;check(!decodeProgress(data.data(),n,out,outBudget),"truncated progress rejected");check(out.xp==555&&outBudget.day==20001,"failed progress decode leaves both outputs unchanged");}
 for(size_t i=0;i<data.size();++i){auto bad=data;bad[i]^=1;check(!decodeProgress(bad.data(),bad.size(),out,outBudget),"each single-byte progress corruption rejected");}
 auto extra=data;extra.push_back(0);check(!decodeProgress(extra.data(),extra.size(),out,outBudget),"extra progress byte rejected");
 std::vector<uint8_t> guarded(kProgressBytes+2,0xa5);check(encodeProgress(p,budget,guarded.data()+1,kProgressBytes-1)==0,"short progress capacity rejected");check(guarded.front()==0xa5&&guarded.back()==0xa5&&guarded[kProgressBytes]==0xa5,"progress writer respects output capacity");
 const size_t byteOffsets[]={16,17,18,19,20,21,22,23,24,25,26,27,28,30,31,32};
 const uint8_t badValues[]={101,101,101,4,0,8,4,4,4,7,13,1,3,2,3,2};
 for(unsigned i=0;i<sizeof(badValues);++i){auto bad=data;bad[byteOffsets[i]]=badValues[i];renewCRC(bad);check(!decodeProgress(bad.data(),bad.size(),out,outBudget),"CRC-valid bounded progress field rejected");}
 for(const uint16_t invalid: {uint16_t(0),uint16_t(2)}){auto bad=data;set16(bad,4,invalid);renewCRC(bad);check(!decodeProgress(bad.data(),bad.size(),out,outBudget),"wrong schema version rejected");}
 auto bad=data;set16(bad,6,60001);renewCRC(bad);check(!decodeProgress(bad.data(),bad.size(),out,outBudget),"XP upper bound enforced");
 for(size_t offset: {size_t(45),size_t(49)}){bad=data;set32(bad,offset,86401);renewCRC(bad);check(!decodeProgress(bad.data(),bad.size(),out,outBudget),"prepaid bounds enforced even with valid CRC");}
 for(int32_t day: {int32_t(-1),int32_t(19721),int32_t(47484)}){bad=data;set32(bad,41,uint32_t(day));renewCRC(bad);check(!decodeProgress(bad.data(),bad.size(),out,outBudget),"invalid persisted calendar day rejected");}
 BudgetState unknown=initialBudget();check(encodeProgress(initialProgress(),unknown,data.data(),data.size())==57,"first-boot unknown day accepted without inventing time");
}
int main(){check(crc32(reinterpret_cast<const uint8_t*>("123456789"),9)==0xcbf43926u,"CRC32 independent standard check vector");settingsRoundTrip();progressRoundTrip();printf("Records: %u checks; %u failures.\n",checks,failures);return failures?1:0;}
