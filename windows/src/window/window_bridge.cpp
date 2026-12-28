#include "window/window_bridge.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <windowsx.h>
#include <flutter/standard_method_codec.h>

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <string>
#include <variant>

#include "common/win32_utils.h"

#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

#ifndef DWMWA_WINDOW_CORNER_PREFERENCE
#define DWMWA_WINDOW_CORNER_PREFERENCE 33
#endif

#ifndef DWMWCP_ROUND
#define DWMWCP_ROUND 2
#endif

namespace libadwaitter {

namespace {

constexpr char kWindowChannelName[] = "libadwaitter/window";
constexpr UINT_PTR kSubWindowSubclassId = 0x4C414457u;
constexpr UINT_PTR kViewSubclassId = 0x4C415657u;
constexpr UINT_PTR kHoverMonitorTimerId = 0x4C41484Du;
constexpr UINT kHoverMonitorIntervalMs = 24;
constexpr UINT_PTR kWakeFrameTimerId = 0x4C415746u;
constexpr UINT kWakeFrameDelayMs = 120;
constexpr UINT_PTR kEnsureVisibleTimerId = 0x4C415654u;
constexpr UINT kEnsureVisibleDelayMs = 1500;
constexpr LONG kMinSavedWidth = 360;
constexpr LONG kMinSavedHeight = 294;

WindowBridge* g_active_bridge = nullptr;

struct PendingSubWindowCreate {
  HHOOK hook = nullptr;
  DWORD thread_id = 0;
  HWND parent_hwnd = nullptr;
  int32_t initial_position = 0;
  bool has_custom_pos = false;
  double custom_x = 0.0;
  double custom_y = 0.0;
  double requested_width = 0.0;
  double requested_height = 0.0;
  bool applied = false;
};

PendingSubWindowCreate g_pending_sub_window;

UINT GetShowMaximizedMessage() {
  static const UINT msg =
      ::RegisterWindowMessageW(L"Libadwaitter.ShowMaximized");
  return msg;
}

std::string InitialPositionNameFromCode(int32_t code) {
  switch (code) {
    case 1:
      return "centerOnScreen";
    case 2:
      return "systemDefault";
    case 3:
      return "custom";
    default:
      return "centerOnParent";
  }
}

bool ComputeSubWindowTargetCoords(HWND sub_hwnd,
                                  HWND parent_hwnd,
                                  const std::string& initial_position,
                                  bool has_custom_pos,
                                  double custom_x,
                                  double custom_y,
                                  LONG sub_w,
                                  LONG sub_h,
                                  LONG* out_x,
                                  LONG* out_y) {
  if (out_x == nullptr || out_y == nullptr ||
      initial_position == "systemDefault" || sub_w <= 0 || sub_h <= 0) {
    return false;
  }

  const bool has_valid_parent = parent_hwnd != nullptr &&
                                parent_hwnd != sub_hwnd &&
                                ::IsWindow(parent_hwnd) &&
                                !::IsIconic(parent_hwnd);

  HMONITOR monitor = nullptr;
  if (initial_position == "custom" && has_custom_pos) {
    const double scale =
        static_cast<double>(
            GetDpiForWindowSafe(has_valid_parent ? parent_hwnd : sub_hwnd)) /
        96.0;
    const LONG raw_x = static_cast<LONG>(std::lround(custom_x * scale));
    const LONG raw_y = static_cast<LONG>(std::lround(custom_y * scale));
    POINT pt{raw_x, raw_y};
    monitor = ::MonitorFromPoint(pt, MONITOR_DEFAULTTONEAREST);
  } else if (has_valid_parent) {
    monitor = ::MonitorFromWindow(parent_hwnd, MONITOR_DEFAULTTONEAREST);
  } else {
    monitor = ::MonitorFromWindow(sub_hwnd, MONITOR_DEFAULTTOPRIMARY);
  }

  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  const bool has_monitor =
      monitor != nullptr && ::GetMonitorInfoW(monitor, &mi) != FALSE;

  LONG target_x = 0;
  LONG target_y = 0;
  bool computed = false;

  if (initial_position == "custom" && has_custom_pos) {
    const double scale =
        static_cast<double>(
            GetDpiForWindowSafe(has_valid_parent ? parent_hwnd : sub_hwnd)) /
        96.0;
    target_x = static_cast<LONG>(std::lround(custom_x * scale));
    target_y = static_cast<LONG>(std::lround(custom_y * scale));
    computed = true;
  } else if (initial_position == "centerOnScreen") {
    if (has_monitor) {
      const LONG work_w = mi.rcWork.right - mi.rcWork.left;
      const LONG work_h = mi.rcWork.bottom - mi.rcWork.top;
      target_x = mi.rcWork.left + (work_w - sub_w) / 2;
      target_y = mi.rcWork.top + (work_h - sub_h) / 2;
      computed = true;
    }
  } else {
    // Default (`centerOnParent`): center over the parent window, falling back
    // to the active monitor work area when the parent is unavailable.
    RECT parent_rect{};
    if (has_valid_parent &&
        ::GetWindowRect(parent_hwnd, &parent_rect) != FALSE) {
      const LONG parent_w = parent_rect.right - parent_rect.left;
      const LONG parent_h = parent_rect.bottom - parent_rect.top;
      target_x = parent_rect.left + (parent_w - sub_w) / 2;
      target_y = parent_rect.top + (parent_h - sub_h) / 2;
      computed = true;
    } else if (has_monitor) {
      const LONG work_w = mi.rcWork.right - mi.rcWork.left;
      const LONG work_h = mi.rcWork.bottom - mi.rcWork.top;
      target_x = mi.rcWork.left + (work_w - sub_w) / 2;
      target_y = mi.rcWork.top + (work_h - sub_h) / 2;
      computed = true;
    }
  }

  if (!computed) {
    return false;
  }

  if (has_monitor) {
    const LONG max_x = mi.rcWork.right - sub_w;
    const LONG max_y = mi.rcWork.bottom - sub_h;
    if (target_x > max_x) target_x = max_x;
    if (target_y > max_y) target_y = max_y;
    if (target_x < mi.rcWork.left) target_x = mi.rcWork.left;
    if (target_y < mi.rcWork.top) target_y = mi.rcWork.top;
  }

  *out_x = target_x;
  *out_y = target_y;
  return true;
}

std::wstring BuildWindowStateRegistryPath() {
  wchar_t exe_path[MAX_PATH]{};
  const DWORD len = ::GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
  std::wstring full(exe_path, len);

  uint64_t hash = 14695981039346656037ULL;
  for (const wchar_t ch : full) {
    hash ^= static_cast<uint64_t>(ch);
    hash *= 1099511628211ULL;
  }

  const size_t slash = full.find_last_of(L"\\/");
  std::wstring stem = (slash != std::wstring::npos) ? full.substr(slash + 1)
                                                    : full;
  const size_t dot = stem.find_last_of(L'.');
  if (dot != std::wstring::npos && dot > 0) {
    stem = stem.substr(0, dot);
  }

  std::wstring sanitized;
  sanitized.reserve(stem.size());
  for (const wchar_t ch : stem) {
    if ((ch >= L'a' && ch <= L'z') || (ch >= L'A' && ch <= L'Z') ||
        (ch >= L'0' && ch <= L'9') || ch == L'-' || ch == L'_') {
      sanitized.push_back(ch);
    }
  }
  if (sanitized.empty()) {
    sanitized = L"App";
  }

  wchar_t hash_buf[17]{};
  std::swprintf(hash_buf, 17, L"%016llx", static_cast<unsigned long long>(hash));
  return L"Software\\Libadwaitter\\WindowState\\" + sanitized + L"_" +
         std::wstring(hash_buf);
}

bool ReadRegistryInt32(HKEY key, const wchar_t* name, LONG* out) {
  if (key == nullptr || name == nullptr || out == nullptr) {
    return false;
  }
  DWORD raw = 0;
  DWORD size = sizeof(raw);
  const LSTATUS status = ::RegQueryValueExW(
      key, name, nullptr, nullptr, reinterpret_cast<LPBYTE>(&raw), &size);
  if (status != ERROR_SUCCESS || size != sizeof(raw)) {
    return false;
  }
  *out = static_cast<LONG>(static_cast<int32_t>(raw));
  return true;
}

void WriteRegistryInt32(HKEY key, const wchar_t* name, LONG value) {
  if (key == nullptr || name == nullptr) {
    return;
  }
  const DWORD raw = static_cast<DWORD>(static_cast<int32_t>(value));
  ::RegSetValueExW(key, name, 0, REG_DWORD,
                   reinterpret_cast<const BYTE*>(&raw), sizeof(raw));
}

WPARAM ResolveResizeHitTest(const std::string& edge) {
  if (edge == "top") return HTTOP;
  if (edge == "bottom") return HTBOTTOM;
  if (edge == "left") return HTLEFT;
  if (edge == "right") return HTRIGHT;
  if (edge == "topLeft") return HTTOPLEFT;
  if (edge == "topRight") return HTTOPRIGHT;
  if (edge == "bottomLeft") return HTBOTTOMLEFT;
  return HTBOTTOMRIGHT;
}

void CopyWindowIconFromParent(HWND parent_hwnd, HWND sub_hwnd) {
  if (parent_hwnd == nullptr || sub_hwnd == nullptr ||
      !::IsWindow(parent_hwnd) || !::IsWindow(sub_hwnd)) {
    return;
  }

  auto big_icon = reinterpret_cast<HICON>(
      ::SendMessageW(parent_hwnd, WM_GETICON, ICON_BIG, 0));
  if (big_icon == nullptr) {
    big_icon =
        reinterpret_cast<HICON>(::GetClassLongPtrW(parent_hwnd, GCLP_HICON));
  }

  auto small_icon = reinterpret_cast<HICON>(
      ::SendMessageW(parent_hwnd, WM_GETICON, ICON_SMALL, 0));
  if (small_icon == nullptr) {
    small_icon = reinterpret_cast<HICON>(
        ::SendMessageW(parent_hwnd, WM_GETICON, ICON_SMALL2, 0));
  }
  if (small_icon == nullptr) {
    small_icon =
        reinterpret_cast<HICON>(::GetClassLongPtrW(parent_hwnd, GCLP_HICONSM));
  }
  if (small_icon == nullptr) {
    small_icon = big_icon;
  }

  if (big_icon != nullptr) {
    ::SendMessageW(sub_hwnd, WM_SETICON, ICON_BIG,
                   reinterpret_cast<LPARAM>(big_icon));
  }
  if (small_icon != nullptr) {
    ::SendMessageW(sub_hwnd, WM_SETICON, ICON_SMALL,
                   reinterpret_cast<LPARAM>(small_icon));
  }
}

}  // namespace

WindowBridge::WindowBridge(flutter::PluginRegistrarWindows* registrar)
    : registrar_(registrar) {
  if (registrar_ == nullptr) {
    return;
  }

  auto primary = std::make_unique<WindowEntry>();
  primary->bridge = this;
  primary->view_id = 0;
  if (registrar_->GetView() != nullptr) {
    primary->view_hwnd = registrar_->GetView()->GetNativeWindow();
  }
  windows_.emplace(0, std::move(primary));

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      registrar_->messenger(), kWindowChannelName,
      &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });

  window_proc_id_ = registrar_->RegisterTopLevelWindowProcDelegate(
      [this](HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
        WindowEntry* primary_entry = ResolveWindowEntry(0);
        if (primary_entry == nullptr) {
          return std::optional<LRESULT>{};
        }
        return HandleEntryWindowProc(*primary_entry, hwnd, message, wparam,
                                     lparam);
      });

  ResolveWindowEntry(0);
  g_active_bridge = this;
}

