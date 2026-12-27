#ifndef LIBADWAITTER_SETTINGS_SETTINGS_BRIDGE_H_
#define LIBADWAITTER_SETTINGS_SETTINGS_BRIDGE_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <windows.h>

#include <atomic>
#include <memory>
#include <optional>
#include <string>
#include <vector>

namespace libadwaitter {

/// Native Windows implementation of the `libadwaitter/settings` method channel.
///
/// Queries Windows animation preferences (`SPI_GETCLIENTAREAANIMATION`) and
/// scrollbar visibility (`DynamicScrollbars`), and emits live change events
/// when `WM_SETTINGCHANGE` is received.
class SettingsBridge {
 public:
  struct AnimationSnapshot {
    bool enable_animations = true;
    double duration_factor = 1.0;
    std::string desktop = "Windows";

    bool operator==(const AnimationSnapshot& other) const {
      return enable_animations == other.enable_animations &&
             duration_factor == other.duration_factor &&
             desktop == other.desktop;
    }

    bool operator!=(const AnimationSnapshot& other) const {
      return !(*this == other);
    }
  };

  struct AccessibilitySnapshot {
    bool overlay_scrolling = true;

    bool operator==(const AccessibilitySnapshot& other) const {
      return overlay_scrolling == other.overlay_scrolling;
    }

    bool operator!=(const AccessibilitySnapshot& other) const {
      return !(*this == other);
    }
  };

  explicit SettingsBridge(flutter::PluginRegistrarWindows* registrar);
  ~SettingsBridge();

  SettingsBridge(const SettingsBridge&) = delete;
  SettingsBridge& operator=(const SettingsBridge&) = delete;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::optional<LRESULT> HandleWindowProc(HWND hwnd,
                                          UINT message,
                                          WPARAM wparam,
                                          LPARAM lparam);

  AnimationSnapshot ReadAnimationSnapshot() const;
  AccessibilitySnapshot ReadAccessibilitySnapshot() const;

  flutter::EncodableMap BuildAnimationMap(
      const AnimationSnapshot& snapshot) const;
  flutter::EncodableMap BuildAccessibilityMap(
      const AccessibilitySnapshot& snapshot) const;

  void EmitIfChanged();

  struct RegistryWatcher {
    HKEY hkey = nullptr;
    HANDLE event_handle = nullptr;
    HANDLE wait_handle = nullptr;
    bool watch_subtree = false;
    std::atomic<bool> dirty{false};
    SettingsBridge* owner = nullptr;
  };

  void StartRegistryWatcher(const wchar_t* subkey, bool watch_subtree);
  bool RearmDirtyRegistryWatchers();
  void StopRegistryWatchers();
  static VOID CALLBACK OnRegistryChangedCallback(PVOID context,
                                                 BOOLEAN timed_out);

  flutter::PluginRegistrarWindows* registrar_ = nullptr;
  int window_proc_id_ = -1;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::atomic<HWND> target_hwnd_{nullptr};
  std::vector<std::unique_ptr<RegistryWatcher>> watchers_;

  bool has_emitted_animation_ = false;
  AnimationSnapshot last_animation_snapshot_{};
  bool has_emitted_a11y_ = false;
  AccessibilitySnapshot last_a11y_snapshot_{};
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_SETTINGS_SETTINGS_BRIDGE_H_
