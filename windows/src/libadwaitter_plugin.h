#ifndef LIBADWAITTER_PLUGIN_H_
#define LIBADWAITTER_PLUGIN_H_

#include <flutter/plugin_registrar_windows.h>

#include <memory>

#include "dnd/dnd_bridge.h"
#include "file_actions/file_actions_bridge.h"
#include "media/smtc_bridge.h"
#include "portal/portal_bridge.h"
#include "pty/pty_bridge.h"
#include "settings/settings_bridge.h"
#include "style/style_bridge.h"
#include "tray/tray_bridge.h"
#include "window/window_bridge.h"

namespace libadwaitter {

/// Root Windows plugin orchestrating feature-driven native bridges.
class LibadwaitterPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows* registrar);

  explicit LibadwaitterPlugin(flutter::PluginRegistrarWindows* registrar);
  ~LibadwaitterPlugin() override;

  LibadwaitterPlugin(const LibadwaitterPlugin&) = delete;
  LibadwaitterPlugin& operator=(const LibadwaitterPlugin&) = delete;

 private:
  std::unique_ptr<WindowBridge> window_bridge_;
  std::unique_ptr<StyleBridge> style_bridge_;
  std::unique_ptr<SettingsBridge> settings_bridge_;
  std::unique_ptr<PortalBridge> portal_bridge_;
  std::unique_ptr<SmtcBridge> smtc_bridge_;
  std::unique_ptr<DndBridge> dnd_bridge_;
  std::unique_ptr<FileActionsBridge> file_actions_bridge_;
  std::unique_ptr<TrayBridge> tray_bridge_;
  std::unique_ptr<PtyBridge> pty_bridge_;
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_PLUGIN_H_