WindowBridge::~WindowBridge() {
  if (g_active_bridge == this) {
    EndSubWindowCreate();
    g_active_bridge = nullptr;
  }
  if (registrar_ != nullptr && window_proc_id_ != -1) {
    registrar_->UnregisterTopLevelWindowProcDelegate(window_proc_id_);
    window_proc_id_ = -1;
  }
  for (auto& pair : windows_) {
    WindowEntry* entry = pair.second.get();
    if (entry != nullptr) {
      StopHoverMonitorTimer(*entry);
      if (entry->view_subclass_attached && entry->view_hwnd != nullptr &&
          ::IsWindow(entry->view_hwnd)) {
        ::RemoveWindowSubclass(entry->view_hwnd, ViewSubclassProc,
                               kViewSubclassId);
        entry->view_subclass_attached = false;
      }
    }
    if (entry != nullptr && entry->hwnd != nullptr && ::IsWindow(entry->hwnd)) {
      if (entry->wake_frame_timer_active) {
        ::KillTimer(entry->hwnd, kWakeFrameTimerId);
        entry->wake_frame_timer_active = false;
      }
      if (entry->ensure_visible_timer_active) {
        ::KillTimer(entry->hwnd, kEnsureVisibleTimerId);
        entry->ensure_visible_timer_active = false;
      }
      if (entry->is_sub_window) {
        ::RemoveWindowSubclass(entry->hwnd, SubWindowSubclassProc,
                               kSubWindowSubclassId);
      }
    }
  }
  windows_.clear();
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }
}

// static
LRESULT CALLBACK WindowBridge::SubWindowSubclassProc(HWND hwnd,
                                                     UINT message,
                                                     WPARAM wparam,
                                                     LPARAM lparam,
                                                     UINT_PTR uIdSubclass,
                                                     DWORD_PTR dwRefData) {
  auto* entry = reinterpret_cast<WindowEntry*>(dwRefData);
  if (message == WM_NCDESTROY) {
    ::RemoveWindowSubclass(hwnd, SubWindowSubclassProc, uIdSubclass);
    if (entry != nullptr && entry->bridge != nullptr) {
      entry->bridge->DetachSubWindow(entry->view_id);
    }
    return ::DefSubclassProc(hwnd, message, wparam, lparam);
  }
  if (entry != nullptr && entry->bridge != nullptr) {
    const auto handled =
        entry->bridge->HandleEntryWindowProc(*entry, hwnd, message, wparam,
                                             lparam);
    if (handled.has_value()) {
      return *handled;
    }
  }
  return ::DefSubclassProc(hwnd, message, wparam, lparam);
}

void WindowBridge::DetachSubWindow(int64_t view_id) {
  if (view_id != 0) {
    const auto it = windows_.find(view_id);
    if (it != windows_.end() && it->second != nullptr) {
      StopHoverMonitorTimer(*it->second);
      if (it->second->view_subclass_attached &&
          it->second->view_hwnd != nullptr &&
          ::IsWindow(it->second->view_hwnd)) {
        ::RemoveWindowSubclass(it->second->view_hwnd, ViewSubclassProc,
                               kViewSubclassId);
        it->second->view_subclass_attached = false;
      }
    }
    windows_.erase(view_id);
  }
}

void WindowBridge::StopHoverMonitorTimer(WindowEntry& entry) {
  HWND timer_hwnd = (entry.hover_monitor_hwnd != nullptr &&
                     ::IsWindow(entry.hover_monitor_hwnd))
                        ? entry.hover_monitor_hwnd
                        : entry.view_hwnd;
  if (entry.hover_monitor_timer_active && timer_hwnd != nullptr &&
      ::IsWindow(timer_hwnd)) {
    ::KillTimer(timer_hwnd, kHoverMonitorTimerId);
  }
  entry.hover_monitor_timer_active = false;
  entry.hover_monitor_hwnd = nullptr;
}

HWND WindowBridge::ResolveViewHwnd(WindowEntry& entry) {
  if (entry.view_hwnd != nullptr && ::IsWindow(entry.view_hwnd)) {
    return entry.view_hwnd;
  }
  entry.view_hwnd = nullptr;
  if (entry.hwnd != nullptr && ::IsWindow(entry.hwnd)) {
    HWND child = ::GetWindow(entry.hwnd, GW_CHILD);
    if (child != nullptr && ::IsWindow(child)) {
      entry.view_hwnd = child;
      return entry.view_hwnd;
    }
    return entry.hwnd;
  }
  return nullptr;
}

void WindowBridge::UpdateMaximizeButtonHover(WindowEntry& entry) {
  HWND target = ResolveViewHwnd(entry);
  if (!IsSnapLayoutsFlyoutEnabled() || !entry.has_maximize_button_rect ||
      entry.is_fullscreen || target == nullptr || !::IsWindow(target)) {
    StopHoverMonitorTimer(entry);
    SetMaximizeButtonState(entry, false, false);
    return;
  }

  if (target != entry.hwnd) {
    EnsureViewSubclass(entry);
  }

  POINT cursor{};
  ::GetCursorPos(&cursor);
  ::ScreenToClient(target, &cursor);
  const bool hovering = ::PtInRect(&entry.maximize_button_rect, cursor) != FALSE;

  if (hovering && !entry.maximize_button_hovered) {
    SetMaximizeButtonState(entry, true, entry.maximize_button_pressed);
    if (!entry.hover_monitor_timer_active ||
        entry.hover_monitor_hwnd != target) {
      StopHoverMonitorTimer(entry);
      ::SetTimer(target, kHoverMonitorTimerId, kHoverMonitorIntervalMs,
                 nullptr);
      entry.hover_monitor_hwnd = target;
      entry.hover_monitor_timer_active = true;
    }
  } else if (!hovering &&
             (entry.maximize_button_hovered || entry.maximize_button_pressed)) {
    StopHoverMonitorTimer(entry);
    SetMaximizeButtonState(entry, false, false);
  }
}

