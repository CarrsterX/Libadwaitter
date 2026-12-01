#ifndef LIBADWAITTER_STYLE_STYLE_BRIDGE_H_
#define LIBADWAITTER_STYLE_STYLE_BRIDGE_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <windows.h>

#include <cstdint>
#include <memory>
#include <optional>
#include <string>

namespace libadwaitter {

/// Native Windows implementation of the `libadwaitter/style` method channel.
///
/// Queries Windows personalization settings (AppsUseLightTheme), system accent
/// color (`AccentPalette` / `AccentColorMenu` / `DWM\AccentColor` /
/// `DwmGetColorizationColor`), and high-contrast state, and emits live
/// `onSystemAppearanceChanged` events when Windows appearance settings change.
class StyleBridge {
 public:
  struct AppearanceSnapshot {
    std::string color_scheme = "prefer-light";
    std::string accent_color = "blue";
    bool has_accent_argb = false;
    uint32_t light_accent_argb = 0;
    uint32_t dark_accent_argb = 0;
    bool high_contrast = false;

    bool operator==(const AppearanceSnapshot& other) const {
      return color_scheme == other.color_scheme &&
             accent_color == other.accent_color &&
             has_accent_argb == other.has_accent_argb &&
             light_accent_argb == other.light_accent_argb &&
             dark_accent_argb == other.dark_accent_argb &&
             high_contrast == other.high_contrast;
    }

    bool operator!=(const AppearanceSnapshot& other) const {
      return !(*this == other);
    }
  };

  explicit StyleBridge(flutter::PluginRegistrarWindows* registrar);
  ~StyleBridge();

  StyleBridge(const StyleBridge&) = delete;
  StyleBridge& operator=(const StyleBridge&) = delete;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::optional<LRESULT> HandleWindowProc(HWND hwnd,
                                          UINT message,
                                          WPARAM wparam,
                                          LPARAM lparam);

  AppearanceSnapshot ReadAppearanceSnapshot() const;
  flutter::EncodableMap BuildAppearanceMap(
      const AppearanceSnapshot& snapshot) const;
  void UpdateDwmDarkMode(HWND hwnd, bool is_dark) const;
  void EmitAppearanceIfChanged(HWND hwnd);

  flutter::PluginRegistrarWindows* registrar_ = nullptr;
  int window_proc_id_ = -1;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;

  bool has_emitted_ = false;
  AppearanceSnapshot last_snapshot_{};
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_STYLE_STYLE_BRIDGE_H_
