#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "kids/KidsPolicy.h"
using namespace vimo_kids;
static unsigned failures=0, checks=0;
static void check(bool value,const char* name){++checks;if(!value){++failures;fprintf(stderr,"FAIL: %s\n",name);}}

static void fourHourBudget(){
  BudgetState stored=initialBudget();check(advanceDay(stored,20000),"first confirmed day");
  Lease lease; uint32_t now=0xffff0000u,last=now,played=0,breakRemaining=0;
  unsigned reservations=0,breaks=0;
  for(unsigned second=0;second<4*60*60;++second){
    now+=1000;const uint32_t dt=now-last;last=now;
    if(breakRemaining){--breakRemaining;if(!breakRemaining)stored.breakPrepaidSeconds=0;continue;}
    if(!lease.remainingMs()&&stored.breakPrepaidSeconds>=40*60){++breaks;breakRemaining=kBreakSeconds-1;lease.clear();continue;}
    if(!lease.remainingMs()){
      const uint32_t reserved=reserveLease(stored,180);
      // Simulated durable save occurs before the RAM lease is made usable.
      BudgetState persisted=stored; stored=persisted;
      if(reserved){++reservations;lease.grant(reserved);}
    }
    if(lease.remainingMs()){
      const uint32_t consumed=dt<lease.remainingMs()?dt:lease.remainingMs();
      lease.consume(dt);played+=consumed/1000;
    }
    check(played<=180*60,"simulated play never exceeds whole daily allowance");
  }
  check(played==180*60,"four-hour simulation grants exactly three hours play");
  check(stored.prepaidSeconds==180*60,"all minutes charged before granting");
  check(availableSeconds(stored,180)==0,"whole-day budget exhausted");
  check(reservations==180,"one 60-second reservation per charged minute");
  check(breaks==4,"two-minute breaks after each forty-minute block");
  check(now<0xffff0000u,"simulation crossed millis wrap");
}
static void restartAndRollback(){
  BudgetState persisted=initialBudget();advanceDay(persisted,20000);
  uint32_t actualPlay=0;unsigned boots=0;
  while(availableSeconds(persisted,180)){
    BudgetState runtime=persisted;const uint32_t reserve=reserveLease(runtime,180);
    persisted=runtime; // save-before-grant contract
    Lease lease;lease.grant(reserve);lease.consume(11000);actualPlay+=11;++boots;
    // Simulated power loss: unconsumed RAM lease disappears, NVS copy remains.
    Lease rebooted;check(rebooted.remainingMs()==0,"cold boot cannot restore unconsumed RAM lease");
    check(!advanceDay(persisted,20000),"replay same day cannot reset budget");
    check(!advanceDay(persisted,19999),"clock rollback cannot reset budget");
  }
  check(boots==180&&actualPlay==1980,"reboots forfeit unused time instead of refunding it");
  check(reserveLease(persisted,180)==0,"exhausted budget blocks reservation after reboot");
  const uint32_t oldBreak=persisted.breakPrepaidSeconds;
  check(advanceDay(persisted,20001),"later confirmed day may reset daily balance");
  check(persisted.prepaidSeconds==0,"later day restores configured allowance");
  check(persisted.breakPrepaidSeconds==oldBreak,"day change does not evade outstanding break");
  BudgetState nearEnd={20001,180*60-17,0};
  check(reserveLease(nearEnd,180)==17,"partial final lease never exceeds allowance");
  check(nearEnd.prepaidSeconds==10800,"partial final lease charged exactly");
  check(!advanceDay(nearEnd,-1),"invalid negative day rejected");
}
static void schedule(){
  check(bedtime(1320,1320,420),"bedtime includes 22:00 start");
  check(bedtime(1439,1320,420)&&bedtime(0,1320,420)&&bedtime(419,1320,420),"overnight bedtime spans midnight");
  check(!bedtime(420,1320,420)&&!bedtime(1319,1320,420),"bedtime excludes 07:00 end and daytime");
  check(bedtime(600,600,720)&&bedtime(719,600,720)&&!bedtime(720,600,720),"same-day half-open schedule");
  check(bedtime(0,600,600)&&bedtime(900,600,600),"equal bounds fail closed");
  check(validEpoch(1704067200LL)&&!validEpoch(1704067199LL),"clock minimum boundary");
  check(validEpoch(4102444799LL)&&!validEpoch(4102444800LL),"clock maximum boundary");
  check(localDay(1704067200LL,0)==19723&&localMinute(1704067200LL,0)==0,"UTC epoch day/minute");
  check(localDay(1704067200LL,-720)==19722&&localMinute(1704067200LL,-720)==720,"negative timezone previous day");
  check(localDay(1704067200LL,840)==19723&&localMinute(1704067200LL,840)==840,"positive timezone local minute");
}
static void pinThrottle(){
  PinThrottle throttle;uint32_t now=0xfffff000u;throttle.restore(0,now);
  for(unsigned n=0;n<5;++n){
    check(throttle.mayAttempt(now),"eligible spaced PIN attempt");throttle.beginAttempt(now);throttle.failed(now);
    check(!throttle.mayAttempt(now+999),"PIN attempts spaced by at least one second");
    now+=1000;
  }
  const uint32_t fifth=now-1000;
  check(throttle.failures()==5&&!throttle.mayAttempt(now),"fifth failure enters lockout");
  check(throttle.remainingSeconds(fifth)==300,"cooldown starts at five minutes");
  check(throttle.remainingSeconds(fifth+299999)==1,"cooldown rounds final millisecond up");
  check(throttle.cooldownExpired(fifth+300000),"cooldown expires across millis wrap");
  check(!throttle.mayAttempt(fifth+300000),"caller must persist reset before accepting another attempt");
  PinThrottle reboot;reboot.restore(throttle.failures(),25);
  check(reboot.remainingSeconds(25)==300&&!reboot.mayAttempt(25),"persisted failure count enforces full cooldown after reboot");
  reboot.restore(255,100);check(reboot.failures()==5,"stored failures clamp to safe threshold");
  check(reboot.cooldownExpired(300100),"restored cooldown eventually expires");
  reboot.clear();check(reboot.mayAttempt(300100)&&reboot.failures()==0,"cleared persisted throttle permits retry");
  PinThrottle spacing;spacing.restore(0,0xffffff00u);spacing.beginAttempt(0xffffff00u);
  check(!spacing.mayAttempt(uint32_t(0xffffff00u+999))&&spacing.mayAttempt(uint32_t(0xffffff00u+1000)),"attempt spacing handles millis rollover");
}
int main(){
 fourHourBudget();restartAndRollback();schedule();pinThrottle();
 Lease lease;lease.grant(60);lease.consume(59999);check(lease.remainingMs()==1,"lease subsecond accuracy");lease.consume(0xffffffffu);check(lease.remainingMs()==0,"large elapsed interval saturates");
 check(validPin("123456")&&!validPin("12345")&&!validPin("1234567")&&!validPin("12a456")&&!validPin(nullptr),"six-digit PIN input boundaries");
 uint8_t a[8]={1,2,3},b[8]={1,2,3};check(constantEqual(a,b,8),"equal fixed buffers");b[7]=1;check(!constantEqual(a,b,8),"last-byte difference rejected");wipe(a,sizeof(a));for(unsigned i=0;i<8;++i)check(a[i]==0,"explicit wipe zeros entire buffer");
 printf("Policy: %u checks; %u failures. Four hours are simulated, not hardware wall time.\n",checks,failures);return failures?1:0;
}