// static
LRESULT CALLBACK WindowBridge::ViewSubclassProc(HWND hwnd,
                                                UINT message,
                                                WPARAM wparam,
                                                LPARAM lparam,
                                                UINT_PTR uIdSubclass,
                                                DWORD_PTR dwRefData) {
  auto* entry = reinterpret_cast<WindowEntry*>(dwRefData);
  if (message == WM_NCDESTROY) {
    ::RemoveWindowSubclass(hwnd, ViewSubclassProc, uIdSubclass);
    if (entry != nullptr) {
      entry->view_subclass_attached = false;
      if (entry->hover_monitor_hwnd == hwnd) {
        entry->hover_monitor_timer_active = false;
        entry->hover_monitor_hwnd = nullptr;
      }
    }
    return ::DefSubclassProc(hwnd, message, wparam, lparam);
  }
  if (entry != nullptr && entry->bridge != nullptr) {
    switch (message) {
      case WM_TIMER:
        if (wparam == kHoverMonitorTimerId) {
          entry->bridge->UpdateMaximizeButtonHover(*entry);
          return 0;
        }
        break;
      case WM_MOUSEMOVE:
      case WM_NCMOUSEMOVE:
        entry->bridge->UpdateMaximizeButtonHover(*entry);
        break;
      case WM_NCHITTEST:
        if (entry->bridge->IsPointInMaximizeButton(*entry, lparam)) {
          return HTMAXBUTTON;
        }
        break;
      case WM_NCLBUTTONDOWN:
        if (IsSnapLayoutsFlyoutEnabled() && wparam == HTMAXBUTTON &&
            entry->has_maximize_button_rect && !entry->is_fullscreen) {
          entry->bridge->SetMaximizeButtonState(*entry, true, true);
          return 0;
        }
        break;
      case WM_NCLBUTTONUP:
        if (IsSnapLayoutsFlyoutEnabled() && wparam == HTMAXBUTTON &&
            entry->has_maximize_button_rect && !entry->is_fullscreen) {
          const bool was_pressed = entry->maximize_button_pressed;
          entry->bridge->SetMaximizeButtonState(*entry, true, false);
          if (was_pressed && entry->hwnd != nullptr &&
              ::IsWindow(entry->hwnd)) {
            ::PostMessageW(
                entry->hwnd, WM_SYSCOMMAND,
                ::IsZoomed(entry->hwnd) ? SC_RESTORE : SC_MAXIMIZE, 0);
          }
          return 0;
        }
        break;
      default:
        break;
    }
  }
  return ::DefSubclassProc(hwnd, message, wparam, lparam);
}

void WindowBridge::EnsureViewSubclass(WindowEntry& entry) {
  HWND target = ResolveViewHwnd(entry);
  if (!IsSnapLayoutsFlyoutEnabled() || entry.view_subclass_attached ||
      target == nullptr || !::IsWindow(target) || target == entry.hwnd) {
    return;
  }
  if (::SetWindowSubclass(target, ViewSubclassProc, kViewSubclassId,
                          reinterpret_cast<DWORD_PTR>(&entry))) {
    entry.view_subclass_attached = true;
  }
}

bool WindowBridge::IsPointInMaximizeButton(const WindowEntry& entry,
                                           LPARAM screen_lparam) const {
  if (!IsSnapLayoutsFlyoutEnabled() || !entry.has_maximize_button_rect ||
      entry.is_fullscreen) {
    return false;
  }
  HWND target = (entry.view_hwnd != nullptr && ::IsWindow(entry.view_hwnd))
                    ? entry.view_hwnd
                    : entry.hwnd;
  if (target == nullptr || !::IsWindow(target)) {
    return false;
  }
  POINT pt{GET_X_LPARAM(screen_lparam), GET_Y_LPARAM(screen_lparam)};
  if (::ScreenToClient(target, &pt) == FALSE) {
    return false;
  }
  return ::PtInRect(&entry.maximize_button_rect, pt) != FALSE;
}

void WindowBridge::SetMaximizeButtonState(WindowEntry& entry,
                                          bool hovered,
                                          bool pressed) {
  if (entry.maximize_button_hovered == hovered &&
      entry.maximize_button_pressed == pressed) {
    return;
  }
  entry.maximize_button_hovered = hovered;
  entry.maximize_button_pressed = pressed;
  if (!channel_) {
    return;
  }
  flutter::EncodableMap args;
  args[flutter::EncodableValue("viewId")] =
      flutter::EncodableValue(entry.view_id);
  args[flutter::EncodableValue("isHovered")] =
      flutter::EncodableValue(hovered);
  args[flutter::EncodableValue("isPressed")] =
      flutter::EncodableValue(pressed);
  channel_->InvokeMethod("onMaximizeButtonStateChanged",
                         std::make_unique<flutter::EncodableValue>(args));
}

WindowBridge::WindowEntry* WindowBridge::ResolveWindowEntry(int64_t view_id) {
  const auto it = windows_.find(view_id);
  if (it == windows_.end()) {
    return nullptr;
  }
  WindowEntry* entry = it->second.get();
  if (entry == nullptr) {
    return nullptr;
  }
  if (!entry->is_sub_window &&
      (entry->hwnd == nullptr || !::IsWindow(entry->hwnd))) {
    entry->hwnd = GetTopLevelWindowForView(entry->view_hwnd);
  }
  if (entry->hwnd != nullptr && ::IsWindow(entry->hwnd)) {
    EnsureFramelessStyle(*entry);
  }
  return entry;
}

void WindowBridge::ApplyDwmAttributes(HWND hwnd) const {
  if (hwnd == nullptr || !::IsWindow(hwnd)) {
    return;
  }
  DWORD corner_preference = DWMWCP_ROUND;
  ::DwmSetWindowAttribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE,
                          &corner_preference, sizeof(corner_preference));

  BOOL dark_mode = IsSystemDarkTheme() ? TRUE : FALSE;
  if (FAILED(::DwmSetWindowAttribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE,
                                     &dark_mode, sizeof(dark_mode)))) {
    constexpr DWORD kDwmwaUseImmersiveDarkModeBefore20H1 = 19;
    ::DwmSetWindowAttribute(hwnd, kDwmwaUseImmersiveDarkModeBefore20H1,
                            &dark_mode, sizeof(dark_mode));
  }

  MARGINS margins = {0, 0, 0, 0};
  ::DwmExtendFrameIntoClientArea(hwnd, &margins);
}

// static
LRESULT CALLBACK WindowBridge::SubWindowCreateCbtProc(int code,
                                                      WPARAM wparam,
                                                      LPARAM lparam) {
  if (code == HCBT_CREATEWND && !g_pending_sub_window.applied &&
      lparam != 0 && ::GetCurrentThreadId() == g_pending_sub_window.thread_id) {
    auto* cbt = reinterpret_cast<CBT_CREATEWNDW*>(lparam);
    CREATESTRUCTW* lpcs = cbt != nullptr ? cbt->lpcs : nullptr;
    if (lpcs != nullptr && (lpcs->style & WS_CHILD) == 0 &&
        (lpcs->style & WS_POPUP) == 0 &&
        (lpcs->dwExStyle & WS_EX_TOOLWINDOW) == 0 &&
        lpcs->hwndParent == nullptr) {
      HWND candidate = reinterpret_cast<HWND>(wparam);
      const std::string initial_pos =
          InitialPositionNameFromCode(g_pending_sub_window.initial_position);
      if (initial_pos != "systemDefault") {
        LONG sub_w = lpcs->cx;
        LONG sub_h = lpcs->cy;
        const double scale =
            static_cast<double>(
                GetDpiForWindowSafe(g_pending_sub_window.parent_hwnd)) /
            96.0;
        if ((sub_w <= 0 || sub_w == CW_USEDEFAULT) &&
            g_pending_sub_window.requested_width > 0.0) {
          sub_w = static_cast<LONG>(
              std::lround(g_pending_sub_window.requested_width * scale));
        }
        if ((sub_h <= 0 || sub_h == CW_USEDEFAULT) &&
            g_pending_sub_window.requested_height > 0.0) {
          sub_h = static_cast<LONG>(
              std::lround(g_pending_sub_window.requested_height * scale));
        }
        LONG target_x = 0;
        LONG target_y = 0;
        if (ComputeSubWindowTargetCoords(
                candidate, g_pending_sub_window.parent_hwnd, initial_pos,
                g_pending_sub_window.has_custom_pos,
                g_pending_sub_window.custom_x, g_pending_sub_window.custom_y,
                sub_w, sub_h, &target_x, &target_y)) {
          lpcs->x = target_x;
          lpcs->y = target_y;
        }
      }
      g_pending_sub_window.applied = true;
    }
  }
  return ::CallNextHookEx(g_pending_sub_window.hook, code, wparam, lparam);
}

