#include "libadwaitter/libadwaitter_plugin_c_api.h"

#include <flutter/plugin_registrar_windows.h>

#include "libadwaitter_plugin.h"
#include "window/window_bridge.h"

void LibadwaitterPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  libadwaitter::LibadwaitterPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}

void LibadwaitterBeginSubWindowCreate(int64_t parent_view_id,
                                      int32_t initial_position,
                                      bool has_custom_pos,
                                      double custom_x,
                                      double custom_y,
                                      double requested_width,
                                      double requested_height) {
  libadwaitter::WindowBridge::BeginSubWindowCreate(
      parent_view_id, initial_position, has_custom_pos, custom_x, custom_y,
      requested_width, requested_height);
}

void LibadwaitterEndSubWindowCreate(void) {
  libadwaitter::WindowBridge::EndSubWindowCreate();
}
