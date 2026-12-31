#include "window/window_bridge.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <windowsx.h>
#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <limits>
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
constexpr wchar_t kSubWindowClassName[] = L"LibadwaitterSubWindowClass";
constexpr UINT kShowMaximizedMessage = WM_APP + 0x4160;
constexpr UINT_PTR kSubWindowSubclassId = 0x4C414457u;
constexpr UINT_PTR kPopupWindowSubclassId = 0x4C415057u;
constexpr UINT_PTR kViewSubclassId = 0x4C415657u;
constexpr UINT_PTR kHoverMonitorTimerId = 0x4C41484Du;
constexpr UINT kHoverMonitorIntervalMs = 24;
constexpr UINT_PTR kWakeFrameTimerId = 0x4C415746u;
constexpr UINT kWakeFrameDelayMs = 120;
constexpr UINT_PTR kEnsureVisibleTimerId = 0x4C415654u;
constexpr UINT kEnsureVisibleDelayMs = 1500;
constexpr LONG kMinSavedWidth = 360;
constexpr LONG kMinSavedHeight = 294;
constexpr LONG kMaxWindowCoord = 32767;

FlutterDesktopEngineRef g_windows_engine = nullptr;
bool g_sub_window_class_registered = false;

LONG SafeDoubleToLong(double value, LONG fallback, LONG min_val, LONG max_val) {
  if (!std::isfinite(value)) {
    return fallback;
  }
  const double clamped =
      (std::max)(static_cast<double>(min_val),
                 (std::min)(static_cast<double>(max_val), value));
  return static_cast<LONG>(std::lround(clamped));
}

std::wstring Utf8ToWideLocal(const std::string& utf8) {
  if (utf8.empty()) {
    return std::wstring();
  }
  const int needed = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (needed <= 0) {
    return std::wstring();
  }
  std::wstring out(static_cast<size_t>(needed), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        out.data(), needed);
  return out;
}

bool EnsureSubWindowClassRegistered() {
  if (g_sub_window_class_registered) {
    return true;
  }
  WNDCLASSEXW wc{};
  wc.cbSize = sizeof(wc);
  wc.style = CS_HREDRAW | CS_VREDRAW;
  wc.lpfnWndProc = ::DefWindowProcW;
  wc.hInstance = ::GetModuleHandleW(nullptr);
  wc.hCursor = ::LoadCursorW(nullptr, IDC_ARROW);
  wc.hbrBackground = nullptr;
  wc.lpszClassName = kSubWindowClassName;
  if (::RegisterClassExW(&wc) == 0 &&
      ::GetLastError() != ERROR_CLASS_ALREADY_EXISTS) {
    return false;
  }
  g_sub_window_class_registered = true;
  return true;
}

bool AnchorFactors(const std::string& anchor, double* out_x, double* out_y) {
  if (out_x == nullptr || out_y == nullptr) return false;
  if (anchor == "topLeft") {
    *out_x = 0.0;
    *out_y = 0.0;
  } else if (anchor == "top") {
    *out_x = 0.5;
    *out_y = 0.0;
  } else if (anchor == "topRight") {
    *out_x = 1.0;
    *out_y = 0.0;
  } else if (anchor == "left") {
    *out_x = 0.0;
    *out_y = 0.5;
  } else if (anchor == "center") {
    *out_x = 0.5;
    *out_y = 0.5;
  } else if (anchor == "right") {
    *out_x = 1.0;
    *out_y = 0.5;
  } else if (anchor == "bottomLeft") {
    *out_x = 0.0;
    *out_y = 1.0;
  } else if (anchor == "bottom") {
    *out_x = 0.5;
    *out_y = 1.0;
  } else if (anchor == "bottomRight") {
    *out_x = 1.0;
    *out_y = 1.0;
  } else {
    return false;
  }
  return true;
}