// static
void WindowBridge::BeginSubWindowCreate(int64_t parent_view_id,
                                        int32_t initial_position,
                                        bool has_custom_pos,
                                        double custom_x,
                                        double custom_y,
                                        double requested_width,
                                        double requested_height) {
  EndSubWindowCreate();
  if (initial_position == 2 /* systemDefault */) {
    return;
  }

  HWND parent_hwnd = nullptr;
  if (g_active_bridge != nullptr) {
    WindowEntry* parent_entry =
        g_active_bridge->ResolveWindowEntry(parent_view_id);
    if (parent_entry != nullptr && parent_entry->hwnd != nullptr &&
        ::IsWindow(parent_entry->hwnd)) {
      parent_hwnd = parent_entry->hwnd;
    }
  }

  g_pending_sub_window = PendingSubWindowCreate{};
  g_pending_sub_window.thread_id = ::GetCurrentThreadId();
  g_pending_sub_window.parent_hwnd = parent_hwnd;
  g_pending_sub_window.initial_position = initial_position;
  g_pending_sub_window.has_custom_pos = has_custom_pos;
  g_pending_sub_window.custom_x = custom_x;
  g_pending_sub_window.custom_y = custom_y;
  g_pending_sub_window.requested_width = requested_width;
  g_pending_sub_window.requested_height = requested_height;
  g_pending_sub_window.hook = ::SetWindowsHookExW(
      WH_CBT, SubWindowCreateCbtProc, nullptr, g_pending_sub_window.thread_id);
}

// static
void WindowBridge::EndSubWindowCreate() {
  if (g_pending_sub_window.hook != nullptr) {
    ::UnhookWindowsHookEx(g_pending_sub_window.hook);
  }
  g_pending_sub_window = PendingSubWindowCreate{};
}

void WindowBridge::EnsureFramelessStyle(WindowEntry& entry,
                                        bool apply_frame_pos) {
  if (entry.hwnd == nullptr || entry.frameless_applied ||
      !::IsWindow(entry.hwnd)) {
    return;
  }
  entry.frameless_applied = true;
  EnsureViewSubclass(entry);

  LONG target_x = 0;
  LONG target_y = 0;
  LONG target_w = 0;
  LONG target_h = 0;
  bool has_primary_rect = false;
  if (!entry.is_sub_window) {
    RestoreOrCenterPrimaryWindow(entry, /*defer_set_window_pos=*/true,
                                 &target_x, &target_y, &target_w, &target_h,
                                 &has_primary_rect);
  }
  ApplyDwmAttributes(entry.hwnd);
  if (apply_frame_pos) {
    if (has_primary_rect) {
      ::SetWindowPos(entry.hwnd, nullptr, target_x, target_y, target_w,
                     target_h, SWP_FRAMECHANGED | SWP_NOZORDER | SWP_NOACTIVATE);
    } else {
      ::SetWindowPos(entry.hwnd, nullptr, 0, 0, 0, 0,
                     SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER |
                         SWP_NOACTIVATE);
    }
  }
  if (!entry.is_sub_window && !::IsWindowVisible(entry.hwnd)) {
    if (!entry.wake_frame_timer_active) {
      ::SetTimer(entry.hwnd, kWakeFrameTimerId, kWakeFrameDelayMs, nullptr);
      entry.wake_frame_timer_active = true;
    }
    if (!entry.ensure_visible_timer_active) {
      ::SetTimer(entry.hwnd, kEnsureVisibleTimerId, kEnsureVisibleDelayMs,
                 nullptr);
      entry.ensure_visible_timer_active = true;
    }
  }
}

bool WindowBridge::ComputePrimaryWindowRect(HWND hwnd,
                                            LONG* out_x,
                                            LONG* out_y,
                                            LONG* out_w,
                                            LONG* out_h,
                                            bool* out_maximized) const {
  if (hwnd == nullptr || !::IsWindow(hwnd) || out_x == nullptr ||
      out_y == nullptr || out_w == nullptr || out_h == nullptr ||
      out_maximized == nullptr) {
    return false;
  }
  *out_maximized = false;

  const std::wstring reg_path = BuildWindowStateRegistryPath();
  HKEY key = nullptr;
  LONG saved_left = 0;
  LONG saved_top = 0;
  LONG saved_width = 0;
  LONG saved_height = 0;
  LONG saved_max = 0;
  bool has_saved = false;

  if (::RegOpenKeyExW(HKEY_CURRENT_USER, reg_path.c_str(), 0, KEY_READ, &key) ==
      ERROR_SUCCESS) {
    has_saved = ReadRegistryInt32(key, L"left", &saved_left) &&
                ReadRegistryInt32(key, L"top", &saved_top) &&
                ReadRegistryInt32(key, L"width", &saved_width) &&
                ReadRegistryInt32(key, L"height", &saved_height) &&
                saved_width >= kMinSavedWidth &&
                saved_height >= kMinSavedHeight;
    ReadRegistryInt32(key, L"maximized", &saved_max);
    ::RegCloseKey(key);
  }

  if (has_saved) {
    RECT saved_rc{saved_left, saved_top, saved_left + saved_width,
                  saved_top + saved_height};
    HMONITOR monitor = ::MonitorFromRect(&saved_rc, MONITOR_DEFAULTTONULL);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);

    LONG target_x = saved_left;
    LONG target_y = saved_top;
    LONG target_w = saved_width;
    LONG target_h = saved_height;

    if (monitor != nullptr && ::GetMonitorInfoW(monitor, &mi) != FALSE) {
      const LONG work_w = mi.rcWork.right - mi.rcWork.left;
      const LONG work_h = mi.rcWork.bottom - mi.rcWork.top;
      if (target_w > work_w) target_w = work_w;
      if (target_h > work_h) target_h = work_h;
      const LONG max_x = mi.rcWork.right - target_w;
      const LONG max_y = mi.rcWork.bottom - target_h;
      if (target_x > max_x) target_x = max_x;
      if (target_y > max_y) target_y = max_y;
      if (target_x < mi.rcWork.left) target_x = mi.rcWork.left;
      if (target_y < mi.rcWork.top) target_y = mi.rcWork.top;
    } else {
      HMONITOR primary = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTOPRIMARY);
      if (::GetMonitorInfoW(primary, &mi) != FALSE) {
        const LONG work_w = mi.rcWork.right - mi.rcWork.left;
        const LONG work_h = mi.rcWork.bottom - mi.rcWork.top;
        if (target_w > work_w) target_w = work_w;
        if (target_h > work_h) target_h = work_h;
        target_x = mi.rcWork.left + (work_w - target_w) / 2;
        target_y = mi.rcWork.top + (work_h - target_h) / 2;
      }
    }

    *out_x = target_x;
    *out_y = target_y;
    *out_w = target_w;
    *out_h = target_h;
    *out_maximized = (saved_max != 0);
    return true;
  }

  // First launch: center the initial window within the primary monitor work area.
  RECT cur_rc{};
  if (::GetWindowRect(hwnd, &cur_rc) == FALSE) {
    return false;
  }
  LONG w = cur_rc.right - cur_rc.left;
  LONG h = cur_rc.bottom - cur_rc.top;
  if (w < kMinSavedWidth) w = kMinSavedWidth;
  if (h < kMinSavedHeight) h = kMinSavedHeight;

  HMONITOR monitor = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTOPRIMARY);
  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  if (::GetMonitorInfoW(monitor, &mi) == FALSE) {
    return false;
  }

  const LONG work_w = mi.rcWork.right - mi.rcWork.left;
  const LONG work_h = mi.rcWork.bottom - mi.rcWork.top;
  if (w > work_w) w = work_w;
  if (h > work_h) h = work_h;
  *out_x = mi.rcWork.left + (work_w - w) / 2;
  *out_y = mi.rcWork.top + (work_h - h) / 2;
  *out_w = w;
  *out_h = h;
  return true;
}

