#ifndef LIBADWAITTER_ADMIN_ELEVATION_SERVICE_H_
#define LIBADWAITTER_ADMIN_ELEVATION_SERVICE_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <atomic>
#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

namespace libadwaitter {

/// Asynchronous Windows UAC elevation (`ShellExecuteExW(runas)`) and background
/// process execution service backing `libadwaitter/portal`.
class ElevationService {
 public:
  static constexpr UINT kAdminTaskCompleteMessage = WM_APP + 0x4150;

  struct CompletedPortalTask {
    uint64_t request_id = 0;
    flutter::EncodableMap reply;
  };

  struct SharedState {
    std::atomic<bool> alive{true};
    std::atomic<HWND> notify_hwnd{nullptr};
    std::mutex mutex;
    std::vector<CompletedPortalTask> completed;
  };

  ElevationService();
  ~ElevationService();

  ElevationService(const ElevationService&) = delete;
  ElevationService& operator=(const ElevationService&) = delete;

  /// Updates the top-level window receiving completion notifications.
  void SetNotifyWindow(HWND hwnd);

  /// Resolves completed background tasks on the Flutter UI thread.
  void DispatchCompletedTasks();

  /// Checks or interactively prompts for Windows administrator elevation (UAC).
  void RequestAdminAuthorization(
      HWND parent_hwnd,
      bool allow_user_interaction,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  /// Executes [executable] with [arguments] elevated as administrator via UAC.
  void RunElevated(
      HWND parent_hwnd,
      const std::string& executable,
      const std::vector<std::string>& arguments,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  /// Executes [executable] with [arguments] as the current unprivileged user.
  void RunCommand(
      const std::string& executable,
      const std::vector<std::string>& arguments,
      const std::string& working_directory,
      bool detached,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

 private:
  uint64_t TrackPendingResult(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::shared_ptr<SharedState> shared_state_;
  uint64_t next_request_id_ = 1;
  std::unordered_map<uint64_t,
                     std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>>
      pending_results_;
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_ADMIN_ELEVATION_SERVICE_H_
