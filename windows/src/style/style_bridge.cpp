#include "style/style_bridge.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>

#include <cstdint>

#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

namespace libadwaitter {

namespace {

constexpr char kStyleChannelName[] = "libadwaitter/style";

constexpr wchar_t kPersonalizeSubkey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
constexpr wchar_t kExplorerAccentSubkey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Accent";
constexpr wchar_t kDwmSubkey[] = L"Software\\Microsoft\\Windows\\DWM";

constexpr uint32_t MakeOpaqueArgb(uint8_t r, uint8_t g, uint8_t b) {
  return 0xFF000000u | (static_cast<uint32_t>(r) << 16) |
         (static_cast<uint32_t>(g) << 8) | static_cast<uint32_t>(b);
}

constexpr uint32_t AbgrDwordToOpaqueArgb(DWORD abgr) {
  const uint32_t raw = static_cast<uint32_t>(abgr);
  const uint8_t r = static_cast<uint8_t>(raw & 0xFFu);
  const uint8_t g = static_cast<uint8_t>((raw >> 8) & 0xFFu);
  const uint8_t b = static_cast<uint8_t>((raw >> 16) & 0xFFu);
  return MakeOpaqueArgb(r, g, b);
}

bool ReadRegistryDword(const wchar_t* subkey,
                       const wchar_t* value_name,
                       DWORD* out) {
  if (out == nullptr) {
    return false;
  }
  DWORD value = 0;
  DWORD size = sizeof(value);
  const LSTATUS status = ::RegGetValueW(
      HKEY_CURRENT_USER, subkey, value_name, RRF_RT_REG_DWORD, nullptr,
      &value, &size);
  if (status != ERROR_SUCCESS) {
    return false;
  }
  *out = value;
  return true;
}

bool ReadAccentPalette(uint32_t* light_argb, uint32_t* dark_argb) {
  if (light_argb == nullptr || dark_argb == nullptr) {
    return false;
  }
  BYTE buffer[64]{};
  DWORD size = sizeof(buffer);
  const LSTATUS status = ::RegGetValueW(
      HKEY_CURRENT_USER, kExplorerAccentSubkey, L"AccentPalette",
      RRF_RT_REG_BINARY, nullptr, buffer, &size);
  if (status != ERROR_SUCCESS || size < 16) {
    return false;
  }
  // Entry [3] (bytes 12..14) is the base Windows accent color.
  *light_argb = MakeOpaqueArgb(buffer[12], buffer[13], buffer[14]);
  // Entry [1] (bytes 4..6) is AccentLight2, suited for dark surfaces.
  *dark_argb = MakeOpaqueArgb(buffer[4], buffer[5], buffer[6]);
  return true;
}

const char* ResolveNearestGnomeAccent(uint32_t argb) {
  struct NamedAccent {
    const char* name;
    uint8_t r;
    uint8_t g;
    uint8_t b;
  };
  static constexpr NamedAccent kGnomeAccents[] = {
      {"blue", 0x35, 0x84, 0xE4},   {"teal", 0x21, 0x90, 0xA4},
      {"green", 0x3A, 0x94, 0x4A},  {"yellow", 0xC8, 0x88, 0x00},
      {"orange", 0xED, 0x5B, 0x00}, {"red", 0xE6, 0x2D, 0x42},
      {"pink", 0xD5, 0x61, 0x99},   {"purple", 0x91, 0x41, 0xAC},
      {"slate", 0x6F, 0x83, 0x96},
  };

  const int64_t r = static_cast<int64_t>((argb >> 16) & 0xFFu);
  const int64_t g = static_cast<int64_t>((argb >> 8) & 0xFFu);
  const int64_t b = static_cast<int64_t>(argb & 0xFFu);

  const char* best_name = "blue";
  int64_t best_dist = INT64_MAX;
  for (const auto& entry : kGnomeAccents) {
    const int64_t dr = r - static_cast<int64_t>(entry.r);
    const int64_t dg = g - static_cast<int64_t>(entry.g);
    const int64_t db = b - static_cast<int64_t>(entry.b);
    const int64_t dist = 2 * dr * dr + 4 * dg * dg + 3 * db * db;
    if (dist < best_dist) {
      best_dist = dist;
      best_name = entry.name;
    }
  }
  return best_name;
}

}  // namespace

StyleBridge::StyleBridge(flutter::PluginRegistrarWindows* registrar)
    : registrar_(registrar) {
  if (registrar_ == nullptr) {
    return;
  }

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      registrar_->messenger(), kStyleChannelName,
      &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });

  window_proc_id_ = registrar_->RegisterTopLevelWindowProcDelegate(
      [this](HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
        return HandleWindowProc(hwnd, message, wparam, lparam);
      });
}