void WindowBridge::RestoreOrCenterPrimaryWindow(WindowEntry& entry,
                                                bool defer_set_window_pos,
                                                LONG* out_x,
                                                LONG* out_y,
                                                LONG* out_w,
                                                LONG* out_h,
                                                bool* out_has_rect) {
  if (out_has_rect != nullptr) {
    *out_has_rect = false;
  }
  if (entry.is_sub_window || entry.initial_placement_applied ||
      entry.hwnd == nullptr || !::IsWindow(entry.hwnd)) {
    return;
  }
  entry.initial_placement_applied = true;

  LONG target_x = 0;
  LONG target_y = 0;
  LONG target_w = 0;
  LONG target_h = 0;
  bool saved_max = false;
  if (!ComputePrimaryWindowRect(entry.hwnd, &target_x, &target_y, &target_w,
                                &target_h, &saved_max)) {
    return;
  }

  entry.last_normal_rect =
      RECT{target_x, target_y, target_x + target_w, target_y + target_h};
  entry.has_normal_rect = true;
  if (saved_max) {
    entry.restore_maximized_on_show = true;
  }

  if (defer_set_window_pos) {
    if (out_x != nullptr) *out_x = target_x;
    if (out_y != nullptr) *out_y = target_y;
    if (out_w != nullptr) *out_w = target_w;
    if (out_h != nullptr) *out_h = target_h;
    if (out_has_rect != nullptr) *out_has_rect = true;
    return;
  }

  ::SetWindowPos(entry.hwnd, nullptr, target_x, target_y, target_w, target_h,
                 SWP_NOZORDER | SWP_NOACTIVATE);
}

void WindowBridge::UpdateNormalRect(WindowEntry& entry) {
  if (entry.is_sub_window || entry.is_fullscreen || entry.hwnd == nullptr ||
      !::IsWindow(entry.hwnd) || !::IsWindowVisible(entry.hwnd) ||
      ::IsIconic(entry.hwnd) || ::IsZoomed(entry.hwnd)) {
    return;
  }
  RECT rc{};
  if (::GetWindowRect(entry.hwnd, &rc) != FALSE &&
      (rc.right - rc.left) >= kMinSavedWidth &&
      (rc.bottom - rc.top) >= kMinSavedHeight) {
    entry.last_normal_rect = rc;
    entry.has_normal_rect = true;
  }
}

void WindowBridge::SavePrimaryWindowPlacement(const WindowEntry& entry) const {
  if (entry.is_sub_window || entry.hwnd == nullptr ||
      !::IsWindow(entry.hwnd)) {
    return;
  }

  RECT rc_to_save{};
  bool has_rect = false;
  if (!entry.is_fullscreen && !::IsIconic(entry.hwnd) &&
      !::IsZoomed(entry.hwnd) && ::IsWindowVisible(entry.hwnd) &&
      ::GetWindowRect(entry.hwnd, &rc_to_save) != FALSE) {
    has_rect = true;
  } else if (entry.has_normal_rect) {
    rc_to_save = entry.last_normal_rect;
    has_rect = true;
  } else {
    WINDOWPLACEMENT wp{};
    wp.length = sizeof(wp);
    if (::GetWindowPlacement(entry.hwnd, &wp) != FALSE) {
      rc_to_save = wp.rcNormalPosition;
      has_rect = true;
    }
  }

  if (!has_rect) {
    return;
  }
  const LONG width = rc_to_save.right - rc_to_save.left;
  const LONG height = rc_to_save.bottom - rc_to_save.top;
  if (width < kMinSavedWidth || height < kMinSavedHeight) {
    return;
  }

  const LONG maximized =
      (!entry.is_fullscreen && ::IsZoomed(entry.hwnd) != FALSE) ? 1 : 0;

  const std::wstring reg_path = BuildWindowStateRegistryPath();
  HKEY key = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, reg_path.c_str(), 0, nullptr,
                        REG_OPTION_NON_VOLATILE, KEY_WRITE, nullptr, &key,
                        nullptr) == ERROR_SUCCESS &&
      key != nullptr) {
    WriteRegistryInt32(key, L"left", rc_to_save.left);
    WriteRegistryInt32(key, L"top", rc_to_save.top);
    WriteRegistryInt32(key, L"width", width);
    WriteRegistryInt32(key, L"height", height);
    WriteRegistryInt32(key, L"maximized", maximized);
    ::RegCloseKey(key);
  }
}

bool WindowBridge::ComputeSubWindowPosition(HWND sub_hwnd,
                                            HWND parent_hwnd,
                                            const std::string& initial_position,
                                            bool has_custom_pos,
                                            double custom_x,
                                            double custom_y,
                                            LONG sub_w,
                                            LONG sub_h,
                                            LONG* out_x,
                                            LONG* out_y) const {
  return ComputeSubWindowTargetCoords(sub_hwnd, parent_hwnd, initial_position,
                                      has_custom_pos, custom_x, custom_y, sub_w,
                                      sub_h, out_x, out_y);
}

void WindowBridge::PositionSubWindow(HWND sub_hwnd,
                                     int64_t parent_view_id,
                                     const std::string& initial_position,
                                     bool has_custom_pos,
                                     double custom_x,
                                     double custom_y,
                                     bool include_frame_changed) {
  if (sub_hwnd == nullptr || !::IsWindow(sub_hwnd)) {
    return;
  }

  const UINT frame_flag = include_frame_changed ? SWP_FRAMECHANGED : 0u;
  if (initial_position == "systemDefault") {
    if (include_frame_changed) {
      ::SetWindowPos(sub_hwnd, nullptr, 0, 0, 0, 0,
                     frame_flag | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER |
                         SWP_NOACTIVATE);
    }
    return;
  }

  RECT sub_rect{};
  if (::GetWindowRect(sub_hwnd, &sub_rect) == FALSE) {
    if (include_frame_changed) {
      ::SetWindowPos(sub_hwnd, nullptr, 0, 0, 0, 0,
                     frame_flag | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER |
                         SWP_NOACTIVATE);
    }
    return;
  }
  const LONG sub_w = sub_rect.right - sub_rect.left;
  const LONG sub_h = sub_rect.bottom - sub_rect.top;
  WindowEntry* parent_entry = ResolveWindowEntry(parent_view_id);
  HWND parent_hwnd = parent_entry != nullptr ? parent_entry->hwnd : nullptr;

  LONG target_x = sub_rect.left;
  LONG target_y = sub_rect.top;
  if (!ComputeSubWindowPosition(sub_hwnd, parent_hwnd, initial_position,
                                has_custom_pos, custom_x, custom_y, sub_w,
                                sub_h, &target_x, &target_y)) {
    if (include_frame_changed) {
      ::SetWindowPos(sub_hwnd, nullptr, 0, 0, 0, 0,
                     frame_flag | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER |
                         SWP_NOACTIVATE);
    }
    return;
  }

  const bool already_at_target =
      sub_rect.left == target_x && sub_rect.top == target_y;
  if (already_at_target && !include_frame_changed) {
    return;
  }
  const UINT move_flag = already_at_target ? SWP_NOMOVE : 0u;
  ::SetWindowPos(sub_hwnd, nullptr, target_x, target_y, 0, 0,
                 frame_flag | move_flag | SWP_NOSIZE | SWP_NOZORDER |
                     SWP_NOACTIVATE);
}

void WindowBridge::SetFullscreen(WindowEntry& entry, bool fullscreen) {
  HWND hwnd = entry.hwnd;
  if (hwnd == nullptr || !::IsWindow(hwnd) ||
      entry.is_fullscreen == fullscreen) {
    return;
  }

  if (fullscreen) {
    entry.saved_style = ::GetWindowLongPtr(hwnd, GWL_STYLE);
    entry.saved_ex_style = ::GetWindowLongPtr(hwnd, GWL_EXSTYLE);
    entry.saved_placement.length = sizeof(WINDOWPLACEMENT);
    ::GetWindowPlacement(hwnd, &entry.saved_placement);

    HMONITOR monitor = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
    MONITORINFO monitor_info{};
    monitor_info.cbSize = sizeof(monitor_info);
    if (::GetMonitorInfo(monitor, &monitor_info)) {
      entry.is_fullscreen = true;
      ::SetWindowLongPtr(hwnd, GWL_STYLE,
                         entry.saved_style & ~(WS_CAPTION | WS_THICKFRAME));
      ::SetWindowLongPtr(
          hwnd, GWL_EXSTYLE,
          entry.saved_ex_style & ~(WS_EX_DLGMODALFRAME | WS_EX_WINDOWEDGE |
                                   WS_EX_CLIENTEDGE | WS_EX_STATICEDGE));
      const RECT& rc = monitor_info.rcMonitor;
      ::SetWindowPos(hwnd, HWND_TOP, rc.left, rc.top, rc.right - rc.left,
                     rc.bottom - rc.top,
                     SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
    }
  } else {
    entry.is_fullscreen = false;
    ::SetWindowLongPtr(hwnd, GWL_STYLE, entry.saved_style);
    ::SetWindowLongPtr(hwnd, GWL_EXSTYLE, entry.saved_ex_style);
    ::SetWindowPlacement(hwnd, &entry.saved_placement);
    ::SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER |
                       SWP_FRAMECHANGED);
    ApplyDwmAttributes(hwnd);
  }

  NotifyWindowStateChanged(entry, ::IsIconic(hwnd) != FALSE);
}

