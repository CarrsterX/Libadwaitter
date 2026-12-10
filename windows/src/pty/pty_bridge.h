#ifndef LIBADWAITTER_WINDOWS_SRC_PTY_PTY_BRIDGE_H_
#define LIBADWAITTER_WINDOWS_SRC_PTY_PTY_BRIDGE_H_

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>

#include <windows.h>

#include <atomic>
#include <map>
#include <memory>
#include <mutex>
#include <thread>

namespace libadwaitter {

class PtyBridge {
 public:
  explicit PtyBridge(flutter::PluginRegistrarWindows* registrar);
  ~PtyBridge();

 private:
  struct Session {
    int id = 0;
    HPCON hpc = nullptr;
    HANDLE input_write = nullptr;
    HANDLE output_read = nullptr;
    HANDLE process_handle = nullptr;
    HANDLE thread_handle = nullptr;
    std::atomic<bool> closed{false};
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

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::mutex sessions_mutex_;
  std::map<int, std::unique_ptr<Session>> sessions_;
  int next_session_id_ = 1;
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_WINDOWS_SRC_PTY_PTY_BRIDGE_H_