StyleBridge::~StyleBridge() {
  if (registrar_ != nullptr && window_proc_id_ != -1) {
    registrar_->UnregisterTopLevelWindowProcDelegate(window_proc_id_);
    window_proc_id_ = -1;
  }
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }
}

StyleBridge::AppearanceSnapshot StyleBridge::ReadAppearanceSnapshot() const {
  AppearanceSnapshot snapshot;

  DWORD apps_use_light_theme = 1;
  if (ReadRegistryDword(kPersonalizeSubkey, L"AppsUseLightTheme",
                        &apps_use_light_theme) &&
      apps_use_light_theme == 0) {
    snapshot.color_scheme = "prefer-dark";
  } else {
    snapshot.color_scheme = "prefer-light";
  }

  HIGHCONTRASTW hc{};
  hc.cbSize = sizeof(hc);
  if (::SystemParametersInfoW(SPI_GETHIGHCONTRAST, sizeof(hc), &hc, 0) !=
      FALSE) {
    snapshot.high_contrast = (hc.dwFlags & HCF_HIGHCONTRASTON) != 0;
  }

  // Windows does not update AppsUseLightTheme when a High Contrast theme is
  // active. Derive light/dark directly from the active COLOR_WINDOW background
  // luminance so Aquatic/Dusk/Night Sky resolve to dark and Desert to light,
  // regardless of OS locale or custom contrast themes.
  if (snapshot.high_contrast) {
    const COLORREF window_bg = ::GetSysColor(COLOR_WINDOW);
    const int r = static_cast<int>(GetRValue(window_bg));
    const int g = static_cast<int>(GetGValue(window_bg));
    const int b = static_cast<int>(GetBValue(window_bg));
    const bool is_dark_hc = (299 * r + 587 * g + 114 * b) < 128000;
    snapshot.color_scheme = is_dark_hc ? "prefer-dark" : "prefer-light";
  }

  uint32_t light_argb = 0;
  uint32_t dark_argb = 0;
  if (ReadAccentPalette(&light_argb, &dark_argb)) {
    snapshot.has_accent_argb = true;
    snapshot.light_accent_argb = light_argb;
    snapshot.dark_accent_argb = dark_argb;
    snapshot.accent_color = ResolveNearestGnomeAccent(light_argb);
  } else {
    DWORD raw_abgr = 0;
    DWORD dwm_argb = 0;
    BOOL opaque = FALSE;
    uint32_t resolved_argb = 0;
    bool found = false;

    if (ReadRegistryDword(kExplorerAccentSubkey, L"AccentColorMenu",
                          &raw_abgr) &&
        raw_abgr != 0) {
      resolved_argb = AbgrDwordToOpaqueArgb(raw_abgr);
      found = true;
    } else if (ReadRegistryDword(kDwmSubkey, L"AccentColor", &raw_abgr) &&
               raw_abgr != 0) {
      resolved_argb = AbgrDwordToOpaqueArgb(raw_abgr);
      found = true;
    } else if (SUCCEEDED(::DwmGetColorizationColor(&dwm_argb, &opaque)) &&
               (dwm_argb & 0x00FFFFFFu) != 0) {
      resolved_argb =
          0xFF000000u | (static_cast<uint32_t>(dwm_argb) & 0x00FFFFFFu);
      found = true;
    }

    if (found) {
      snapshot.has_accent_argb = true;
      snapshot.light_accent_argb = resolved_argb;
      snapshot.dark_accent_argb = resolved_argb;
      snapshot.accent_color = ResolveNearestGnomeAccent(resolved_argb);
    }
  }

  return snapshot;
}