void WindowBridge::ReleasePointerForNativeDrag(
    const WindowEntry& entry) const {
  ::ReleaseCapture();
  HWND target_view = entry.view_hwnd;
  if ((target_view == nullptr || !::IsWindow(target_view)) &&
      entry.hwnd != nullptr && ::IsWindow(entry.hwnd)) {
    target_view = ::GetWindow(entry.hwnd, GW_CHILD);
  }
  if (target_view == nullptr || !::IsWindow(target_view)) {
    target_view = entry.hwnd;
  }
  if (target_view != nullptr && ::IsWindow(target_view)) {
    POINT cursor_pt{};
    if (::GetCursorPos(&cursor_pt)) {
      ::ScreenToClient(target_view, &cursor_pt);
    }
    ::SendMessage(target_view, WM_LBUTTONUP, 0,
                  MAKELPARAM(static_cast<int16_t>(cursor_pt.x),
                             static_cast<int16_t>(cursor_pt.y)));
  }
}

void WindowBridge::NotifyWindowStateChanged(WindowEntry& entry,
                                            bool is_hidden) {
  if (!channel_ || entry.hwnd == nullptr) {
    return;
  }
  const bool is_max =
      !entry.is_fullscreen && (::IsZoomed(entry.hwnd) != FALSE);
  if (entry.has_emitted_state && entry.last_maximized == is_max &&
      entry.last_fullscreen == entry.is_fullscreen &&
      entry.last_hidden == is_hidden) {
    return;
  }
  entry.has_emitted_state = true;
  entry.last_maximized = is_max;
  entry.last_fullscreen = entry.is_fullscreen;
  entry.last_hidden = is_hidden;

  flutter::EncodableMap args;
  args[flutter::EncodableValue("viewId")] =
      flutter::EncodableValue(entry.view_id);
  args[flutter::EncodableValue("isMaximized")] = flutter::EncodableValue(is_max);
  args[flutter::EncodableValue("isFullscreen")] =
      flutter::EncodableValue(entry.is_fullscreen);
  args[flutter::EncodableValue("isTiled")] = flutter::EncodableValue(false);
  args[flutter::EncodableValue("isHidden")] = flutter::EncodableValue(is_hidden);
  channel_->InvokeMethod("onWindowStateChanged",
                         std::make_unique<flutter::EncodableValue>(args));
}

void WindowBridge::NotifyWindowActiveChanged(WindowEntry& entry,
                                             bool is_active) {
  if (!channel_) {
    return;
  }
  if (entry.has_emitted_active && entry.last_active == is_active) {
    return;
  }
  entry.has_emitted_active = true;
  entry.last_active = is_active;

  flutter::EncodableMap args;
  args[flutter::EncodableValue("viewId")] =
      flutter::EncodableValue(entry.view_id);
  args[flutter::EncodableValue("isActive")] =
      flutter::EncodableValue(is_active);
  channel_->InvokeMethod("onWindowActiveChanged",
                         std::make_unique<flutter::EncodableValue>(args));
}

