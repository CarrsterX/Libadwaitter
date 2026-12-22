cmake_minimum_required(VERSION 3.14)

set(PROJECT_NAME "libadwaitter")
project(${PROJECT_NAME} LANGUAGES CXX)

set(PLUGIN_NAME "libadwaitter_plugin")

add_library(${PLUGIN_NAME} SHARED
  "src/libadwaitter_plugin_c_api.cpp"
  "src/libadwaitter_plugin.cpp"
  "src/admin/elevation_service.cpp"
  "src/dnd/dnd_bridge.cpp"
  "src/emoji/emoji_bridge.cpp"
  "src/file_actions/file_actions_bridge.cpp"
  "src/media/smtc_bridge.cpp"
  "src/portal/notification_service.cpp"
  "src/portal/portal_bridge.cpp"
  "src/portal/share_service.cpp"
  "src/portal/system_portal_service.cpp"
  "src/process/process_runner.cpp"
  "src/pty/pty_bridge.cpp"
  "src/settings/settings_bridge.cpp"
  "src/style/style_bridge.cpp"
  "src/tray/tray_bridge.cpp"
  "src/window/window_bridge.cpp"
)

apply_standard_settings(${PLUGIN_NAME})

set_target_properties(${PLUGIN_NAME} PROPERTIES
  CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL NOMINMAX)

target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_include_directories(${PLUGIN_NAME} PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}/include"
  "${CMAKE_CURRENT_SOURCE_DIR}/src")

target_link_libraries(${PLUGIN_NAME} PRIVATE
  flutter
  flutter_wrapper_plugin
  advapi32.lib
  dwmapi.lib
  comctl32.lib
  gdi32.lib
  ole32.lib
  propsys.lib
  runtimeobject.lib
  shell32.lib
  shlwapi.lib
  windowscodecs.lib)

set(libadwaitter_bundled_libraries
  ""
  PARENT_SCOPE
)