flutter::EncodableMap StyleBridge::BuildAppearanceMap(
    const AppearanceSnapshot& snapshot) const {
  flutter::EncodableMap map;
  map[flutter::EncodableValue("colorScheme")] =
      flutter::EncodableValue(snapshot.color_scheme);
  map[flutter::EncodableValue("accentColor")] =
      flutter::EncodableValue(snapshot.accent_color);
  map[flutter::EncodableValue("highContrast")] =
      flutter::EncodableValue(snapshot.high_contrast);
  if (snapshot.has_accent_argb) {
    map[flutter::EncodableValue("dynamicAccentLight")] =
        flutter::EncodableValue(
            static_cast<int64_t>(snapshot.light_accent_argb));
    map[flutter::EncodableValue("dynamicAccentDark")] =
        flutter::EncodableValue(
            static_cast<int64_t>(snapshot.dark_accent_argb));
  }
  return map;
}

void StyleBridge::UpdateDwmDarkMode(HWND hwnd, bool is_dark) const {
  if (hwnd == nullptr || !::IsWindow(hwnd)) {
    return;
  }
  BOOL dark_mode = is_dark ? TRUE : FALSE;
  if (FAILED(::DwmSetWindowAttribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE,
                                     &dark_mode, sizeof(dark_mode)))) {
    constexpr DWORD kDwmwaUseImmersiveDarkModeBefore20H1 = 19;
    ::DwmSetWindowAttribute(hwnd, kDwmwaUseImmersiveDarkModeBefore20H1,
                            &dark_mode, sizeof(dark_mode));
  }
}

void StyleBridge::EmitAppearanceIfChanged(HWND hwnd) {
  const AppearanceSnapshot snapshot = ReadAppearanceSnapshot();
  UpdateDwmDarkMode(hwnd, snapshot.color_scheme == "prefer-dark");
  if (!channel_) {
    return;
  }
  if (has_emitted_ && snapshot == last_snapshot_) {
    return;
  }
  has_emitted_ = true;
  last_snapshot_ = snapshot;
  channel_->InvokeMethod(
      "onSystemAppearanceChanged",
      std::make_unique<flutter::EncodableValue>(BuildAppearanceMap(snapshot)));
}

std::optional<LRESULT> StyleBridge::HandleWindowProc(HWND hwnd,
                                                     UINT message,
                                                     WPARAM wparam,
                                                     LPARAM lparam) {
  switch (message) {
    case WM_DWMCOLORIZATIONCOLORCHANGED:
    case WM_THEMECHANGED:
    case WM_SYSCOLORCHANGE:
      EmitAppearanceIfChanged(hwnd);
      break;

    case WM_SETTINGCHANGE: {
      const bool is_generic_broadcast = (wparam == 0 && lparam == 0);
      const bool is_high_contrast = (wparam == SPI_SETHIGHCONTRAST);
      const bool is_immersive_color_set =
          lparam != 0 &&
          ::lstrcmpiW(reinterpret_cast<LPCWSTR>(lparam),
                      L"ImmersiveColorSet") == 0;
      if (is_generic_broadcast || is_high_contrast || is_immersive_color_set) {
        EmitAppearanceIfChanged(hwnd);
      }
      break;
    }

    default:
      break;
  }

  return std::nullopt;
}

void StyleBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "getSystemAppearance") {
    const AppearanceSnapshot snapshot = ReadAppearanceSnapshot();
    has_emitted_ = true;
    last_snapshot_ = snapshot;
    result->Success(flutter::EncodableValue(BuildAppearanceMap(snapshot)));
  } else if (method == "getSystemDynamicAccent") {
    const AppearanceSnapshot snapshot = ReadAppearanceSnapshot();
    if (!snapshot.has_accent_argb) {
      result->Success();
      return;
    }
    flutter::EncodableMap map;
    map[flutter::EncodableValue("light")] = flutter::EncodableValue(
        static_cast<int64_t>(snapshot.light_accent_argb));
    map[flutter::EncodableValue("dark")] = flutter::EncodableValue(
        static_cast<int64_t>(snapshot.dark_accent_argb));
    result->Success(flutter::EncodableValue(map));
  } else {
    result->NotImplemented();
  }
}

}  // namespace libadwaitter
