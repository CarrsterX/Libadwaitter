#ifndef LIBADWAITTER_WINDOW_WINDOW_BRIDGE_H_
#define LIBADWAITTER_WINDOW_WINDOW_BRIDGE_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter_windows.h>
#include <windows.h>

#include <cstdint>
#include <memory>
#include <optional>
#include <string>
#include <unordered_map>

namespace libadwaitter {

/// Native Windows implementation of the `libadwaitter/window` method channel.
///
/// Configures both the primary host Win32 window and secondary multi-window
/// HWND instances created via public `flutter_windows.h` APIs
/// (`FlutterDesktopEngineCreateViewController`) for frameless DWM client-side
/// decorations (preserving native Windows 10/11 borders, rounded corners, drop
/// shadows, and Aero Snap) and handles close, minimize, maximize, fullscreen,
/// window move dragging, and edge resize dragging per `viewId`.
class WindowBridge {
 public:
  explicit WindowBridge(flutter::PluginRegistrarWindows* registrar);
  ~WindowBridge();

  WindowBridge(const WindowBridge&) = delete;
  WindowBridge& operator=(const WindowBridge&) = delete;

  /// Supplies the host [FlutterDesktopEngineRef] used to spawn native
  /// secondary Win32 windows without private Flutter APIs or `WH_CBT` hooks.
  static void SetWindowsEngine(FlutterDesktopEngineRef engine);

 private:
  struct WindowEntry {
    WindowBridge* bridge = nullptr;
    int64_t view_id = 0;
    HWND hwnd = nullptr;
    HWND view_hwnd = nullptr;
    FlutterDesktopViewControllerRef view_controller = nullptr;
    bool is_sub_window = false;
    bool frameless_applied = false;
    bool wake_frame_timer_active = false;
    bool ensure_visible_timer_active = false;
    bool initial_placement_applied = false;
    bool initial_show_focus_applied = false;
    bool restore_maximized_on_show = false;
    bool pending_maximized_restore = false;
    bool has_normal_rect = false;
    RECT last_normal_rect{};
    bool has_min_size = false;
    LONG min_width = 0;
    LONG min_height = 0;
    bool has_max_size = false;
    LONG max_width = 0;
    LONG max_height = 0;
    bool is_fullscreen = false;
    WINDOWPLACEMENT saved_placement{};
    LONG_PTR saved_style = 0;
    LONG_PTR saved_ex_style = 0;
    bool has_emitted_state = false;
    bool last_maximized = false;
    bool last_fullscreen = false;
    bool last_hidden = false;
    bool has_emitted_active = false;
    bool last_active = true;
    bool view_subclass_attached = false;
    bool hover_monitor_timer_active = false;
    HWND hover_monitor_hwnd = nullptr;
    bool has_maximize_button_rect = false;
    RECT maximize_button_rect{};
    bool maximize_button_hovered = false;
    bool maximize_button_pressed = false;
  };

  struct PopupEntry {
    WindowBridge* bridge = nullptr;
    int64_t view_id = 0;
    HWND hwnd = nullptr;
    HWND view_hwnd = nullptr;
    FlutterDesktopViewControllerRef view_controller = nullptr;
  };

  static LRESULT CALLBACK SubWindowSubclassProc(HWND hwnd,
                                                UINT message,
                                                WPARAM wparam,
                                                LPARAM lparam,
                                                UINT_PTR uIdSubclass,
                                                DWORD_PTR dwRefData);
  static LRESULT CALLBACK PopupWindowSubclassProc(HWND hwnd,
                                                  UINT message,
                                                  WPARAM wparam,
                                                  LPARAM lparam,
                                                  UINT_PTR uIdSubclass,
                                                  DWORD_PTR dwRefData);
  static LRESULT CALLBACK ViewSubclassProc(HWND hwnd,
                                           UINT message,
                                           WPARAM wparam,
                                           LPARAM lparam,
                                           UINT_PTR uIdSubclass,
                                           DWORD_PTR dwRefData);

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleCreateSubWindow(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleCreatePopupWindow(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::optional<LRESULT> HandleEntryWindowProc(WindowEntry& entry,
                                               HWND hwnd,
                                               UINT message,
                                               WPARAM wparam,
                                               LPARAM lparam);

  WindowEntry* ResolveWindowEntry(int64_t view_id);
  void DetachSubWindow(int64_t view_id);
  void DestroySubWindowEntry(int64_t view_id);
  void DetachPopupWindow(int64_t view_id);
  void DestroyPopupWindowEntry(int64_t view_id);
  void EnsureFramelessStyle(WindowEntry& entry, bool apply_frame_pos = true);
  bool ComputePrimaryWindowRect(HWND hwnd,
                                LONG* out_x,
                                LONG* out_y,
                                LONG* out_w,
                                LONG* out_h,
                                bool* out_maximized) const;
  void RestoreOrCenterPrimaryWindow(WindowEntry& entry,
                                    bool defer_set_window_pos = false,
                                    LONG* out_x = nullptr,
                                    LONG* out_y = nullptr,
                                    LONG* out_w = nullptr,
                                    LONG* out_h = nullptr,
                                    bool* out_has_rect = nullptr);
  void UpdateNormalRect(WindowEntry& entry);
  void SavePrimaryWindowPlacement(const WindowEntry& entry) const;
  void ApplyDwmAttributes(HWND hwnd) const;
  void SetFullscreen(WindowEntry& entry, bool fullscreen);
  void ReleasePointerForNativeDrag(const WindowEntry& entry) const;
  void NotifyWindowStateChanged(WindowEntry& entry, bool is_hidden);
  void NotifyWindowActiveChanged(WindowEntry& entry, bool is_active);
  void NotifySubWindowCloseRequested(int64_t view_id);
  void NotifySubWindowDestroyed(int64_t view_id);
  void NotifyPopupDestroyed(int64_t view_id);
  void NotifyPopupPlacementChanged(int64_t view_id,
                                   double offset_x,
                                   double offset_y);
  HWND ResolveViewHwnd(WindowEntry& entry);
  void EnsureViewSubclass(WindowEntry& entry);
  bool IsPointInMaximizeButton(const WindowEntry& entry,
                               LPARAM screen_lparam) const;
  void UpdateMaximizeButtonHover(WindowEntry& entry);
  void StopHoverMonitorTimer(WindowEntry& entry);
  void SetMaximizeButtonState(WindowEntry& entry, bool hovered, bool pressed);

  flutter::PluginRegistrarWindows* registrar_ = nullptr;
  int window_proc_id_ = -1;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::unordered_map<int64_t, std::unique_ptr<WindowEntry>> windows_;
  std::unordered_map<int64_t, std::unique_ptr<PopupEntry>> popups_;
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_WINDOW_WINDOW_BRIDGE_H_
