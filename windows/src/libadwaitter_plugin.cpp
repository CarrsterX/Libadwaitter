#include "libadwaitter_plugin.h"

#include <memory>

namespace libadwaitter {

// static
void LibadwaitterPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrarWindows* registrar) {
  auto plugin = std::make_unique<LibadwaitterPlugin>(registrar);
  registrar->AddPlugin(std::move(plugin));
}

LibadwaitterPlugin::LibadwaitterPlugin(
    flutter::PluginRegistrarWindows* registrar)
    : window_bridge_(std::make_unique<WindowBridge>(registrar)),
      style_bridge_(std::make_unique<StyleBridge>(registrar)),
      settings_bridge_(std::make_unique<SettingsBridge>(registrar)),
      portal_bridge_(std::make_unique<PortalBridge>(registrar)),
      smtc_bridge_(std::make_unique<SmtcBridge>(registrar)),
      dnd_bridge_(std::make_unique<DndBridge>(registrar)),
      file_actions_bridge_(std::make_unique<FileActionsBridge>(registrar)),
      tray_bridge_(std::make_unique<TrayBridge>(registrar)),
      pty_bridge_(std::make_unique<PtyBridge>(registrar)) {}

LibadwaitterPlugin::~LibadwaitterPlugin() = default;

}  // namespace libadwaitter
