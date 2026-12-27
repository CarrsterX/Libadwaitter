#pragma once

#include <windows.h>

#include <cstdint>
#include <map>
#include <string>
#include <vector>

namespace libadwaitter {

enum class PortalDialogStatus {
  kGranted,
  kCancelled,
  kError,
};

/// Implements secondary desktop portal methods on Windows (`openUri`,
/// `openFiles`, `saveFile`, `requestBackground`, `requestCamera`,
/// `takeScreenshot`, `inhibit`, `uninhibit`).
class SystemPortalService {
 public:
  SystemPortalService() = default;
  ~SystemPortalService();

  SystemPortalService(const SystemPortalService&) = delete;
  SystemPortalService& operator=(const SystemPortalService&) = delete;

  bool OpenUri(HWND owner, const std::string& uri, std::string* error_out);

  PortalDialogStatus OpenFiles(HWND owner,
                               const std::string& title,
                               bool multiple,
                               bool directory,
                               std::vector<std::string>* paths_out,
                               std::string* error_out);

  PortalDialogStatus SaveFile(HWND owner,
                              const std::string& title,
                              const std::string& current_name,
                              std::string* path_out,
                              std::string* error_out);

  bool RequestBackground(bool autostart, std::string* error_out);

  bool CheckCameraPermission(bool* granted_out, std::string* error_out);

  PortalDialogStatus TakeScreenshot(HWND owner,
                                    bool interactive,
                                    std::string* uri_out,
                                    std::string* error_out);

  std::string Inhibit(HWND owner,
                      const std::string& reason,
                      bool idle,
                      bool suspend,
                      bool logout);

  bool Uninhibit(HWND owner, const std::string& handle);

  void ClearInhibits(HWND owner);

 private:
  struct InhibitEntry {
    bool idle = false;
    bool suspend = false;
    bool logout = false;
    std::wstring reason;
  };

  void ApplyInhibitState(HWND owner);

  std::map<std::string, InhibitEntry> inhibits_;
  uint64_t next_inhibit_id_ = 1;
  bool shutdown_blocked_ = false;
};

}  // namespace libadwaitter
