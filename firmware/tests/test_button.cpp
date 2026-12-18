#include <cassert>
#include <cstdio>
#include <initializer_list>
#include "../VIMO_ESP32C3/ButtonControls.h"
#include "../VIMO_ESP32C3/Logic.h"
using nuno_button::Button;
using nuno_button::Event;
using nuno_button::Screens;
using nuno_button::View;

int main() {
  // All lengths near the threshold: exactly one action, including slow release
  // sampling. A 1999ms press stays short after the 30ms release debounce.
  for (uint32_t duration = 40; duration <= 2100; ++duration) {
    for (uint32_t origin : {uint32_t(100), uint32_t(0xFFFFFE00u)}) {
      Button b; b.reset(false, origin - 50);
      unsigned shorts = 0, longs = 0;
      for (uint32_t dt = 0; dt <= duration + 70; ++dt) {
        Event e = b.update(dt < duration, origin + dt);
        shorts += e == Event::ShortPress; longs += e == Event::LongPress;
      }
      assert(shorts == unsigned(duration < 2000));
      assert(longs == unsigned(duration >= 2000));
    }
  }
  // Contact bounce and glitches must not cause extra events.
  Button b; b.reset(false, 0);
  assert(b.update(true,100)==Event::None);
  assert(b.update(false,105)==Event::None);
  assert(b.update(true,110)==Event::None);
  assert(b.update(true,140)==Event::None);
  assert(b.update(false,300)==Event::None);
  assert(b.update(true,310)==Event::None);
  assert(b.update(false,315)==Event::None);
  assert(b.update(false,344)==Event::None);
  assert(b.update(false,345)==Event::ShortPress);
  assert(b.update(false,400)==Event::None);
  b.reset(false,0);
  b.update(true,100); b.update(false,110);
  assert(b.update(false,200)==Event::None);
  // If the loop missed the threshold, classify using the release edge.
  b.reset(false,0); b.update(true,100); b.update(true,130);
  assert(b.update(false,2200)==Event::None);
  assert(b.update(false,2230)==Event::LongPress);
  assert(b.update(false,3000)==Event::None);
  // The wake/boot press is consumed, even if held through a long setup.
  b.reset(true,0,true);
  assert(b.update(true,8000)==Event::None);
  b.update(false,8001);
  assert(b.update(false,8031)==Event::None);
  b.update(true,8100); b.update(true,8130); b.update(false,8200);
  assert(b.update(false,8230)==Event::ShortPress);


  for(bool active:{false,true})for(bool notice:{false,true}){
    Screens s;s.showFace();
    assert(s.current(active,notice)==View::Face);
    s.next(active,notice);assert(s.current(active,notice)==View::Focus);
    s.next(active,notice);assert(s.current(active,notice)==View::Inbox);
    s.next(active,notice);assert(s.current(active,notice)==View::Face);
    s.newNotice();if(notice)assert(s.current(active,notice)==View::Notice);
    s.showFace();assert(s.current(active,notice)==View::Face);
    s.showInbox();assert(s.current(active,notice)==View::Inbox);
  }
  Screens automatic;assert(automatic.current(true,false)==View::Focus);
  assert(automatic.current(false,false)==View::Face);
  nuno::FocusTimer focus;focus.start(60000,10000,1000);
  Screens pages;pages.showFocus();pages.showFace();
  assert(focus.active()&&!focus.paused&&focus.remaining(2000)==59000);
  assert(focus.tick(61000)==nuno::FocusDone);
  assert(focus.phase==nuno::Phase::Break);
  puts("PASS: 4,122 press timelines; bounce; boundary; held-wake consumption; rollover;");
  puts("      Face -> Focus -> Inbox -> Face even with empty inbox; focus independence.");
}