std::optional<LRESULT> WindowBridge::HandleEntryWindowProc(WindowEntry& entry,
                                                           HWND hwnd,
                                                           UINT message,
                                                           WPARAM wparam,
                                                           LPARAM lparam) {
  if (entry.hwnd == nullptr && hwnd != nullptr) {
    entry.hwnd = hwnd;
  }

  if (message != WM_NCCALCSIZE && message != WM_WINDOWPOSCHANGING &&
      message != WM_WINDOWPOSCHANGED && message != WM_DESTROY &&
      message != WM_NCDESTROY) {
    EnsureFramelessStyle(entry);
  }

  if (message == GetShowMaximizedMessage() && !entry.is_sub_window) {
    if (entry.wake_frame_timer_active) {
      ::KillTimer(hwnd, kWakeFrameTimerId);
      entry.wake_frame_timer_active = false;
    }
    if (entry.ensure_visible_timer_active) {
      ::KillTimer(hwnd, kEnsureVisibleTimerId);
      entry.ensure_visible_timer_active = false;
    }
    ::ShowWindow(hwnd, SW_SHOWMAXIMIZED);
    if (!entry.initial_show_focus_applied) {
      entry.initial_show_focus_applied = true;
      if (::GetForegroundWindow() != hwnd) {
        ::SetForegroundWindow(hwnd);
      }
      if (entry.view_hwnd != nullptr && ::IsWindow(entry.view_hwnd) &&
          ::GetForegroundWindow() == hwnd) {
        ::SetFocus(entry.view_hwnd);
      }
      const bool is_active =
          ::GetForegroundWindow() == hwnd || ::GetActiveWindow() == hwnd;
      NotifyWindowActiveChanged(entry, is_active);
    }
    return 0;
  }

  switch (message) {
    case WM_WINDOWPOSCHANGING: {
      if (!entry.is_sub_window) {
        auto* wp = reinterpret_cast<WINDOWPOS*>(lparam);
        if (wp != nullptr && (wp->flags & SWP_SHOWWINDOW) != 0 &&
            !::IsWindowVisible(hwnd)) {
          if (!entry.initial_placement_applied) {
            LONG target_x = 0;
            LONG target_y = 0;
            LONG target_w = 0;
            LONG target_h = 0;
            bool saved_max = false;
            if (ComputePrimaryWindowRect(hwnd, &target_x, &target_y, &target_w,
                                         &target_h, &saved_max)) {
              entry.initial_placement_applied = true;
              entry.last_normal_rect = RECT{target_x, target_y,
                                            target_x + target_w,
                                            target_y + target_h};
              entry.has_normal_rect = true;
              wp->x = target_x;
              wp->y = target_y;
              wp->cx = target_w;
              wp->cy = target_h;
              wp->flags &= ~(SWP_NOMOVE | SWP_NOSIZE);
              if (saved_max) {
                entry.restore_maximized_on_show = true;
              }
            }
          }
          if (entry.restore_maximized_on_show && !::IsZoomed(hwnd)) {
            // Suppress the initial unmaximized show so the window opens
            // directly maximized without a normal-rect flicker.
            entry.restore_maximized_on_show = false;
            wp->flags &= ~SWP_SHOWWINDOW;
            ::PostMessageW(hwnd, GetShowMaximizedMessage(), 0, 0);
          }
        }
      }
      break;
    }

    case WM_NCCALCSIZE: {
      if (wparam == TRUE) {
        auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
        const LONG original_top = params->rgrc[0].top;
        const LONG original_bottom = params->rgrc[0].bottom;
        const LRESULT def_result =
            entry.is_sub_window
                ? ::DefSubclassProc(hwnd, message, wparam, lparam)
                : ::DefWindowProc(hwnd, message, wparam, lparam);
        if (def_result != 0) {
          return def_result;
        }
        if (entry.is_fullscreen) {
          params->rgrc[0].top = original_top;
        } else if (::IsZoomed(hwnd)) {
          // Clamp the maximized client top against the monitor work area so the
          // header bar is never clipped off-screen and never pushed down into an
          // artificial top gap on widescreen / Surround / Eyefinity displays.
          MONITORINFO mi{};
          mi.cbSize = sizeof(mi);
          HMONITOR monitor =
              ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
          if (monitor != nullptr && ::GetMonitorInfoW(monitor, &mi) != FALSE) {
            params->rgrc[0].top = (original_top < mi.rcWork.top)
                                      ? mi.rcWork.top
                                      : original_top;
          } else {
            LONG frame_y = original_bottom - params->rgrc[0].bottom;
            if (frame_y <= 0) {
              frame_y = GetVerticalFrameThickness(hwnd);
            }
            params->rgrc[0].top = original_top + frame_y;
          }
        } else {
          params->rgrc[0].top =
              IsWindows11OrGreater() ? (original_top + 1) : original_top;
        }
        return 0;
      }
      break;
    }

    case WM_NCHITTEST: {
      if (entry.is_fullscreen) {
        return HTCLIENT;
      }
      if (IsPointInMaximizeButton(entry, lparam)) {
        return HTMAXBUTTON;
      }
      if (::IsZoomed(hwnd)) {
        return HTCLIENT;
      }
      LRESULT hit = entry.is_sub_window
                        ? ::DefSubclassProc(hwnd, message, wparam, lparam)
                        : ::DefWindowProc(hwnd, message, wparam, lparam);
      // Suppress hidden native Windows caption buttons and titlebar hit-test
      // regions so they never interact behind our custom Adwaita header.
      switch (hit) {
        case HTMINBUTTON:
        case HTMAXBUTTON:
        case HTCLOSE:
        case HTHELP:
        case HTSYSMENU:
        case HTCAPTION:
          hit = HTCLIENT;
          break;
        default:
          break;
      }
      if (hit == HTCLIENT) {
        RECT win_rc{};
        if (::GetWindowRect(hwnd, &win_rc) != FALSE) {
          const LONG border_y = GetVerticalFrameThickness(hwnd);
          const int cursor_x = GET_X_LPARAM(lparam);
          const int cursor_y = GET_Y_LPARAM(lparam);
          if (cursor_y >= win_rc.top && cursor_y < win_rc.top + border_y) {
            if (cursor_x < win_rc.left + border_y) {
              return HTTOPLEFT;
            }
            if (cursor_x >= win_rc.right - border_y) {
              return HTTOPRIGHT;
            }
            return HTTOP;
          }
        }
      }
      return hit;
    }

    case WM_MOUSEMOVE:
    case WM_NCMOUSEMOVE:
      UpdateMaximizeButtonHover(entry);
      break;

    case WM_NCLBUTTONDOWN:
      if (IsSnapLayoutsFlyoutEnabled() && wparam == HTMAXBUTTON &&
          entry.has_maximize_button_rect && !entry.is_fullscreen) {
        SetMaximizeButtonState(entry, true, true);
        return 0;
      }
      break;

    case WM_NCLBUTTONUP:
      if (IsSnapLayoutsFlyoutEnabled() && wparam == HTMAXBUTTON &&
          entry.has_maximize_button_rect && !entry.is_fullscreen) {
        const bool was_pressed = entry.maximize_button_pressed;
        SetMaximizeButtonState(entry, true, false);
        if (was_pressed) {
          ::PostMessageW(hwnd, WM_SYSCOMMAND,
                         ::IsZoomed(hwnd) ? SC_RESTORE : SC_MAXIMIZE, 0);
        }
        return 0;
      }
      break;

    case WM_DWMCOMPOSITIONCHANGED:
      ApplyDwmAttributes(hwnd);
      break;

    case WM_SETTINGCHANGE:
      if (entry.is_sub_window && lparam != 0 &&
          ::lstrcmpiW(reinterpret_cast<LPCWSTR>(lparam),
                      L"ImmersiveColorSet") == 0) {
        ApplyDwmAttributes(hwnd);
      }
      break;

    case WM_ERASEBKGND: {
      RECT rc{};
      if (::GetClientRect(hwnd, &rc) != FALSE) {
        const COLORREF bg = IsSystemDarkTheme() ? RGB(0x22, 0x22, 0x26)
                                                : RGB(0xFA, 0xFA, 0xFA);
        HBRUSH brush = ::CreateSolidBrush(bg);
        if (brush != nullptr) {
          ::FillRect(reinterpret_cast<HDC>(wparam), &rc, brush);
          ::DeleteObject(brush);
        }
      }
      return 1;
    }

    case WM_SHOWWINDOW:
      if (wparam == TRUE && !entry.is_sub_window) {
        RestoreOrCenterPrimaryWindow(entry);
        if (!entry.restore_maximized_on_show) {
          if (entry.wake_frame_timer_active) {
            ::KillTimer(hwnd, kWakeFrameTimerId);
            entry.wake_frame_timer_active = false;
          }
          if (entry.ensure_visible_timer_active) {
            ::KillTimer(hwnd, kEnsureVisibleTimerId);
            entry.ensure_visible_timer_active = false;
          }
          if (!entry.initial_show_focus_applied) {
            entry.initial_show_focus_applied = true;
            if (::GetForegroundWindow() != hwnd) {
              ::SetForegroundWindow(hwnd);
            }
            if (entry.view_hwnd != nullptr && ::IsWindow(entry.view_hwnd) &&
                ::GetForegroundWindow() == hwnd) {
              ::SetFocus(entry.view_hwnd);
            }
            const bool is_active =
                ::GetForegroundWindow() == hwnd || ::GetActiveWindow() == hwnd;
            NotifyWindowActiveChanged(entry, is_active);
          }
        }
      }
      break;

    case WM_TIMER:
      if (wparam == kHoverMonitorTimerId) {
        UpdateMaximizeButtonHover(entry);
        return 0;
      }
      if (wparam == kWakeFrameTimerId && !entry.is_sub_window) {
        ::KillTimer(hwnd, kWakeFrameTimerId);
        entry.wake_frame_timer_active = false;
        if (!::IsWindowVisible(hwnd)) {
          if (entry.view_hwnd != nullptr && ::IsWindow(entry.view_hwnd)) {
            ::InvalidateRect(entry.view_hwnd, nullptr, FALSE);
            ::PostMessageW(entry.view_hwnd, WM_PAINT, 0, 0);
          }
        }
        return 0;
      }
      if (wparam == kEnsureVisibleTimerId && !entry.is_sub_window) {
        ::KillTimer(hwnd, kEnsureVisibleTimerId);
        entry.ensure_visible_timer_active = false;
        if (!::IsWindowVisible(hwnd)) {
          const int show_cmd =
              entry.restore_maximized_on_show ? SW_SHOWMAXIMIZED : SW_SHOWNORMAL;
          entry.restore_maximized_on_show = false;
          ::ShowWindow(hwnd, show_cmd);
          ::SetForegroundWindow(hwnd);
          ::UpdateWindow(hwnd);
        }
        return 0;
      }
      break;

    case WM_MOVE:
    case WM_EXITSIZEMOVE:
      UpdateNormalRect(entry);
      break;

    case WM_SIZE:
      if (wparam == SIZE_RESTORED) {
        UpdateNormalRect(entry);
      }
      if (wparam == SIZE_MINIMIZED) {
        StopHoverMonitorTimer(entry);
        SetMaximizeButtonState(entry, false, false);
      }
      NotifyWindowStateChanged(entry, wparam == SIZE_MINIMIZED);
      break;

    case WM_ACTIVATE:
      if (LOWORD(wparam) == WA_INACTIVE) {
        StopHoverMonitorTimer(entry);
        SetMaximizeButtonState(entry, false, false);
      }
      NotifyWindowActiveChanged(entry, LOWORD(wparam) != WA_INACTIVE);
      break;

    case WM_NCACTIVATE:
      if (!entry.is_fullscreen) {
        return 1;
      }
      break;

    case WM_CLOSE:
      if (!entry.is_sub_window) {
        SavePrimaryWindowPlacement(entry);
      }
      break;

    case WM_DESTROY:
      StopHoverMonitorTimer(entry);
      if (entry.wake_frame_timer_active && ::IsWindow(hwnd)) {
        ::KillTimer(hwnd, kWakeFrameTimerId);
        entry.wake_frame_timer_active = false;
      }
      if (entry.ensure_visible_timer_active && ::IsWindow(hwnd)) {
        ::KillTimer(hwnd, kEnsureVisibleTimerId);
        entry.ensure_visible_timer_active = false;
      }
      if (!entry.is_sub_window && hwnd == entry.hwnd) {
        SavePrimaryWindowPlacement(entry);
        entry.hwnd = nullptr;
      }
      break;

    default:
      break;
  }

  return std::nullopt;
}

void WindowBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "attachSubWindow") {
    int64_t raw_hwnd = 0;
    int64_t view_id = 0;
    if (TryGetInt64Arg(call.arguments(), "windowHandle", &raw_hwnd) &&
        TryGetInt64Arg(call.arguments(), "viewId", &view_id) &&
        raw_hwnd != 0 && view_id > 0) {
      HWND sub_hwnd =
          reinterpret_cast<HWND>(static_cast<uintptr_t>(raw_hwnd));
      const DWORD current_tid = ::GetCurrentThreadId();
      const auto primary_it = windows_.find(0);
      const bool is_primary_hwnd = primary_it != windows_.end() &&
                                   primary_it->second != nullptr &&
                                   primary_it->second->hwnd == sub_hwnd;
      if (::IsWindow(sub_hwnd) && !is_primary_hwnd &&
          ::GetWindowThreadProcessId(sub_hwnd, nullptr) == current_tid) {
        int64_t raw_view = 0;
        HWND sub_view = nullptr;
        if (TryGetInt64Arg(call.arguments(), "viewHandle", &raw_view) &&
            raw_view != 0) {
          HWND candidate_view =
              reinterpret_cast<HWND>(static_cast<uintptr_t>(raw_view));
          if (::IsWindow(candidate_view) &&
              ::GetWindowThreadProcessId(candidate_view, nullptr) ==
                  current_tid) {
            sub_view = candidate_view;
          }
        }
        if (sub_view == nullptr) {
          HWND child = ::GetWindow(sub_hwnd, GW_CHILD);
          if (child != nullptr && ::IsWindow(child)) {
            sub_view = child;
          }
        }

        // Remove any prior subwindow entry bound to the same viewId or HWND so
        // two entries never own or subclass the same native window.
        for (auto it = windows_.begin(); it != windows_.end();) {
          if (it->first != 0 && it->second != nullptr &&
              (it->first == view_id || it->second->hwnd == sub_hwnd)) {
            StopHoverMonitorTimer(*it->second);
            if (it->second->view_subclass_attached &&
                it->second->view_hwnd != nullptr &&
                ::IsWindow(it->second->view_hwnd)) {
              ::RemoveWindowSubclass(it->second->view_hwnd, ViewSubclassProc,
                                     kViewSubclassId);
              it->second->view_subclass_attached = false;
            }
            if (it->second->hwnd != nullptr && ::IsWindow(it->second->hwnd)) {
              ::RemoveWindowSubclass(it->second->hwnd, SubWindowSubclassProc,
                                     kSubWindowSubclassId);
            }
            it = windows_.erase(it);
          } else {
            ++it;
          }
        }

        auto entry = std::make_unique<WindowEntry>();
        entry->bridge = this;
        entry->view_id = view_id;
        entry->hwnd = sub_hwnd;
        entry->view_hwnd = sub_view;
        entry->is_sub_window = true;
        WindowEntry* entry_ptr = entry.get();
        windows_[view_id] = std::move(entry);

        const bool subclassed = ::SetWindowSubclass(
            sub_hwnd, SubWindowSubclassProc, kSubWindowSubclassId,
            reinterpret_cast<DWORD_PTR>(entry_ptr));
        if (subclassed) {
          EnsureFramelessStyle(*entry_ptr, /*apply_frame_pos=*/false);
        }

        int64_t parent_view_id = 0;
        TryGetInt64Arg(call.arguments(), "parentViewId", &parent_view_id);
        std::string initial_position = "centerOnParent";
        TryGetStringArg(call.arguments(), "initialPosition", &initial_position);
        double pos_x = 0.0;
        double pos_y = 0.0;
        const bool has_custom_pos =
            TryGetDoubleArg(call.arguments(), "positionX", &pos_x) &&
            TryGetDoubleArg(call.arguments(), "positionY", &pos_y);
        PositionSubWindow(sub_hwnd, parent_view_id, initial_position,
                          has_custom_pos, pos_x, pos_y,
                          /*include_frame_changed=*/subclassed);

        WindowEntry* parent_entry = ResolveWindowEntry(parent_view_id);
        if (parent_entry != nullptr && parent_entry->hwnd != sub_hwnd) {
          CopyWindowIconFromParent(parent_entry->hwnd, sub_hwnd);
        }
      }
    }
    result->Success();
    return;
  }

  int64_t view_id = 0;
  TryGetInt64Arg(call.arguments(), "viewId", &view_id);
  WindowEntry* entry = ResolveWindowEntry(view_id);
  HWND hwnd = entry != nullptr ? entry->hwnd : nullptr;

  if (method == "close") {
    if (hwnd != nullptr) {
      ::PostMessage(hwnd, WM_CLOSE, 0, 0);
    }
    result->Success();
  } else if (method == "minimize") {
    if (hwnd != nullptr) {
      ::ShowWindow(hwnd, SW_MINIMIZE);
    }
    result->Success();
  } else if (method == "maximize") {
    if (entry != nullptr && hwnd != nullptr) {
      if (entry->is_fullscreen) {
        SetFullscreen(*entry, false);
      } else {
        ::ShowWindow(hwnd, ::IsZoomed(hwnd) ? SW_RESTORE : SW_MAXIMIZE);
      }
    }
    result->Success();
  } else if (method == "isMaximized") {
    const bool is_max = entry != nullptr && hwnd != nullptr &&
                        !entry->is_fullscreen && (::IsZoomed(hwnd) != FALSE);
    result->Success(flutter::EncodableValue(is_max));
  } else if (method == "setFullscreen") {
    bool fullscreen = false;
    TryGetBoolArg(call.arguments(), "fullscreen", &fullscreen);
    if (entry != nullptr && hwnd != nullptr) {
      SetFullscreen(*entry, fullscreen);
    }
    result->Success();
  } else if (method == "isFullscreen") {
    result->Success(
        flutter::EncodableValue(entry != nullptr && entry->is_fullscreen));
  } else if (method == "isTiled") {
    result->Success(flutter::EncodableValue(false));
  } else if (method == "isActive") {
    const bool active =
        hwnd != nullptr &&
        (::GetForegroundWindow() == hwnd || ::GetActiveWindow() == hwnd);
    result->Success(flutter::EncodableValue(active));
  } else if (method == "startDragging") {
    if (entry != nullptr) {
      ReleasePointerForNativeDrag(*entry);
    }
    result->Success();
    if (hwnd != nullptr) {
      POINT screen_pt{};
      ::GetCursorPos(&screen_pt);
      ::PostMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION,
                    MAKELPARAM(static_cast<int16_t>(screen_pt.x),
                               static_cast<int16_t>(screen_pt.y)));
    }
  } else if (method == "beginResizeDrag") {
    std::string edge = "bottomRight";
    if (!TryGetStringArg(call.arguments(), "edge", &edge) &&
        call.arguments() != nullptr) {
      if (const auto* raw_edge = std::get_if<std::string>(call.arguments())) {
        edge = *raw_edge;
      }
    }
    if (entry != nullptr) {
      ReleasePointerForNativeDrag(*entry);
    }
    result->Success();
    if (hwnd != nullptr) {
      POINT screen_pt{};
      ::GetCursorPos(&screen_pt);
      ::PostMessage(hwnd, WM_NCLBUTTONDOWN, ResolveResizeHitTest(edge),
                    MAKELPARAM(static_cast<int16_t>(screen_pt.x),
                               static_cast<int16_t>(screen_pt.y)));
    }
  } else if (method == "setShadowMargin") {
    result->Success();
  } else if (method == "getWindowHandles") {
    flutter::EncodableMap map;
    map[flutter::EncodableValue("windowHandle")] =
        flutter::EncodableValue(reinterpret_cast<int64_t>(hwnd));
    map[flutter::EncodableValue("viewHandle")] = flutter::EncodableValue(
        reinterpret_cast<int64_t>(entry != nullptr ? entry->view_hwnd : nullptr));
    map[flutter::EncodableValue("viewId")] = flutter::EncodableValue(view_id);
    result->Success(flutter::EncodableValue(map));
  } else if (method == "attachPopupWindow") {
    result->Success();
  } else if (method == "setMaximizeButtonRect") {
    if (entry != nullptr) {
      bool clear = false;
      TryGetBoolArg(call.arguments(), "clear", &clear);
      if (clear || !IsSnapLayoutsFlyoutEnabled()) {
        entry->has_maximize_button_rect = false;
        entry->maximize_button_rect = RECT{};
        StopHoverMonitorTimer(*entry);
        SetMaximizeButtonState(*entry, false, false);
      } else {
        double left = 0.0;
        double top = 0.0;
        double right = 0.0;
        double bottom = 0.0;
        if (TryGetDoubleArg(call.arguments(), "left", &left) &&
            TryGetDoubleArg(call.arguments(), "top", &top) &&
            TryGetDoubleArg(call.arguments(), "right", &right) &&
            TryGetDoubleArg(call.arguments(), "bottom", &bottom) &&
            right > left && bottom > top) {
          entry->maximize_button_rect = RECT{
              static_cast<LONG>(std::lround(left)),
              static_cast<LONG>(std::lround(top)),
              static_cast<LONG>(std::lround(right)),
              static_cast<LONG>(std::lround(bottom)),
          };
          entry->has_maximize_button_rect = true;
          EnsureViewSubclass(*entry);
        } else {
          entry->has_maximize_button_rect = false;
          entry->maximize_button_rect = RECT{};
          StopHoverMonitorTimer(*entry);
          SetMaximizeButtonState(*entry, false, false);
        }
      }
    }
    result->Success();
  } else {
    result->NotImplemented();
  }
}

}  // namespace libadwaitter
