#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <fstream>
#include <string>
#include <vector>
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include "kids/KidsSecurity.h"
using namespace vimo_kids;
static unsigned failures=0,checks=0;
static void check(bool value,const char* name){++checks;if(!value){++failures;fprintf(stderr,"FAIL: %s\n",name);}}
struct HmacContext{std::string password;unsigned calls=0,failAt=0;bool shapeOK=true;uint8_t salt[16]={};};
static bool hmac(const uint8_t* input,size_t size,uint8_t* output,void* pointer){
 HmacContext& context=*static_cast<HmacContext*>(pointer);++context.calls;
 if(context.calls==1){context.shapeOK=size==20&&memcmp(input,context.salt,16)==0&&input[16]==0&&input[17]==0&&input[18]==0&&input[19]==1;}
 else context.shapeOK=context.shapeOK&&size==32;
 if(context.failAt&&context.calls==context.failAt){memset(output,0xa5,32);return false;}
 unsigned length=0;return HMAC(EVP_sha256(),context.password.data(),int(context.password.size()),input,size,output,&length)!=nullptr&&length==32;
}
static std::vector<uint8_t> unhex(const std::string& text){std::vector<uint8_t> out;for(size_t n=0;n<text.size();n+=2){unsigned value=0;sscanf(text.substr(n,2).c_str(),"%2x",&value);out.push_back(uint8_t(value));}return out;}
static bool zeroResult(const PinDerivation& value){for(unsigned n=0;n<32;++n)if(value.result()[n])return false;return true;}
static void vectors(const char* file){
 std::ifstream input(file);check(bool(input),"independent vector file opens");std::string password,saltText,expectedText;unsigned iterations=0,cases=0;
 while(input>>password>>saltText>>iterations>>expectedText){
  auto salt=unhex(saltText),expected=unhex(expectedText);check(salt.size()==16&&expected.size()==32,"vector shape");if(salt.size()!=16||expected.size()!=32)continue;
  HmacContext context;context.password=password;memcpy(context.salt,salt.data(),16);
  PinDerivation job;check(job.begin(salt.data(),iterations,hmac,&context),"derivation begin");
  check(job.step(0)==PinDerivation::State::Working&&context.calls==0,"zero-work scheduler step yields");
  unsigned steps=0;
  while(job.state()==PinDerivation::State::Working){const unsigned before=context.calls;job.step();check(context.calls-before<=32,"default step bounded to 32 HMAC rounds");++steps;if(steps>iterations+1){check(false,"derivation termination");break;}}
  check(job.state()==PinDerivation::State::Done&&job.completed()==iterations,"exact PBKDF2 round count");
  check(context.calls==iterations&&context.shapeOK,"PBKDF2 first salt-block and repeated U shapes");
  check(memcmp(job.result(),expected.data(),32)==0,"PBKDF2 equals independent Python hashlib vector");
  uint8_t oracle[32];check(PKCS5_PBKDF2_HMAC(password.data(),int(password.size()),salt.data(),16,int(iterations),EVP_sha256(),32,oracle)==1,"OpenSSL reference succeeds");
  check(memcmp(job.result(),oracle,32)==0,"PBKDF2 equals OpenSSL high-level reference");
  const unsigned before=context.calls;check(job.step()==PinDerivation::State::Done&&context.calls==before,"done job does not hash again");
  job.clear();check(job.state()==PinDerivation::State::Idle&&job.completed()==0&&zeroResult(job),"clear wipes result and resets work state");check(job.step()==PinDerivation::State::Idle&&context.calls==before,"cancelled/idle job does no work");++cases;
 }
 check(cases>=8,"all boundary and long iteration vectors consumed");
}
static void schedulingAndFailure(){
 uint8_t salt[16]={};HmacContext context;context.password="123456";
 PinDerivation job;check(job.begin(salt,100,hmac,&context),"large requested step begin");job.step(255);
 check(context.calls<=32&&job.completed()<=32,"explicit oversized scheduler request still capped to 32 rounds");
 job.clear();context.calls=0;context.failAt=2;check(job.begin(salt,64,hmac,&context),"failure test begin");job.step(1);check(job.completed()==1&&!zeroResult(job),"first HMAC round produced transient data");
 check(job.step()==PinDerivation::State::Error,"callback failure enters Error");
 check(zeroResult(job),"callback failure wipes accumulated derived material");
 const unsigned calls=context.calls;check(job.step()==PinDerivation::State::Error&&context.calls==calls,"failed job does not retry cryptography");
 job.clear();check(zeroResult(job)&&job.completed()==0&&job.state()==PinDerivation::State::Idle,"failure can be explicitly cleared");
 context.calls=0;context.failAt=1;check(job.begin(salt,64,hmac,&context),"first-round failure begin");check(job.step()==PinDerivation::State::Error&&zeroResult(job),"first-round failure exposes no result");
 context.calls=0;context.failAt=0;check(job.begin(salt,2,hmac,&context),"derivation can restart after error");check(job.step()==PinDerivation::State::Done,"restarted derivation completes");
 check(!job.begin(salt,0,hmac,&context)&&job.state()==PinDerivation::State::Idle&&zeroResult(job),"zero iterations rejected and old result wiped");
 check(!job.begin(salt,1,nullptr,&context)&&job.state()==PinDerivation::State::Idle,"missing HMAC callback rejected");
}
int main(int argc,char** argv){if(argc!=2){fprintf(stderr,"Pass the generated PBKDF2 vector file.\n");return 2;}vectors(argv[1]);schedulingAndFailure();printf("Security: %u checks; %u failures. Test PINs are synthetic; no device credentials used.\n",checks,failures);return failures?1:0;}
