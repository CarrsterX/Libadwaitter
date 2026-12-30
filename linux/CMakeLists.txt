cmake_minimum_required(VERSION 3.10)

set(PROJECT_NAME "libadwaitter")
project(${PROJECT_NAME} LANGUAGES CXX)

set(PLUGIN_NAME "libadwaitter_plugin")

add_library(${PLUGIN_NAME} SHARED
  "src/libadwaitter_plugin.cc"
  "src/common/portal_result.cc"
  "src/common/sandbox_env.cc"
  "src/window/window_bridge.cc"
  "src/window/wayland_icon.cc"
  "src/settings/settings_bridge.cc"
  "src/style/style_bridge.cc"
  "src/portal/portal_bridge.cc"
  "src/polkit/polkit_bridge.cc"
  "src/process/process_bridge.cc"
  "src/pty/pty_bridge.cc"
  "src/emoji/emoji_bridge.cc"
  "src/media/mpris_bridge.cc"
  "src/tray/tray_bridge.cc"
  "src/dnd/dnd_bridge.cc"
  "src/file_actions/file_actions_bridge.cc"
  "src/text_actions/text_actions_bridge.cc"
)

apply_standard_settings(${PLUGIN_NAME})

if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|AMD64)$")
  target_compile_options(${PLUGIN_NAME} PRIVATE -march=x86-64 -mtune=generic)
endif()

set_target_properties(${PLUGIN_NAME} PROPERTIES
  CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)

target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_include_directories(${PLUGIN_NAME} PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}/include"
  "${CMAKE_CURRENT_SOURCE_DIR}/src")

find_package(PkgConfig REQUIRED)
find_library(UTIL_LIBRARY util)

target_link_libraries(${PLUGIN_NAME} PRIVATE flutter)
target_link_libraries(${PLUGIN_NAME} PRIVATE PkgConfig::GTK)
if(UTIL_LIBRARY)
  target_link_libraries(${PLUGIN_NAME} PRIVATE ${UTIL_LIBRARY})
endif()

pkg_check_modules(WAYLAND_CLIENT IMPORTED_TARGET wayland-client)
if(WAYLAND_CLIENT_FOUND)
  target_compile_definitions(${PLUGIN_NAME} PRIVATE HAVE_WAYLAND_CLIENT=1)
  target_link_libraries(${PLUGIN_NAME} PRIVATE PkgConfig::WAYLAND_CLIENT ${CMAKE_DL_LIBS})
endif()

set(libadwaitter_bundled_libraries
  ""
  PARENT_SCOPE
)
