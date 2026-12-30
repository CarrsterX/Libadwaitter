#ifndef FLUTTER_PLUGIN_LIBADWAITTER_PLUGIN_C_API_H_
#define FLUTTER_PLUGIN_LIBADWAITTER_PLUGIN_C_API_H_

#include <flutter_plugin_registrar.h>
#include <flutter_windows.h>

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

// Optional: supplies the host FlutterDesktopEngineRef so Libadwaitter can
// create native secondary Win32 windows using public flutter_windows.h APIs
// (FlutterDesktopEngineCreateViewController) without depending on private
// Flutter Dart windowing internals.
FLUTTER_PLUGIN_EXPORT void LibadwaitterPluginCApiSetWindowsEngine(
    FlutterDesktopEngineRef engine);

#if defined(__cplusplus)
}  // extern "C"
#endif

#endif  // FLUTTER_PLUGIN_LIBADWAITTER_PLUGIN_C_API_H_