bool ComputeSubWindowTargetCoords(HWND reference_hwnd,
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
                                parent_hwnd != reference_hwnd &&
                                ::IsWindow(parent_hwnd) &&
                                !::IsIconic(parent_hwnd);

  const double scale =
      static_cast<double>(
          GetDpiForWindowSafe(has_valid_parent ? parent_hwnd : reference_hwnd)) /
      96.0;

  HMONITOR monitor = nullptr;
  if (initial_position == "custom" && has_custom_pos &&
      std::isfinite(custom_x) && std::isfinite(custom_y)) {
    const LONG raw_x =
        SafeDoubleToLong(custom_x * scale, 0, -kMaxWindowCoord, kMaxWindowCoord);
    const LONG raw_y =
        SafeDoubleToLong(custom_y * scale, 0, -kMaxWindowCoord, kMaxWindowCoord);
    POINT pt{raw_x, raw_y};
    monitor = ::MonitorFromPoint(pt, MONITOR_DEFAULTTONEAREST);
  } else if (has_valid_parent) {
    monitor = ::MonitorFromWindow(parent_hwnd, MONITOR_DEFAULTTONEAREST);
  } else if (reference_hwnd != nullptr && ::IsWindow(reference_hwnd)) {
    monitor = ::MonitorFromWindow(reference_hwnd, MONITOR_DEFAULTTOPRIMARY);
  } else {
    POINT origin{0, 0};
    monitor = ::MonitorFromPoint(origin, MONITOR_DEFAULTTOPRIMARY);
  }

  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  const bool has_monitor =
      monitor != nullptr && ::GetMonitorInfoW(monitor, &mi) != FALSE;

  LONG target_x = 0;
  LONG target_y = 0;
  bool computed = false;

  if (initial_position == "custom" && has_custom_pos &&
      std::isfinite(custom_x) && std::isfinite(custom_y)) {
    target_x =
        SafeDoubleToLong(custom_x * scale, 0, -kMaxWindowCoord, kMaxWindowCoord);
    target_y =
        SafeDoubleToLong(custom_y * scale, 0, -kMaxWindowCoord, kMaxWindowCoord);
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

// static
void WindowBridge::SetWindowsEngine(FlutterDesktopEngineRef engine) {
  g_windows_engine = engine;
}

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
}

WindowBridge::~WindowBridge() {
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
      if (entry->hwnd != nullptr && ::IsWindow(entry->hwnd)) {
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
      if (entry->view_controller != nullptr) {
        ::FlutterDesktopViewControllerDestroy(entry->view_controller);
        entry->view_controller = nullptr;
      }
    }
  }
  windows_.clear();
  for (auto& pair : popups_) {
    PopupEntry* entry = pair.second.get();
    if (entry != nullptr) {
      if (entry->hwnd != nullptr && ::IsWindow(entry->hwnd)) {
        ::RemoveWindowSubclass(entry->hwnd, PopupWindowSubclassProc,
                               kPopupWindowSubclassId);
      }
      if (entry->view_controller != nullptr) {
        ::FlutterDesktopViewControllerDestroy(entry->view_controller);
        entry->view_controller = nullptr;
      }
    }
  }
  popups_.clear();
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
      const int64_t vid = entry->view_id;
      WindowBridge* bridge = entry->bridge;
      bridge->NotifySubWindowDestroyed(vid);
      bridge->DetachSubWindow(vid);
    }
    return ::DefSubclassProc(hwnd, message, wparam, lparam);
  }
  if (entry != nullptr && entry->view_controller != nullptr) {
    LRESULT vc_result = 0;
    if (::FlutterDesktopViewControllerHandleTopLevelWindowProc(
            entry->view_controller, hwnd, message, wparam, lparam,
            &vc_result)) {
      return vc_result;
    }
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

// static
LRESULT CALLBACK WindowBridge::PopupWindowSubclassProc(HWND hwnd,
                                                       UINT message,
                                                       WPARAM wparam,
                                                       LPARAM lparam,
                                                       UINT_PTR uIdSubclass,
                                                       DWORD_PTR dwRefData) {
  auto* entry = reinterpret_cast<PopupEntry*>(dwRefData);
  if (message == WM_NCDESTROY) {
    ::RemoveWindowSubclass(hwnd, PopupWindowSubclassProc, uIdSubclass);
    if (entry != nullptr && entry->bridge != nullptr) {
      const int64_t vid = entry->view_id;
      WindowBridge* bridge = entry->bridge;
      bridge->NotifyPopupDestroyed(vid);
      bridge->DetachPopupWindow(vid);
    }
    return ::DefSubclassProc(hwnd, message, wparam, lparam);
  }
  if (entry != nullptr && entry->view_controller != nullptr) {
    LRESULT vc_result = 0;
    if (::FlutterDesktopViewControllerHandleTopLevelWindowProc(
            entry->view_controller, hwnd, message, wparam, lparam,
            &vc_result)) {
      return vc_result;
    }
  }
  if (entry != nullptr && message == WM_SIZE && entry->view_hwnd != nullptr &&
      ::IsWindow(entry->view_hwnd)) {
    RECT client{};
    if (::GetClientRect(hwnd, &client) != FALSE) {
      ::SetWindowPos(entry->view_hwnd, nullptr, 0, 0,
                     client.right - client.left, client.bottom - client.top,
                     SWP_NOZORDER | SWP_NOACTIVATE);
    }
  }
  return ::DefSubclassProc(hwnd, message, wparam, lparam);
}

void WindowBridge::DetachPopupWindow(int64_t view_id) {
  if (view_id <= 0) {
    return;
  }
  const auto it = popups_.find(view_id);
  if (it != popups_.end() && it->second != nullptr) {
    if (it->second->view_controller != nullptr) {
      ::FlutterDesktopViewControllerDestroy(it->second->view_controller);
      it->second->view_controller = nullptr;
    }
  }
  popups_.erase(view_id);
}

void WindowBridge::DestroyPopupWindowEntry(int64_t view_id) {
  if (view_id <= 0) {
    return;
  }
  const auto it = popups_.find(view_id);
  if (it == popups_.end() || it->second == nullptr) {
    return;
  }
  HWND hwnd = it->second->hwnd;
  if (hwnd != nullptr && ::IsWindow(hwnd)) {
    ::DestroyWindow(hwnd);
  } else {
    DetachPopupWindow(view_id);
  }
}

void WindowBridge::DetachSubWindow(int64_t view_id) {
  if (view_id == 0) {
    return;
  }
  const auto it = windows_.find(view_id);
  if (it != windows_.end() && it->second != nullptr) {
    WindowEntry& entry = *it->second;
    StopHoverMonitorTimer(entry);
    if (entry.view_subclass_attached && entry.view_hwnd != nullptr &&
        ::IsWindow(entry.view_hwnd)) {
      ::RemoveWindowSubclass(entry.view_hwnd, ViewSubclassProc,
                             kViewSubclassId);
      entry.view_subclass_attached = false;
    }
    if (entry.view_controller != nullptr) {
      ::FlutterDesktopViewControllerDestroy(entry.view_controller);
      entry.view_controller = nullptr;
    }
  }
  windows_.erase(view_id);
}

void WindowBridge::DestroySubWindowEntry(int64_t view_id) {
  if (view_id <= 0) {
    return;
  }
  const auto it = windows_.find(view_id);
  if (it == windows_.end() || it->second == nullptr) {
    return;
  }
  HWND hwnd = it->second->hwnd;
  if (hwnd != nullptr && ::IsWindow(hwnd)) {
    ::DestroyWindow(hwnd);
  } else {
    DetachSubWindow(view_id);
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
                saved_height >= kMinSavedHeight &&
                saved_width <= kMaxWindowCoord &&
                saved_height <= kMaxWindowCoord;
    ReadRegistryInt32(key, L"maximized", &saved_max);
    ::RegCloseKey(key);
  }

  if (has_saved) {
    // Use 64-bit arithmetic before constructing RECT to prevent signed integer
    // overflow when registry values are externally tampered with.
    const int64_t left64 =
        std::clamp<int64_t>(saved_left, -kMaxWindowCoord, kMaxWindowCoord);
    const int64_t top64 =
        std::clamp<int64_t>(saved_top, -kMaxWindowCoord, kMaxWindowCoord);
    const int64_t right64 =
        std::clamp<int64_t>(left64 + saved_width, -kMaxWindowCoord,
                            kMaxWindowCoord * 2);
    const int64_t bottom64 =
        std::clamp<int64_t>(top64 + saved_height, -kMaxWindowCoord,
                            kMaxWindowCoord * 2);
    RECT saved_rc{static_cast<LONG>(left64), static_cast<LONG>(top64),
                  static_cast<LONG>(right64), static_cast<LONG>(bottom64)};
    HMONITOR monitor = ::MonitorFromRect(&saved_rc, MONITOR_DEFAULTTONULL);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);

    LONG target_x = static_cast<LONG>(left64);
    LONG target_y = static_cast<LONG>(top64);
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

void WindowBridge::NotifySubWindowCloseRequested(int64_t view_id) {
  if (!channel_ || view_id <= 0) {
    return;
  }
  flutter::EncodableMap args;
  args[flutter::EncodableValue("viewId")] = flutter::EncodableValue(view_id);
  channel_->InvokeMethod("onSubWindowCloseRequested",
                         std::make_unique<flutter::EncodableValue>(args));
}

void WindowBridge::NotifySubWindowDestroyed(int64_t view_id) {
  if (!channel_ || view_id <= 0) {
    return;
  }
  flutter::EncodableMap args;
  args[flutter::EncodableValue("viewId")] = flutter::EncodableValue(view_id);
  channel_->InvokeMethod("onSubWindowDestroyed",
                         std::make_unique<flutter::EncodableValue>(args));
}

void WindowBridge::NotifyPopupDestroyed(int64_t view_id) {
  if (!channel_ || view_id <= 0) {
    return;
  }
  flutter::EncodableMap args;
  args[flutter::EncodableValue("viewId")] = flutter::EncodableValue(view_id);
  channel_->InvokeMethod("onPopupDestroyed",
                         std::make_unique<flutter::EncodableValue>(args));
}

void WindowBridge::NotifyPopupPlacementChanged(int64_t view_id,
                                               double offset_x,
                                               double offset_y) {
  if (!channel_ || view_id <= 0) {
    return;
  }
  flutter::EncodableMap args;
  args[flutter::EncodableValue("viewId")] = flutter::EncodableValue(view_id);
  args[flutter::EncodableValue("offsetX")] = flutter::EncodableValue(offset_x);
  args[flutter::EncodableValue("offsetY")] = flutter::EncodableValue(offset_y);
  args[flutter::EncodableValue("parentOriginX")] = flutter::EncodableValue(0.0);
  args[flutter::EncodableValue("parentOriginY")] = flutter::EncodableValue(0.0);
  channel_->InvokeMethod("onPopupPlacementChanged",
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

  // Only honor kShowMaximizedMessage when our own WM_WINDOWPOSCHANGING set
  // pending_maximized_restore, preventing external same-user processes from
  // forcing a hidden window open and maximized.
  if (message == kShowMaximizedMessage && !entry.is_sub_window) {
    if (!entry.pending_maximized_restore) {
      return 0;
    }
    entry.pending_maximized_restore = false;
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
    case WM_GETMINMAXINFO: {
      if (entry.is_sub_window && (entry.has_min_size || entry.has_max_size)) {
        auto* mmi = reinterpret_cast<MINMAXINFO*>(lparam);
        if (mmi != nullptr) {
          const double scale =
              static_cast<double>(GetDpiForWindowSafe(hwnd)) / 96.0;
          if (entry.has_min_size) {
            mmi->ptMinTrackSize.x = SafeDoubleToLong(
                entry.min_width * scale, 1, 1, kMaxWindowCoord);
            mmi->ptMinTrackSize.y = SafeDoubleToLong(
                entry.min_height * scale, 1, 1, kMaxWindowCoord);
          }
          if (entry.has_max_size) {
            mmi->ptMaxTrackSize.x = SafeDoubleToLong(
                entry.max_width * scale, kMaxWindowCoord, 1, kMaxWindowCoord);
            mmi->ptMaxTrackSize.y = SafeDoubleToLong(
                entry.max_height * scale, kMaxWindowCoord, 1, kMaxWindowCoord);
          }
          return 0;
        }
      }
      break;
    }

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
            entry.restore_maximized_on_show = false;
            entry.pending_maximized_restore = true;
            wp->flags &= ~SWP_SHOWWINDOW;
            ::PostMessageW(hwnd, kShowMaximizedMessage, 0, 0);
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
      if (entry.is_sub_window && entry.view_hwnd != nullptr &&
          ::IsWindow(entry.view_hwnd)) {
        RECT client{};
        if (::GetClientRect(hwnd, &client) != FALSE) {
          ::SetWindowPos(entry.view_hwnd, nullptr, 0, 0,
                         client.right - client.left,
                         client.bottom - client.top,
                         SWP_NOZORDER | SWP_NOACTIVATE);
        }
      }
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
      if (entry.is_sub_window) {
        NotifySubWindowCloseRequested(entry.view_id);
        return 0;
      }
      SavePrimaryWindowPlacement(entry);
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

void WindowBridge::HandleCreateSubWindow(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (g_windows_engine == nullptr) {
    result->Error("NO_ENGINE",
                  "Windows FlutterDesktopEngineRef was not registered via "
                  "LibadwaitterPluginCApiSetWindowsEngine.");
    return;
  }
  if (!EnsureSubWindowClassRegistered()) {
    result->Error("REGISTER_CLASS_FAILED",
                  "Failed to register Libadwaitter sub-window Win32 class.");
    return;
  }

  double width_d = 800.0;
  double height_d = 600.0;
  TryGetDoubleArg(call.arguments(), "width", &width_d);
  TryGetDoubleArg(call.arguments(), "height", &height_d);
  std::string title;
  TryGetStringArg(call.arguments(), "title", &title);
  int64_t parent_view_id = 0;
  TryGetInt64Arg(call.arguments(), "parentViewId", &parent_view_id);
  std::string initial_position = "centerOnParent";
  TryGetStringArg(call.arguments(), "initialPosition", &initial_position);
  double pos_x = 0.0;
  double pos_y = 0.0;
  const bool has_custom_pos =
      TryGetDoubleArg(call.arguments(), "positionX", &pos_x) &&
      TryGetDoubleArg(call.arguments(), "positionY", &pos_y) &&
      std::isfinite(pos_x) && std::isfinite(pos_y);

  double min_w_d = -1.0;
  double min_h_d = -1.0;
  double max_w_d = -1.0;
  double max_h_d = -1.0;
  const bool has_min_w = TryGetDoubleArg(call.arguments(), "minWidth", &min_w_d);
  const bool has_min_h =
      TryGetDoubleArg(call.arguments(), "minHeight", &min_h_d);
  const bool has_max_w = TryGetDoubleArg(call.arguments(), "maxWidth", &max_w_d);
  const bool has_max_h =
      TryGetDoubleArg(call.arguments(), "maxHeight", &max_h_d);

  WindowEntry* parent_entry = ResolveWindowEntry(parent_view_id);
  HWND parent_hwnd = parent_entry != nullptr ? parent_entry->hwnd : nullptr;
  const double scale =
      static_cast<double>(GetDpiForWindowSafe(parent_hwnd)) / 96.0;
  const LONG win_w =
      SafeDoubleToLong(width_d * scale, 800, 1, kMaxWindowCoord);
  const LONG win_h =
      SafeDoubleToLong(height_d * scale, 600, 1, kMaxWindowCoord);

  LONG target_x = CW_USEDEFAULT;
  LONG target_y = CW_USEDEFAULT;
  ComputeSubWindowTargetCoords(parent_hwnd, parent_hwnd, initial_position,
                               has_custom_pos, pos_x, pos_y, win_w, win_h,
                               &target_x, &target_y);

  const std::wstring wide_title = Utf8ToWideLocal(title);
  HWND sub_hwnd = ::CreateWindowExW(
      0, kSubWindowClassName, wide_title.c_str(), WS_OVERLAPPEDWINDOW,
      target_x, target_y, win_w, win_h, nullptr, nullptr,
      ::GetModuleHandleW(nullptr), nullptr);
  if (sub_hwnd == nullptr) {
    result->Error("CREATE_WINDOW_FAILED", "CreateWindowExW failed.");
    return;
  }

  RECT client{};
  ::GetClientRect(sub_hwnd, &client);
  FlutterDesktopViewControllerProperties vc_props{};
  vc_props.width = (std::max)(1, static_cast<int>(client.right - client.left));
  vc_props.height = (std::max)(1, static_cast<int>(client.bottom - client.top));

  FlutterDesktopViewControllerRef vc =
      ::FlutterDesktopEngineCreateViewController(g_windows_engine, &vc_props);
  if (vc == nullptr) {
    ::DestroyWindow(sub_hwnd);
    result->Error("CREATE_VIEW_FAILED",
                  "FlutterDesktopEngineCreateViewController returned null.");
    return;
  }

  FlutterDesktopViewRef view = ::FlutterDesktopViewControllerGetView(vc);
  HWND view_hwnd = view != nullptr ? ::FlutterDesktopViewGetHWND(view) : nullptr;
  const int64_t view_id =
      static_cast<int64_t>(::FlutterDesktopViewControllerGetViewId(vc));
  if (view_hwnd == nullptr || view_id <= 0) {
    ::FlutterDesktopViewControllerDestroy(vc);
    ::DestroyWindow(sub_hwnd);
    result->Error("INVALID_VIEW_ID",
                  "Secondary Flutter view returned invalid handle or viewId.");
    return;
  }

  ::SetParent(view_hwnd, sub_hwnd);
  ::SetWindowLongPtrW(view_hwnd, GWL_STYLE, WS_CHILD | WS_VISIBLE);
  ::SetWindowPos(view_hwnd, nullptr, 0, 0, vc_props.width, vc_props.height,
                 SWP_NOZORDER | SWP_FRAMECHANGED | SWP_NOACTIVATE);

  auto entry = std::make_unique<WindowEntry>();
  entry->bridge = this;
  entry->view_id = view_id;
  entry->hwnd = sub_hwnd;
  entry->view_hwnd = view_hwnd;
  entry->view_controller = vc;
  entry->is_sub_window = true;
  if (has_min_w || has_min_h) {
    entry->has_min_size = true;
    entry->min_width =
        has_min_w ? SafeDoubleToLong(min_w_d, 1, 1, kMaxWindowCoord) : 1;
    entry->min_height =
        has_min_h ? SafeDoubleToLong(min_h_d, 1, 1, kMaxWindowCoord) : 1;
  }
  if (has_max_w || has_max_h) {
    entry->has_max_size = true;
    entry->max_width =
        has_max_w ? SafeDoubleToLong(max_w_d, kMaxWindowCoord, 1, kMaxWindowCoord)
                  : kMaxWindowCoord;
    entry->max_height =
        has_max_h ? SafeDoubleToLong(max_h_d, kMaxWindowCoord, 1, kMaxWindowCoord)
                  : kMaxWindowCoord;
  }

  WindowEntry* entry_ptr = entry.get();
  windows_[view_id] = std::move(entry);

  ::SetWindowSubclass(sub_hwnd, SubWindowSubclassProc, kSubWindowSubclassId,
                      reinterpret_cast<DWORD_PTR>(entry_ptr));
  EnsureFramelessStyle(*entry_ptr, /*apply_frame_pos=*/true);
  if (parent_hwnd != nullptr && parent_hwnd != sub_hwnd) {
    CopyWindowIconFromParent(parent_hwnd, sub_hwnd);
  }
  ::ShowWindow(sub_hwnd, SW_SHOWNORMAL);
  ::SetForegroundWindow(sub_hwnd);

  flutter::EncodableMap map;
  map[flutter::EncodableValue("viewId")] = flutter::EncodableValue(view_id);
  result->Success(flutter::EncodableValue(map));
}

void WindowBridge::HandleCreatePopupWindow(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (g_windows_engine == nullptr) {
    result->Error("NO_ENGINE",
                  "Windows FlutterDesktopEngineRef was not registered via "
                  "LibadwaitterPluginCApiSetWindowsEngine.");
    return;
  }
  if (!EnsureSubWindowClassRegistered()) {
    result->Error("REGISTER_CLASS_FAILED",
                  "Failed to register Libadwaitter popup Win32 class.");
    return;
  }

  int64_t parent_view_id = 0;
  TryGetInt64Arg(call.arguments(), "parentViewId", &parent_view_id);
  WindowEntry* parent_entry = ResolveWindowEntry(parent_view_id);
  HWND parent_hwnd = parent_entry != nullptr ? parent_entry->hwnd : nullptr;
  if (parent_hwnd == nullptr || !::IsWindow(parent_hwnd)) {
    result->Error("NO_PARENT", "Parent window not found for popup.");
    return;
  }

  double anchor_left = 0.0;
  double anchor_top = 0.0;
  double anchor_width = 1.0;
  double anchor_height = 1.0;
  double offset_x = 0.0;
  double offset_y = 0.0;
  double min_w_d = 0.0;
  double min_h_d = 0.0;
  double max_w_d = 320.0;
  double max_h_d = 480.0;
  bool accept_focus = true;
  std::string parent_anchor = "bottom";
  std::string child_anchor = "top";

  TryGetDoubleArg(call.arguments(), "anchorLeft", &anchor_left);
  TryGetDoubleArg(call.arguments(), "anchorTop", &anchor_top);
  TryGetDoubleArg(call.arguments(), "anchorWidth", &anchor_width);
  TryGetDoubleArg(call.arguments(), "anchorHeight", &anchor_height);
  TryGetDoubleArg(call.arguments(), "offsetX", &offset_x);
  TryGetDoubleArg(call.arguments(), "offsetY", &offset_y);
  TryGetDoubleArg(call.arguments(), "minWidth", &min_w_d);
  TryGetDoubleArg(call.arguments(), "minHeight", &min_h_d);
  const bool has_max_w = TryGetDoubleArg(call.arguments(), "maxWidth", &max_w_d);
  const bool has_max_h =
      TryGetDoubleArg(call.arguments(), "maxHeight", &max_h_d);
  TryGetBoolArg(call.arguments(), "acceptFocus", &accept_focus);
  TryGetStringArg(call.arguments(), "parentAnchor", &parent_anchor);
  TryGetStringArg(call.arguments(), "childAnchor", &child_anchor);

  const double logical_w =
      std::isfinite(min_w_d) && min_w_d > 0.0
          ? min_w_d
          : (has_max_w && std::isfinite(max_w_d) && max_w_d > 0.0 ? max_w_d
                                                                  : 240.0);
  const double logical_h =
      std::isfinite(min_h_d) && min_h_d > 0.0
          ? min_h_d
          : (has_max_h && std::isfinite(max_h_d) && max_h_d > 0.0 ? max_h_d
                                                                  : 160.0);

  const double scale =
      static_cast<double>(GetDpiForWindowSafe(parent_hwnd)) / 96.0;
  const LONG popup_w =
      SafeDoubleToLong(logical_w * scale, 240, 1, kMaxWindowCoord);
  const LONG popup_h =
      SafeDoubleToLong(logical_h * scale, 160, 1, kMaxWindowCoord);

  double p_ax = 0.5;
  double p_ay = 1.0;
  double c_ax = 0.5;
  double c_ay = 0.0;
  AnchorFactors(parent_anchor, &p_ax, &p_ay);
  AnchorFactors(child_anchor, &c_ax, &c_ay);

  const double safe_anchor_w =
      (std::isfinite(anchor_width) && anchor_width > 1.0) ? anchor_width : 1.0;
  const double safe_anchor_h =
      (std::isfinite(anchor_height) && anchor_height > 1.0) ? anchor_height
                                                            : 1.0;
  const double safe_left = std::isfinite(anchor_left) ? anchor_left : 0.0;
  const double safe_top = std::isfinite(anchor_top) ? anchor_top : 0.0;
  const double safe_ox = std::isfinite(offset_x) ? offset_x : 0.0;
  const double safe_oy = std::isfinite(offset_y) ? offset_y : 0.0;

  double rel_x = safe_left + safe_anchor_w * p_ax - logical_w * c_ax + safe_ox;
  double rel_y = safe_top + safe_anchor_h * p_ay - logical_h * c_ay + safe_oy;

  HWND parent_client_hwnd = ResolveViewHwnd(*parent_entry);
  if (parent_client_hwnd == nullptr || !::IsWindow(parent_client_hwnd)) {
    parent_client_hwnd = parent_hwnd;
  }
  POINT parent_origin{0, 0};
  ::ClientToScreen(parent_client_hwnd, &parent_origin);

  LONG screen_x = parent_origin.x +
                  SafeDoubleToLong(rel_x * scale, 0, -kMaxWindowCoord,
                                   kMaxWindowCoord);
  LONG screen_y = parent_origin.y +
                  SafeDoubleToLong(rel_y * scale, 0, -kMaxWindowCoord,
                                   kMaxWindowCoord);

  HMONITOR monitor = ::MonitorFromWindow(parent_hwnd, MONITOR_DEFAULTTONEAREST);
  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  if (monitor != nullptr && ::GetMonitorInfoW(monitor, &mi) != FALSE) {
    if (screen_y + popup_h > mi.rcWork.bottom) {
      const double flipped_y = safe_top - logical_h - safe_oy;
      const LONG cand_y =
          parent_origin.y +
          SafeDoubleToLong(flipped_y * scale, 0, -kMaxWindowCoord,
                           kMaxWindowCoord);
      if (cand_y >= mi.rcWork.top) {
        screen_y = cand_y;
      }
    }
    if (screen_x + popup_w > mi.rcWork.right) {
      const LONG cand_x = mi.rcWork.right - popup_w;
      screen_x = cand_x >= mi.rcWork.left ? cand_x : mi.rcWork.left;
    }
    if (screen_x < mi.rcWork.left) screen_x = mi.rcWork.left;
    if (screen_y < mi.rcWork.top) screen_y = mi.rcWork.top;
  }

  DWORD ex_style = WS_EX_TOOLWINDOW;
  if (!accept_focus) {
    ex_style |= WS_EX_NOACTIVATE;
  }
  HWND popup_hwnd = ::CreateWindowExW(
      ex_style, kSubWindowClassName, L"", WS_POPUP, screen_x, screen_y,
      popup_w, popup_h, parent_hwnd, nullptr, ::GetModuleHandleW(nullptr),
      nullptr);
  if (popup_hwnd == nullptr) {
    result->Error("CREATE_POPUP_FAILED", "CreateWindowExW failed for popup.");
    return;
  }

  FlutterDesktopViewControllerProperties vc_props{};
  vc_props.width = popup_w;
  vc_props.height = popup_h;
  FlutterDesktopViewControllerRef vc =
      ::FlutterDesktopEngineCreateViewController(g_windows_engine, &vc_props);
  if (vc == nullptr) {
    ::DestroyWindow(popup_hwnd);
    result->Error("CREATE_VIEW_FAILED",
                  "FlutterDesktopEngineCreateViewController returned null.");
    return;
  }

  FlutterDesktopViewRef view = ::FlutterDesktopViewControllerGetView(vc);
  HWND view_hwnd = view != nullptr ? ::FlutterDesktopViewGetHWND(view) : nullptr;
  const int64_t view_id =
      static_cast<int64_t>(::FlutterDesktopViewControllerGetViewId(vc));
  if (view_hwnd == nullptr || view_id <= 0) {
    ::FlutterDesktopViewControllerDestroy(vc);
    ::DestroyWindow(popup_hwnd);
    result->Error("INVALID_VIEW_ID",
                  "Popup Flutter view returned invalid handle or viewId.");
    return;
  }

  ::SetParent(view_hwnd, popup_hwnd);
  ::SetWindowLongPtrW(view_hwnd, GWL_STYLE, WS_CHILD | WS_VISIBLE);
  ::SetWindowPos(view_hwnd, nullptr, 0, 0, popup_w, popup_h,
                 SWP_NOZORDER | SWP_FRAMECHANGED | SWP_NOACTIVATE);
  ApplyDwmAttributes(popup_hwnd);

  auto entry = std::make_unique<PopupEntry>();
  entry->bridge = this;
  entry->view_id = view_id;
  entry->hwnd = popup_hwnd;
  entry->view_hwnd = view_hwnd;
  entry->view_controller = vc;
  PopupEntry* entry_ptr = entry.get();
  popups_[view_id] = std::move(entry);

  ::SetWindowSubclass(popup_hwnd, PopupWindowSubclassProc,
                      kPopupWindowSubclassId,
                      reinterpret_cast<DWORD_PTR>(entry_ptr));
  ::ShowWindow(popup_hwnd, accept_focus ? SW_SHOW : SW_SHOWNA);

  const double final_logical_x =
      static_cast<double>(screen_x - parent_origin.x) / scale;
  const double final_logical_y =
      static_cast<double>(screen_y - parent_origin.y) / scale;
  NotifyPopupPlacementChanged(view_id, final_logical_x, final_logical_y);

  flutter::EncodableMap map;
  map[flutter::EncodableValue("viewId")] = flutter::EncodableValue(view_id);
  result->Success(flutter::EncodableValue(map));
}

void WindowBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "hasWindowsEngine") {
    result->Success(flutter::EncodableValue(g_windows_engine != nullptr));
    return;
  }
  if (method == "createSubWindow") {
    HandleCreateSubWindow(call, std::move(result));
    return;
  }
  if (method == "destroySubWindow") {
    int64_t view_id = 0;
    TryGetInt64Arg(call.arguments(), "viewId", &view_id);
    DestroySubWindowEntry(view_id);
    result->Success();
    return;
  }
  if (method == "setSubWindowTitle") {
    int64_t view_id = 0;
    std::string title;
    if (TryGetInt64Arg(call.arguments(), "viewId", &view_id) && view_id > 0) {
      TryGetStringArg(call.arguments(), "title", &title);
      const auto it = windows_.find(view_id);
      if (it != windows_.end() && it->second != nullptr &&
          it->second->hwnd != nullptr && ::IsWindow(it->second->hwnd)) {
        const std::wstring wide_title = Utf8ToWideLocal(title);
        ::SetWindowTextW(it->second->hwnd, wide_title.c_str());
      }
    }
    result->Success();
    return;
  }
  if (method == "activateSubWindow") {
    int64_t view_id = 0;
    if (TryGetInt64Arg(call.arguments(), "viewId", &view_id) && view_id > 0) {
      const auto it = windows_.find(view_id);
      if (it != windows_.end() && it->second != nullptr &&
          it->second->hwnd != nullptr && ::IsWindow(it->second->hwnd)) {
        if (::IsIconic(it->second->hwnd)) {
          ::ShowWindow(it->second->hwnd, SW_RESTORE);
        }
        ::SetForegroundWindow(it->second->hwnd);
      }
    }
    result->Success();
    return;
  }
  if (method == "createPopupWindow") {
    HandleCreatePopupWindow(call, std::move(result));
    return;
  }
  if (method == "destroyPopupWindow") {
    int64_t view_id = 0;
    TryGetInt64Arg(call.arguments(), "viewId", &view_id);
    DestroyPopupWindowEntry(view_id);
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
            std::isfinite(left) && std::isfinite(top) &&
            std::isfinite(right) && std::isfinite(bottom) &&
            right > left && bottom > top) {
          entry->maximize_button_rect = RECT{
              SafeDoubleToLong(left, 0, -kMaxWindowCoord, kMaxWindowCoord),
              SafeDoubleToLong(top, 0, -kMaxWindowCoord, kMaxWindowCoord),
              SafeDoubleToLong(right, 0, -kMaxWindowCoord, kMaxWindowCoord),
              SafeDoubleToLong(bottom, 0, -kMaxWindowCoord, kMaxWindowCoord),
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
