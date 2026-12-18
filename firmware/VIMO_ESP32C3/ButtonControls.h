#pragma once
#include <stdint.h>

// Pure logic, shared by the firmware and host tests. Active-low wiring is
// converted to a bool by the sketch; no Arduino dependency in this file.
namespace nuno_button {
constexpr uint32_t DebounceMs = 30;
constexpr uint32_t HoldMs = 2000;
enum class Event : uint8_t { None, ShortPress, LongPress };

class Button {
 public:
  void reset(bool down, uint32_t now, bool consumeHeld = false) {
    raw_ = stable_ = down;
    rawSince_ = pressedSince_ = now;
    used_ = consumeHeld && down;
  }

  Event update(bool down, uint32_t now) {
    if (down != raw_) { raw_ = down; rawSince_ = now; }
    if (stable_ != raw_ && uint32_t(now - rawSince_) >= DebounceMs) {
      stable_ = raw_;
      if (stable_) {
        pressedSince_ = rawSince_;
        used_ = false;
      } else if (!used_) {
        used_ = true;
        // Use the first release edge, not the end of its debounce interval.
        return uint32_t(rawSince_ - pressedSince_) >= HoldMs
                   ? Event::LongPress : Event::ShortPress;
      }
    }
    if (stable_ && raw_ && !used_ &&
        uint32_t(now - pressedSince_) >= HoldMs) {
      used_ = true;
      return Event::LongPress;
    }
    return Event::None;
  }

  bool released(uint32_t now) const {
    return !stable_ && !raw_ && uint32_t(now - rawSince_) >= DebounceMs;
  }

 private:
  bool raw_ = false, stable_ = false, used_ = false;
  uint32_t rawSince_ = 0, pressedSince_ = 0;
};

enum class View : uint8_t { Face, Focus, Inbox, Notice };
class Screens {
 public:
  View current(bool focusActive, bool noticeActive) const {
    if(noticeActive && !hideNotice_)return View::Notice;
    return automatic_ ? (focusActive?View::Focus:View::Face) : base_;
  }
  void next(bool focusActive, bool noticeActive) {
    const View visible=current(focusActive,noticeActive);
    automatic_=false;hideNotice_=true;
    base_=visible==View::Face?View::Focus:
          visible==View::Focus?View::Inbox:View::Face;
  }
  void showFace(){base_=View::Face;automatic_=false;hideNotice_=true;}
  void showFocus(){base_=View::Focus;automatic_=false;hideNotice_=true;}
  void showInbox(){base_=View::Inbox;automatic_=false;hideNotice_=true;}
  void newNotice(){hideNotice_=false;}
 private:
  bool automatic_=true,hideNotice_=false;
  View base_=View::Face;
};
} // namespace nuno_button
