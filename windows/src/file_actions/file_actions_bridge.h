#ifndef LIBADWAITTER_FILE_ACTIONS_FILE_ACTIONS_BRIDGE_H_
#define LIBADWAITTER_FILE_ACTIONS_FILE_ACTIONS_BRIDGE_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>

#include <memory>

namespace libadwaitter {

/// Native Windows implementation of the `libadwaitter/file_actions` method
/// channel.
///
/// Provides "Open With…" app enumeration (`SHAssocEnumHandlers`), context-menu
/// shell action discovery (Registry `shell` verbs), terminal launching
/// (`wt.exe` / PowerShell / `cmd.exe`), and Explorer reveal
/// (`explorer.exe /select,`). Sharing uses the modern Windows 10/11 Share Sheet
/// via `AdwPortal.share` (`WinRT DataTransferManager`).
class FileActionsBridge {
 public:
  explicit FileActionsBridge(flutter::PluginRegistrarWindows* registrar);
  ~FileActionsBridge();

  FileActionsBridge(const FileActionsBridge&) = delete;
  FileActionsBridge& operator=(const FileActionsBridge&) = delete;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  flutter::PluginRegistrarWindows* registrar_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_FILE_ACTIONS_FILE_ACTIONS_BRIDGE_H_
