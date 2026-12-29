#ifndef FLUTTER_PLUGIN_LIBADWAITTER_PLUGIN_C_API_H_
#define FLUTTER_PLUGIN_LIBADWAITTER_PLUGIN_C_API_H_

#include <flutter_plugin_registrar.h>
#include <stdbool.h>
#include <stdint.h>

#ifdef FLUTTER_PLUGIN_IMPL
#define FLUTTER_PLUGIN_EXPORT __declspec(dllexport)
#else
#define FLUTTER_PLUGIN_EXPORT __declspec(dllimport)
#endif

#if defined(__cplusplus)
extern "C" {
#endif

FLUTTER_PLUGIN_EXPORT void LibadwaitterPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar);

FLUTTER_PLUGIN_EXPORT void LibadwaitterBeginSubWindowCreate(
    int64_t parent_view_id,
    int32_t initial_position,
    bool has_custom_pos,
    double custom_x,
    double custom_y,
    double requested_width,
    double requested_height);

FLUTTER_PLUGIN_EXPORT void LibadwaitterEndSubWindowCreate(void);

#if defined(__cplusplus)
}  // extern "C"
#endif

#endif  // FLUTTER_PLUGIN_LIBADWAITTER_PLUGIN_C_API_H_
