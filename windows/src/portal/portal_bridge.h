#ifndef LIBADWAITTER_PORTAL_PORTAL_BRIDGE_H_
#define LIBADWAITTER_PORTAL_PORTAL_BRIDGE_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <windows.h>

#include <atomic>
#include <memory>
#include <optional>

#include "admin/elevation_service.h"
#include "emoji/emoji_bridge.h"
#include "portal/notification_service.h"
#include "portal/share_service.h"
#include "portal/system_portal_service.h"

namespace libadwaitter {

/// Native Windows implementation of the `libadwaitter/portal` method channel.
///
/// Implements interactive system notifications via [NotificationService],
/// native Windows Share Sheet via [ShareService], Windows Emoji Panel via
/// [EmojiBridge], and Windows UAC / command execution via [ElevationService].
class PortalBridge {
 public:
  explicit PortalBridge(flutter::PluginRegistrarWindows* registrar);
  ~PortalBridge();

  PortalBridge(const PortalBridge&) = delete;
  PortalBridge& operator=(const PortalBridge&) = delete;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::optional<LRESULT> HandleWindowProc(HWND hwnd,
                                          UINT message,
                                          WPARAM wparam,
                                          LPARAM lparam);

  void ResolveNotifyWindow();
  void DispatchPendingNotificationEvents(HWND hwnd);

  flutter::PluginRegistrarWindows* registrar_ = nullptr;
  HWND view_hwnd_ = nullptr;
  HWND top_level_hwnd_ = nullptr;
  int window_proc_id_ = -1;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::unique_ptr<NotificationService> notifications_;
  std::unique_ptr<ShareService> share_;
  std::unique_ptr<EmojiBridge> emoji_;
  std::unique_ptr<ElevationService> elevation_;
  std::shared_ptr<SystemPortalService> system_portal_;
  std::shared_ptr<std::atomic<bool>> alive_ =
      std::make_shared<std::atomic<bool>>(true);
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_PORTAL_PORTAL_BRIDGE_H_
