#ifndef LIBADWAITTER_COMMON_WIN32_UTILS_H_
#define LIBADWAITTER_COMMON_WIN32_UTILS_H_

#include <flutter/encodable_value.h>
#include <windows.h>

#include <atomic>
#include <cstdint>
#include <string>
#include <variant>

namespace libadwaitter {

/// Resolves the top-level Win32 window hosting [view_hwnd].
///
/// Returns nullptr if [view_hwnd] has not been reparented into a top-level
/// window yet (e.g. during `RegisterPlugins` before `SetChildContent`).
inline HWND GetTopLevelWindowForView(HWND view_hwnd) {
  if (view_hwnd == nullptr || !::IsWindow(view_hwnd)) {
    return nullptr;
  }
  HWND root = ::GetAncestor(view_hwnd, GA_ROOT);
  if (root == nullptr || !::IsWindow(root) || root == view_hwnd) {
    return nullptr;
  }
  return root;
}

/// Queries the effective DPI for [hwnd], falling back to 96 on older Windows.
inline UINT GetDpiForWindowSafe(HWND hwnd) {
  using GetDpiForWindowFn = UINT(WINAPI*)(HWND);
  HMODULE user32 = ::GetModuleHandleW(L"user32.dll");
  if (user32 != nullptr) {
    auto fn = reinterpret_cast<GetDpiForWindowFn>(
        ::GetProcAddress(user32, "GetDpiForWindow"));
    if (fn != nullptr && hwnd != nullptr) {
      const UINT dpi = fn(hwnd);
      if (dpi > 0) {
        return dpi;
      }
    }
  }
  return 96;
}

/// Returns the vertical sizing border + padded border thickness for [hwnd].
inline LONG GetVerticalFrameThickness(HWND hwnd) {
  using GetSystemMetricsForDpiFn = int(WINAPI*)(int, UINT);
  const UINT dpi = GetDpiForWindowSafe(hwnd);
  HMODULE user32 = ::GetModuleHandleW(L"user32.dll");
  if (user32 != nullptr) {
    auto fn = reinterpret_cast<GetSystemMetricsForDpiFn>(
        ::GetProcAddress(user32, "GetSystemMetricsForDpi"));
    if (fn != nullptr) {
      return static_cast<LONG>(fn(SM_CYFRAME, dpi) +
                               fn(SM_CXPADDEDBORDER, dpi));
    }
  }
  return static_cast<LONG>(::GetSystemMetrics(SM_CYFRAME) +
                           ::GetSystemMetrics(SM_CXPADDEDBORDER));
}

/// Extracts a boolean value for [key] from an EncodableMap [args].
inline bool TryGetBoolArg(const flutter::EncodableValue* args,
                          const char* key,
                          bool* out) {
  if (args == nullptr || key == nullptr || out == nullptr) {
    return false;
  }
  const auto* map = std::get_if<flutter::EncodableMap>(args);
  if (map == nullptr) {
    return false;
  }
  const auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) {
    return false;
  }
  const auto* value = std::get_if<bool>(&it->second);
  if (value == nullptr) {
    return false;
  }
  *out = *value;
  return true;
}

/// Extracts a string value for [key] from an EncodableMap [args].
inline bool TryGetStringArg(const flutter::EncodableValue* args,
                            const char* key,
                            std::string* out) {
  if (args == nullptr || key == nullptr || out == nullptr) {
    return false;
  }
  const auto* map = std::get_if<flutter::EncodableMap>(args);
  if (map == nullptr) {
    return false;
  }
  const auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) {
    return false;
  }
  const auto* value = std::get_if<std::string>(&it->second);
  if (value == nullptr) {
    return false;
  }
  *out = *value;
  return true;
}

/// Extracts a 64-bit integer value for [key] from an EncodableMap [args],
/// accepting both `int32_t` and `int64_t` values from StandardMethodCodec.
inline bool TryGetInt64Arg(const flutter::EncodableValue* args,
                           const char* key,
                           int64_t* out) {
  if (args == nullptr || key == nullptr || out == nullptr) {
    return false;
  }
  const auto* map = std::get_if<flutter::EncodableMap>(args);
  if (map == nullptr) {
    return false;
  }
  const auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) {
    return false;
  }
  if (const auto* val64 = std::get_if<int64_t>(&it->second)) {
    *out = *val64;
    return true;
  }
  if (const auto* val32 = std::get_if<int32_t>(&it->second)) {
    *out = static_cast<int64_t>(*val32);
    return true;
  }
  return false;
}

