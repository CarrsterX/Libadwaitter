#include "libadwaitter/libadwaitter_plugin_c_api.h"

#include <flutter/plugin_registrar_windows.h>

#include "libadwaitter_plugin.h"

void LibadwaitterPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  libadwaitter::LibadwaitterPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}
