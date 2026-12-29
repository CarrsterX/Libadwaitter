#ifndef LIBADWAITTER_WINDOWS_SRC_PTY_PTY_BRIDGE_H_
#define LIBADWAITTER_WINDOWS_SRC_PTY_PTY_BRIDGE_H_

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>

#include <windows.h>

#include <atomic>
#include <condition_variable>
#include <deque>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <thread>
#include <vector>

namespace libadwaitter {

class PtyBridge {
 public:
  static constexpr UINT kPtyEventMessage = WM_APP + 0x4151;

  struct PtyEvent {
    enum class Type { kData, kExit };
    Type type = Type::kData;
    int session_id = 0;
    std::string data;
    int exit_code = 0;
  };

  struct EventSharedState {
    std::atomic<bool> alive{true};
    std::atomic<HWND> notify_hwnd{nullptr};
    std::atomic<bool> message_posted{false};
    std::mutex mutex;
    std::vector<PtyEvent> events;
  };

  explicit PtyBridge(flutter::PluginRegistrarWindows* registrar);
  ~PtyBridge();

  PtyBridge(const PtyBridge&) = delete;
  PtyBridge& operator=(const PtyBridge&) = delete;

 private:
  struct Session {
    int id = 0;
    HPCON hpc = nullptr;
    HANDLE input_write = nullptr;
    HANDLE output_read = nullptr;
    HANDLE process_handle = nullptr;
    HANDLE thread_handle = nullptr;
    HANDLE job_handle = nullptr;
    std::atomic<bool> closed{false};
    std::mutex write_mutex;
    std::condition_variable write_cv;
    std::deque<std::string> write_queue;
    size_t write_queued_bytes = 0;
    std::thread writer_thread;
    std::thread reader_thread;
  };

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleStart(
      const flutter::EncodableMap* args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void HandleWrite(const flutter::EncodableMap* args);
  void HandleResize(const flutter::EncodableMap* args);
  void HandleKill(const flutter::EncodableMap* args);
  void CleanupSession(std::unique_ptr<Session> session);

  std::optional<LRESULT> HandleWindowProc(HWND hwnd,
                                          UINT message,
                                          WPARAM wparam,
                                          LPARAM lparam);
  HWND ResolveTopLevelWindow();
  void DispatchPendingEvents();

  flutter::PluginRegistrarWindows* registrar_ = nullptr;
  HWND view_hwnd_ = nullptr;
  HWND top_level_hwnd_ = nullptr;
  int window_proc_id_ = -1;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::shared_ptr<EventSharedState> shared_state_;
  std::mutex sessions_mutex_;
  std::map<int, std::unique_ptr<Session>> sessions_;
  int next_session_id_ = 1;
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_WINDOWS_SRC_PTY_PTY_BRIDGE_H_
