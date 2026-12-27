#include "emoji/emoji_bridge.h"

#include <commctrl.h>

#include <algorithm>
#include <cmath>
#include <string>
#include <utility>

#include "common/portal_result.h"
#include "common/win32_utils.h"

namespace libadwaitter {

namespace {

constexpr UINT_PTR kEmojiEditSubclassId = 0x4C41454Du;
constexpr UINT_PTR kCommitTimerId = 1;
constexpr UINT_PTR kOpenPanelTimerId = 2;
constexpr UINT kCommitDelayMs = 70;
constexpr UINT kOpenPanelDelayMs = 45;
constexpr ULONGLONG kKillFocusGraceMs = 350;

void TriggerWindowsEmojiPanel() {
  INPUT inputs[4]{};
  const WORD win_scan =
      static_cast<WORD>(::MapVirtualKeyW(VK_LWIN, MAPVK_VK_TO_VSC));
  const WORD dot_scan =
      static_cast<WORD>(::MapVirtualKeyW(VK_OEM_PERIOD, MAPVK_VK_TO_VSC));

  inputs[0].type = INPUT_KEYBOARD;
  inputs[0].ki.wVk = VK_LWIN;
  inputs[0].ki.wScan = win_scan;

  inputs[1].type = INPUT_KEYBOARD;
  inputs[1].ki.wVk = VK_OEM_PERIOD;
  inputs[1].ki.wScan = dot_scan;

  inputs[2].type = INPUT_KEYBOARD;
  inputs[2].ki.wVk = VK_OEM_PERIOD;
  inputs[2].ki.wScan = dot_scan;
  inputs[2].ki.dwFlags = KEYEVENTF_KEYUP;

  inputs[3].type = INPUT_KEYBOARD;
  inputs[3].ki.wVk = VK_LWIN;
  inputs[3].ki.wScan = win_scan;
  inputs[3].ki.dwFlags = KEYEVENTF_KEYUP;

  ::SendInput(4, inputs, sizeof(INPUT));
}

std::string ReadControlTextUtf8(HWND hwnd) {
  if (hwnd == nullptr || !::IsWindow(hwnd)) {
    return std::string();
  }
  const int len = ::GetWindowTextLengthW(hwnd);
  if (len <= 0) {
    return std::string();
  }
  std::wstring buf(static_cast<size_t>(len) + 1, L'\0');
  const int copied = ::GetWindowTextW(hwnd, &buf[0], len + 1);
  if (copied <= 0) {
    return std::string();
  }
  buf.resize(static_cast<size_t>(copied));
  return WideToUtf8(buf);
}

}  // namespace

EmojiBridge::~EmojiBridge() {
  Cancel();
}

void EmojiBridge::Cancel() {
  Finish("cancelled", nullptr);
}

void EmojiBridge::OnParentPointerDown() {
  if (panel_triggered_ && edit_hwnd_ != nullptr && ::IsWindow(edit_hwnd_) &&
      (::GetTickCount64() - started_tick_) > kKillFocusGraceMs &&
      ::GetWindowTextLengthW(edit_hwnd_) == 0) {
    Finish("cancelled", nullptr);
  }
}

void EmojiBridge::PickEmoji(
    HWND top_level_hwnd,
    HWND view_hwnd,
    double logical_x,
    double logical_y,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  Cancel();

  if (top_level_hwnd == nullptr || !::IsWindow(top_level_hwnd)) {
    const std::string err = "Top-level window handle unavailable.";
    result->Success(flutter::EncodableValue(
        BuildPortalResult("unsupported", nullptr, &err)));
    return;
  }

  top_level_hwnd_ = top_level_hwnd;
  view_hwnd_ = view_hwnd;

  HWND coord_hwnd = (view_hwnd_ != nullptr && ::IsWindow(view_hwnd_))
                        ? view_hwnd_
                        : top_level_hwnd_;
  const double scale =
      static_cast<double>(GetDpiForWindowSafe(coord_hwnd)) / 96.0;
  POINT pt{
      static_cast<LONG>(std::lround(logical_x * scale)),
      static_cast<LONG>(std::lround(logical_y * scale)),
  };
  if (coord_hwnd != top_level_hwnd_) {
    ::MapWindowPoints(coord_hwnd, top_level_hwnd_, &pt, 1);
  }

  RECT client_rc{};
  if (::GetClientRect(top_level_hwnd_, &client_rc)) {
    pt.x = std::clamp(pt.x, 0L, std::max(0L, client_rc.right - 2));
    pt.y = std::clamp(pt.y, 0L, std::max(0L, client_rc.bottom - 2));
  }

  HWND edit = ::CreateWindowExW(
      WS_EX_TRANSPARENT, L"EDIT", L"",
      WS_CHILD | WS_VISIBLE | ES_AUTOHSCROLL, pt.x, pt.y, 1, 1,
      top_level_hwnd_, nullptr, ::GetModuleHandleW(nullptr), nullptr);
  if (edit == nullptr) {
    const std::string err = "Failed to create emoji input host control.";
    result->Success(
        flutter::EncodableValue(BuildPortalResult("error", nullptr, &err)));
    return;
  }

  ::SetWindowPos(edit, HWND_BOTTOM, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);

  if (!::SetWindowSubclass(edit, EditSubclassProc, kEmojiEditSubclassId,
                           reinterpret_cast<DWORD_PTR>(this))) {
    ::DestroyWindow(edit);
    const std::string err = "Failed to subclass emoji input host control.";
    result->Success(
        flutter::EncodableValue(BuildPortalResult("error", nullptr, &err)));
    return;
  }

  edit_hwnd_ = edit;
  panel_triggered_ = false;
  started_tick_ = ::GetTickCount64();
  pending_result_ = std::move(result);

  ::SendMessageW(edit_hwnd_, EM_SETSEL, 0, 0);
  ::SetFocus(edit_hwnd_);
  ::SetCaretPos(0, 0);
  ::HideCaret(edit_hwnd_);
  ::NotifyWinEvent(EVENT_OBJECT_FOCUS, edit_hwnd_, OBJID_CLIENT, CHILDID_SELF);
  ::NotifyWinEvent(EVENT_OBJECT_LOCATIONCHANGE, edit_hwnd_, OBJID_CARET,
                   CHILDID_SELF);
  ::SetTimer(edit_hwnd_, kOpenPanelTimerId, kOpenPanelDelayMs, nullptr);
}

// static
LRESULT CALLBACK EmojiBridge::EditSubclassProc(HWND hwnd,
                                               UINT message,
                                               WPARAM wparam,
                                               LPARAM lparam,
                                               UINT_PTR subclass_id,
                                               DWORD_PTR ref_data) {
  auto* self = reinterpret_cast<EmojiBridge*>(ref_data);

  switch (message) {
    case WM_NCHITTEST:
      return HTTRANSPARENT;

    case WM_SETCURSOR:
      return FALSE;

    case WM_ERASEBKGND:
      return 1;

    case WM_PAINT: {
      PAINTSTRUCT ps{};
      ::BeginPaint(hwnd, &ps);
      ::EndPaint(hwnd, &ps);
      return 0;
    }

    case WM_SETFOCUS: {
      const LRESULT res = ::DefSubclassProc(hwnd, message, wparam, lparam);
      ::SetCaretPos(0, 0);
      ::HideCaret(hwnd);
      return res;
    }

    case WM_CHAR:
    case WM_UNICHAR:
    case EM_REPLACESEL:
    case WM_SETTEXT:
    case WM_PASTE: {
      const LRESULT res = ::DefSubclassProc(hwnd, message, wparam, lparam);
      ::HideCaret(hwnd);
      if (self != nullptr && self->edit_hwnd_ == hwnd &&
          ::GetWindowTextLengthW(hwnd) > 0) {
        ::SetTimer(hwnd, kCommitTimerId, kCommitDelayMs, nullptr);
      }
      return res;
    }

    case WM_TIMER:
      if (wparam == kOpenPanelTimerId) {
        ::KillTimer(hwnd, kOpenPanelTimerId);
        if (self != nullptr && self->edit_hwnd_ == hwnd &&
            !self->panel_triggered_) {
          self->panel_triggered_ = true;
          self->started_tick_ = ::GetTickCount64();
          ::SetFocus(hwnd);
          ::SetCaretPos(0, 0);
          ::HideCaret(hwnd);
          ::NotifyWinEvent(EVENT_OBJECT_LOCATIONCHANGE, hwnd, OBJID_CARET,
                           CHILDID_SELF);
          TriggerWindowsEmojiPanel();
        }
        return 0;
      }
      if (wparam == kCommitTimerId) {
        ::KillTimer(hwnd, kCommitTimerId);
        if (self != nullptr && self->edit_hwnd_ == hwnd) {
          const std::string emoji = ReadControlTextUtf8(hwnd);
          if (!emoji.empty()) {
            self->Finish("granted", &emoji);
          }
        }
        return 0;
      }
      break;

    case WM_KEYDOWN:
      if (wparam == VK_ESCAPE) {
        if (self != nullptr && self->edit_hwnd_ == hwnd) {
          self->Finish("cancelled", nullptr);
        }
        return 0;
      }
      break;

    case WM_KILLFOCUS:
      if (self != nullptr && self->panel_triggered_ &&
          self->edit_hwnd_ == hwnd &&
          (::GetTickCount64() - self->started_tick_) > kKillFocusGraceMs &&
          ::GetWindowTextLengthW(hwnd) == 0) {
        self->Finish("cancelled", nullptr, false);
        return 0;
      }
      break;

    case WM_NCDESTROY:
      ::RemoveWindowSubclass(hwnd, EditSubclassProc, subclass_id);
      if (self != nullptr && self->edit_hwnd_ == hwnd) {
        self->edit_hwnd_ = nullptr;
        self->Finish("cancelled", nullptr, false);
      }
      return ::DefSubclassProc(hwnd, message, wparam, lparam);

    default:
      break;
  }

  return ::DefSubclassProc(hwnd, message, wparam, lparam);
}

void EmojiBridge::Finish(const char* status,
                         const std::string* emoji,
                         bool restore_view_focus) {
  HWND hwnd = edit_hwnd_;
  edit_hwnd_ = nullptr;
  panel_triggered_ = false;
  auto result = std::move(pending_result_);
  HWND restore_focus =
      (restore_view_focus && view_hwnd_ != nullptr && ::IsWindow(view_hwnd_))
          ? view_hwnd_
          : nullptr;
  view_hwnd_ = nullptr;
  top_level_hwnd_ = nullptr;

  if (hwnd != nullptr && ::IsWindow(hwnd)) {
    ::KillTimer(hwnd, kOpenPanelTimerId);
    ::KillTimer(hwnd, kCommitTimerId);
    ::RemoveWindowSubclass(hwnd, EditSubclassProc, kEmojiEditSubclassId);
    if (restore_focus != nullptr) {
      ::SetFocus(restore_focus);
    }
    ::DestroyWindow(hwnd);
  }

  if (result) {
    if (emoji != nullptr && !emoji->empty()) {
      const flutter::EncodableValue val(*emoji);
      result->Success(flutter::EncodableValue(BuildPortalResult(status, &val)));
    } else {
      result->Success(flutter::EncodableValue(BuildPortalResult(status)));
    }
  }
}

}  // namespace libadwaitter