/// Extracts a double value for [key] from an EncodableMap [args], accepting
/// `double`, `int64_t`, and `int32_t`.
inline bool TryGetDoubleArg(const flutter::EncodableValue* args,
                            const char* key,
                            double* out) {
  if (args == nullptr || key == nullptr || out == nullptr) {
    return false;
  }
  const auto* map = std::get_if<flutter::EncodableMap>(args);
  if (map == nullptr) {
    return false;
  }
  const auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) {
    return false;
  }
  if (const auto* val_d = std::get_if<double>(&it->second)) {
    *out = *val_d;
    return true;
  }
  if (const auto* val64 = std::get_if<int64_t>(&it->second)) {
    *out = static_cast<double>(*val64);
    return true;
  }
  if (const auto* val32 = std::get_if<int32_t>(&it->second)) {
    *out = static_cast<double>(*val32);
    return true;
  }
  return false;
}

/// Returns whether the host OS is Windows 11 (build >= 22000).
inline bool IsWindows11OrGreater() {
  static const bool is_win11 = []() {
    using RtlGetVersionFn = LONG(WINAPI*)(OSVERSIONINFOW*);
    HMODULE ntdll = ::GetModuleHandleW(L"ntdll.dll");
    if (ntdll == nullptr) {
      return false;
    }
    auto fn = reinterpret_cast<RtlGetVersionFn>(
        ::GetProcAddress(ntdll, "RtlGetVersion"));
    if (fn == nullptr) {
      return false;
    }
    OSVERSIONINFOW info{};
    info.dwOSVersionInfoSize = sizeof(info);
    if (fn(&info) != 0) {
      return false;
    }
    return info.dwMajorVersion > 10 ||
           (info.dwMajorVersion == 10 && info.dwBuildNumber >= 22000);
  }();
  return is_win11;
}

/// Returns whether Windows 11 Snap Layouts flyout is enabled in Explorer settings.
inline bool IsSnapLayoutsFlyoutEnabled() {
  if (!IsWindows11OrGreater()) {
    return false;
  }
  static std::atomic<ULONGLONG> last_checked_ms{0};
  static std::atomic<bool> cached_enabled{true};
  constexpr ULONGLONG kCacheTtlMs = 5000;
  const ULONGLONG now = ::GetTickCount64();
  const ULONGLONG prev = last_checked_ms.load(std::memory_order_relaxed);
  if (prev != 0 && now >= prev && (now - prev) < kCacheTtlMs) {
    return cached_enabled.load(std::memory_order_relaxed);
  }
  DWORD enabled = 1;
  DWORD size = sizeof(enabled);
  const LSTATUS status = ::RegGetValueW(
      HKEY_CURRENT_USER,
      L"Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Advanced",
      L"EnableSnapAssistFlyout", RRF_RT_REG_DWORD, nullptr, &enabled, &size);
  const bool result = !(status == ERROR_SUCCESS && enabled == 0);
  cached_enabled.store(result, std::memory_order_relaxed);
  last_checked_ms.store(now != 0 ? now : 1, std::memory_order_relaxed);
  return result;
}

/// Returns whether Windows app personalization currently prefers dark mode.
inline bool IsSystemDarkTheme() {
  DWORD apps_use_light_theme = 1;
  DWORD size = sizeof(apps_use_light_theme);
  const LSTATUS status = ::RegGetValueW(
      HKEY_CURRENT_USER,
      L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
      L"AppsUseLightTheme", RRF_RT_REG_DWORD, nullptr,
      &apps_use_light_theme, &size);
  return status == ERROR_SUCCESS && apps_use_light_theme == 0;
}

}  // namespace libadwaitter

#endif  // LIBADWAITTER_COMMON_WIN32_UTILS_H_
