#ifndef LIBADWAITTER_ICONS_ICONS_BRIDGE_H_
#define LIBADWAITTER_ICONS_ICONS_BRIDGE_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>

#include <memory>

namespace libadwaitter {

/// Native Windows implementation of the `libadwaitter/icons` method channel.
///
/// Resolves shell file/extension icons (`IShellItemImageFactory` /
/// `SHGetFileInfoW`) and common stock icons (`SHGetStockIconInfo`) to PNG bytes
/// via WIC (`windowscodecs.lib`).
class IconsBridge {
 public:
  explicit IconsBridge(flutter::PluginRegistrarWindows* registrar);
  ~IconsBridge();

  IconsBridge(const IconsBridge&) = delete;
  IconsBridge& operator=(const IconsBridge&) = delete;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_ICONS_ICONS_BRIDGE_H_
