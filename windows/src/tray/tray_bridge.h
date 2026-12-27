#pragma once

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

/// Native Windows System Tray bridge (`libadwaitter/tray`) using
/// `Shell_NotifyIconW`, Win32 `CreatePopupMenu` context menus, and `WM_CLOSE`
/// hide-to-tray interception.
class TrayBridge {
 public:
  explicit TrayBridge(flutter::PluginRegistrarWindows* registrar);
  ~TrayBridge();

  TrayBridge(const TrayBridge&) = delete;
  TrayBridge& operator=(const TrayBridge&) = delete;

 private:
  struct TrayMenuItem {
    std::string id;
    std::string label;
    bool enabled = true;
    bool is_separator = false;
  };

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::optional<LRESULT> HandleWindowProc(HWND hwnd,
                                          UINT message,
                                          WPARAM wparam,
                                          LPARAM lparam);

  HWND ResolveMainWindow();
  bool AddOrUpdateTrayIcon(bool modify_existing);
  void RemoveTrayIcon();
  void DestroyTrayIcon();
  HICON ResolveTrayIcon(const std::string& icon_name);

  bool ShowMainWindow();
  bool HideMainWindow();
  void ShowContextMenu();
  void EmitTrayEvent(const std::string& event_name,
                     const std::string& item_id = std::string());

  static std::vector<TrayMenuItem> ParseMenuItems(
      const flutter::EncodableValue* args);

  flutter::PluginRegistrarWindows* registrar_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  int window_proc_id_ = -1;

  HWND main_window_ = nullptr;
  UINT taskbar_created_msg_ = 0;
  HICON tray_icon_ = nullptr;
  bool owns_tray_icon_ = false;
  bool tray_active_ = false;
  bool hide_on_close_ = false;
  bool window_hidden_ = false;

  std::wstring tooltip_;
  std::string current_icon_name_;
  std::vector<TrayMenuItem> menu_items_;
  std::shared_ptr<std::atomic<bool>> alive_ =
      std::make_shared<std::atomic<bool>>(true);
};

}  // namespace libadwaitter
