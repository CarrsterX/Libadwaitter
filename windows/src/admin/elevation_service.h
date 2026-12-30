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

/// Asynchronous Windows UAC elevation (`ShellExecuteExW(runas)`) and streaming
/// background process execution service backing `libadwaitter/portal`.
class ElevationService {
 public:
  static constexpr UINT kAdminTaskCompleteMessage = WM_APP + 0x4150;
  static constexpr UINT kProcessEventMessage = WM_APP + 0x4151;

  struct CompletedPortalTask {
    uint64_t request_id = 0;
    flutter::EncodableMap reply;
  };

  struct ActiveProcessControl {
    std::atomic<bool> cancelled{false};
    std::mutex handle_mutex;
    HANDLE process_handle = nullptr;
  };

  struct SharedState {
    std::atomic<bool> alive{true};
    std::atomic<HWND> notify_hwnd{nullptr};
    std::mutex mutex;
    std::vector<CompletedPortalTask> completed;
    std::vector<flutter::EncodableMap> process_events;
  };

  ElevationService();
  ~ElevationService();

  ElevationService(const ElevationService&) = delete;
  ElevationService& operator=(const ElevationService&) = delete;

  /// Updates the top-level window receiving completion notifications.
  void SetNotifyWindow(HWND hwnd);

  /// Resolves completed background tasks on the Flutter UI thread.
  void DispatchCompletedTasks();

  /// Forwards queued streaming process events on the Flutter UI thread.
  void DispatchProcessEvents(
      flutter::MethodChannel<flutter::EncodableValue>* channel);

  /// Checks whether Windows UAC elevation is supported in this environment.
  void CheckElevationSupport(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  /// Checks or interactively prompts for Windows administrator elevation (UAC).
  void RequestAdminAuthorization(
      HWND parent_hwnd,
      bool allow_user_interaction,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  /// Starts [executable] with [arguments] elevated as administrator via UAC
  /// and streams stdout/stderr chunks via `onProcessEvent`.
  void StartElevated(
      HWND parent_hwnd,
      const std::string& executable,
      const std::vector<std::string>& arguments,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  /// Starts [executable] with [arguments] as the current unprivileged user and
  /// streams stdout/stderr chunks via `onProcessEvent`.
  void StartCommand(
      const std::string& executable,
      const std::vector<std::string>& arguments,
      const std::string& working_directory,
      bool detached,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  /// Requests termination of an active streaming process session by [id].
  bool CancelProcess(const std::string& id);

 private:
  uint64_t TrackPendingResult(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  std::string AllocateProcessId();
  std::shared_ptr<ActiveProcessControl> RegisterActiveProcess(
      const std::string& id);
  void UnregisterActiveProcess(const std::string& id);

  std::shared_ptr<SharedState> shared_state_;
  uint64_t next_request_id_ = 1;
  uint64_t next_process_id_ = 1;
  std::mutex active_mutex_;
  std::unordered_map<std::string, std::shared_ptr<ActiveProcessControl>>
      active_processes_;
  std::unordered_map<uint64_t,
                     std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>>
      pending_results_;
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_ADMIN_ELEVATION_SERVICE_H_
