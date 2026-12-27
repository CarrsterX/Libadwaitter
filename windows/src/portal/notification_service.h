#ifndef LIBADWAITTER_PORTAL_NOTIFICATION_SERVICE_H_
#define LIBADWAITTER_PORTAL_NOTIFICATION_SERVICE_H_

#include <windows.h>

#pragma warning(push)
#pragma warning(disable : 4265 4458)
#include <windows.ui.notifications.h>
#include <wrl.h>
#pragma warning(pop)

#include <atomic>
#include <deque>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

namespace libadwaitter {

/// Action button descriptor for a Windows Toast notification.
struct NotificationActionSpec {
  std::string id;
  std::string label;
};

/// Parameters used to construct and show a Windows Toast notification.
struct NotificationRequest {
  std::string id;
  std::string title;
  std::string body;
  std::string icon_name;
  std::string priority = "normal";
  std::string payload;
  std::vector<NotificationActionSpec> actions;
};

/// Queued notification click / button activation event emitted by WinRT.
struct NotificationActionEvent {
  std::string id;
  std::string action_id;
  std::string payload;
};

/// Windows 10/11 Action Center Toast Notification manager using WRL.
///
/// Registers a per-executable AppUserModelID automatically on first use, posts
/// interactive `ToastGeneric` XML notifications, supports withdrawal by ID, and
/// marshals WinRT `Activated` callbacks onto the host window's UI thread.
class NotificationService {
 public:
  static constexpr UINT kNotificationActionMessage = WM_APP + 0x414E;

  NotificationService();
  ~NotificationService();

  NotificationService(const NotificationService&) = delete;
  NotificationService& operator=(const NotificationService&) = delete;

  void SetNotifyWindow(HWND hwnd);
  std::vector<NotificationActionEvent> TakePendingEvents();

  bool CheckNotificationPermission(bool* granted, std::string* error_out);
  bool SendNotification(const NotificationRequest& request,
                        std::string* error_out);
  bool WithdrawNotification(const std::string& id, std::string* error_out);

 private:
  struct ActivationSharedState {
    std::atomic<bool> alive{true};
    std::atomic<HWND> notify_hwnd{nullptr};
    std::mutex mutex;
    std::vector<NotificationActionEvent> events;
    std::vector<std::wstring> dismissed_tags;
  };

  void EnsureRoInitialized();
  void EnsureAumidRegistered();
  void RefreshAppIconRegistration();
  std::wstring ResolveToastLogoPath(const std::string& icon_name);
  bool EnsureNotifier(std::string* error_out);
  void PruneDismissedToasts();

  bool ro_attempt_done_ = false;
  bool ro_initialized_ = false;
  bool aumid_registered_ = false;
  bool has_icon_theme_state_ = false;
  bool last_icon_dark_mode_ = false;
  std::wstring aumid_;
  std::wstring exe_path_;
  std::wstring exe_dir_;
  std::wstring default_icon_png_path_;
  std::shared_ptr<ActivationSharedState> shared_state_;
  Microsoft::WRL::ComPtr<ABI::Windows::UI::Notifications::IToastNotifier>
      notifier_;
  std::unordered_map<
      std::wstring,
      Microsoft::WRL::ComPtr<
          ABI::Windows::UI::Notifications::IToastNotification>>
      active_toasts_;
  std::deque<std::wstring> toast_order_;
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_PORTAL_NOTIFICATION_SERVICE_H_
