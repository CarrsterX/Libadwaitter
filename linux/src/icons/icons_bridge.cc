#include "icons/icons_bridge.h"

#include <gdk-pixbuf/gdk-pixbuf.h>
#include <gdk/gdk.h>
#include <gio/gio.h>

#include <algorithm>
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

namespace {

const char* kIconsChannelName = "libadwaitter/icons";

static std::string ExtractString(FlValue* map, const char* key) {
  if (map == nullptr || fl_value_get_type(map) != FL_VALUE_TYPE_MAP) {
    return "";
  }
  FlValue* val = fl_value_lookup_string(map, key);
  if (val == nullptr || fl_value_get_type(val) != FL_VALUE_TYPE_STRING) {
    return "";
  }
  const char* str = fl_value_get_string(val);
  return str != nullptr ? std::string(str) : "";
}

static int64_t ExtractInt(FlValue* map, const char* key, int64_t fallback) {
  if (map == nullptr || fl_value_get_type(map) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue* val = fl_value_lookup_string(map, key);
  if (val == nullptr || fl_value_get_type(val) != FL_VALUE_TYPE_INT) {
    return fallback;
  }
  return fl_value_get_int(val);
}

static bool HasIntKey(FlValue* map, const char* key, int64_t* out_value) {
  if (map == nullptr || fl_value_get_type(map) != FL_VALUE_TYPE_MAP) {
    return false;
  }
  FlValue* val = fl_value_lookup_string(map, key);
  if (val == nullptr || fl_value_get_type(val) != FL_VALUE_TYPE_INT) {
    return false;
  }
  if (out_value != nullptr) {
    *out_value = fl_value_get_int(val);
  }
  return true;
}

static std::vector<std::string> ExtractStringList(FlValue* map,
                                                  const char* key) {
  std::vector<std::string> out;
  if (map == nullptr || fl_value_get_type(map) != FL_VALUE_TYPE_MAP) {
    return out;
  }
  FlValue* val = fl_value_lookup_string(map, key);
  if (val == nullptr || fl_value_get_type(val) != FL_VALUE_TYPE_LIST) {
    return out;
  }
  const size_t len = fl_value_get_length(val);
  out.reserve(len);
  for (size_t i = 0; i < len; ++i) {
    FlValue* item = fl_value_get_list_value(val, i);
    if (item != nullptr && fl_value_get_type(item) == FL_VALUE_TYPE_STRING) {
      const char* str = fl_value_get_string(item);
      if (str != nullptr && str[0] != '\0') {
        out.emplace_back(str);
      }
    }
  }
  return out;
}

static bool ExtractBool(FlValue* map, const char* key, bool fallback = false) {
  if (map == nullptr || fl_value_get_type(map) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue* val = fl_value_lookup_string(map, key);
  if (val == nullptr || fl_value_get_type(val) != FL_VALUE_TYPE_BOOL) {
    return fallback;
  }
  return fl_value_get_bool(val);
}

static std::string ToNativePath(const std::string& path_or_uri) {
  if (path_or_uri.rfind("file://", 0) == 0) {
    g_autofree gchar* filename =
        g_filename_from_uri(path_or_uri.c_str(), nullptr, nullptr);
    if (filename != nullptr) {
      return std::string(filename);
    }
  }
  return path_or_uri;
}

static std::string GetCurrentIconThemeName() {
  GtkSettings* settings = gtk_settings_get_default();
  if (settings == nullptr) {
    return "";
  }
  g_autofree gchar* name = nullptr;
  g_object_get(settings, "gtk-icon-theme-name", &name, nullptr);
  return name != nullptr ? std::string(name) : "";
}

static FlValue* EncodePixbufToPngValue(GdkPixbuf* pixbuf) {
  if (pixbuf == nullptr) {
    return nullptr;
  }
  g_autofree gchar* buffer = nullptr;
  gsize buffer_size = 0;
  g_autoptr(GError) error = nullptr;
  // Use compression=0 to avoid expensive zlib compression on the GTK main
  // thread; PNG bytes stay valid for Flutter Image.memory and decode faster.
  if (!gdk_pixbuf_save_to_buffer(pixbuf, &buffer, &buffer_size, "png", &error,
                                 "compression", "0", nullptr) ||
      buffer == nullptr || buffer_size == 0) {
    return nullptr;
  }
  return fl_value_new_uint8_list(
      reinterpret_cast<const uint8_t*>(buffer), buffer_size);
}

static GdkPixbuf* LoadPixbufFromIconInfo(GtkIconInfo* info,
                                         bool has_color,
                                         int64_t argb_color,
                                         bool* out_is_symbolic = nullptr) {
  if (info == nullptr) {
    return nullptr;
  }
  g_autoptr(GError) error = nullptr;
  const gboolean is_sym = gtk_icon_info_is_symbolic(info);
  if (out_is_symbolic != nullptr) {
    *out_is_symbolic = (is_sym == TRUE);
  }
  if (is_sym) {
    const uint32_t c =
        has_color ? static_cast<uint32_t>(argb_color) : 0xFFFFFFFFu;
    GdkRGBA rgba = {
        ((c >> 16) & 0xFF) / 255.0,
        ((c >> 8) & 0xFF) / 255.0,
        (c & 0xFF) / 255.0,
        ((c >> 24) & 0xFF) / 255.0,
    };
    gboolean was_symbolic = FALSE;
    GdkPixbuf* pixbuf = gtk_icon_info_load_symbolic(
        info, &rgba, nullptr, nullptr, nullptr, &was_symbolic, &error);
    if (pixbuf != nullptr) {
      if (out_is_symbolic != nullptr) {
        *out_is_symbolic = (was_symbolic == TRUE);
      }
      return pixbuf;
    }
    g_clear_error(&error);
  }
  return gtk_icon_info_load_icon(info, &error);
}

static FlValue* ResolveNamedIcon(const std::string& name,
                                 const std::vector<std::string>& fallbacks,
                                 int size,
                                 int scale,
                                 bool has_color,
                                 int64_t argb_color) {
  if (name.empty() && fallbacks.empty()) {
    return nullptr;
  }
  GtkIconTheme* theme = gtk_icon_theme_get_default();
  if (theme == nullptr) {
    return nullptr;
  }
  const int safe_size = std::clamp(size, 8, 512);
  const int safe_scale = std::clamp(scale, 1, 4);
  const GtkIconLookupFlags flags = static_cast<GtkIconLookupFlags>(
      GTK_ICON_LOOKUP_USE_BUILTIN | GTK_ICON_LOOKUP_FORCE_SIZE);

  g_autoptr(GtkIconInfo) info = nullptr;
  if (!name.empty()) {
    info = gtk_icon_theme_lookup_icon_for_scale(
        theme, name.c_str(), safe_size, safe_scale, flags);
  }
  for (const std::string& fb : fallbacks) {
    if (info != nullptr) break;
    if (fb.empty()) continue;
    info = gtk_icon_theme_lookup_icon_for_scale(
        theme, fb.c_str(), safe_size, safe_scale, flags);
  }
  if (info == nullptr) {
    return nullptr;
  }
  bool is_symbolic = false;
  g_autoptr(GdkPixbuf) pixbuf =
      LoadPixbufFromIconInfo(info, has_color, argb_color, &is_symbolic);
  g_autoptr(FlValue) png = EncodePixbufToPngValue(pixbuf);
  if (png == nullptr) {
    return nullptr;
  }
  FlValue* result = fl_value_new_map();
  fl_value_set_string(result, "bytes", png);
  fl_value_set_string_take(result, "isSymbolic",
                           fl_value_new_bool(is_symbolic ? TRUE : FALSE));
  return result;
}

static FlValue* ResolveFileIcon(const std::string& path_or_uri,
                                bool is_directory,
                                bool has_is_directory,
                                int size,
                                int scale) {
  if (path_or_uri.empty()) {
    return nullptr;
  }
  GtkIconTheme* theme = gtk_icon_theme_get_default();
  if (theme == nullptr) {
    return nullptr;
  }
  const std::string native = ToNativePath(path_or_uri);
  std::string content_type;

  if (has_is_directory && is_directory) {
    content_type = "inode/directory";
  } else if (g_file_test(native.c_str(), G_FILE_TEST_IS_DIR)) {
    content_type = "inode/directory";
  } else {
    if (g_file_test(native.c_str(), G_FILE_TEST_EXISTS)) {
      g_autoptr(GFile) file = g_file_new_for_path(native.c_str());
      g_autoptr(GFileInfo) file_info = g_file_query_info(
          file, G_FILE_ATTRIBUTE_STANDARD_CONTENT_TYPE, G_FILE_QUERY_INFO_NONE,
          nullptr, nullptr);
      if (file_info != nullptr) {
        const char* ct = g_file_info_get_content_type(file_info);
        if (ct != nullptr && ct[0] != '\0') {
          content_type = ct;
        }
      }
    }
    if (content_type.empty()) {
      gboolean uncertain = FALSE;
      g_autofree gchar* guessed =
          g_content_type_guess(native.c_str(), nullptr, 0, &uncertain);
      if (guessed != nullptr && guessed[0] != '\0') {
        content_type = guessed;
      } else {
        content_type = "application/octet-stream";
      }
    }
  }

  g_autoptr(GIcon) icon = g_content_type_get_icon(content_type.c_str());
  if (icon == nullptr) {
    return nullptr;
  }
  const int safe_size = std::clamp(size, 8, 512);
  const int safe_scale = std::clamp(scale, 1, 4);
  const GtkIconLookupFlags flags = static_cast<GtkIconLookupFlags>(
      GTK_ICON_LOOKUP_USE_BUILTIN | GTK_ICON_LOOKUP_FORCE_SIZE);

  g_autoptr(GtkIconInfo) info = gtk_icon_theme_lookup_by_gicon_for_scale(
      theme, icon, safe_size, safe_scale, flags);
  if (info == nullptr) {
    return nullptr;
  }
  g_autoptr(GdkPixbuf) pixbuf = LoadPixbufFromIconInfo(info, false, 0);
  return EncodePixbufToPngValue(pixbuf);
}

static void on_icon_theme_changed(GObject* object,
                                  GParamSpec* pspec,
                                  gpointer user_data) {
  FlMethodChannel* channel = FL_METHOD_CHANNEL(user_data);
  if (channel == nullptr) {
    return;
  }
  const std::string theme_name = GetCurrentIconThemeName();
  g_autoptr(FlValue) val = fl_value_new_string(theme_name.c_str());
  fl_method_channel_invoke_method(channel, "onIconThemeChanged", val, nullptr,
                                  nullptr, nullptr);
}

static void icons_method_call_handler(FlMethodChannel* channel,
                                      FlMethodCall* method_call,
                                      gpointer user_data) {
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);

  if (std::strcmp(method, "isSupported") == 0) {
    g_autoptr(FlValue) ok = fl_value_new_bool(TRUE);
    fl_method_call_respond_success(method_call, ok, nullptr);
  } else if (std::strcmp(method, "getIconThemeName") == 0) {
    const std::string name = GetCurrentIconThemeName();
    g_autoptr(FlValue) result =
        name.empty() ? nullptr : fl_value_new_string(name.c_str());
    fl_method_call_respond_success(method_call, result, nullptr);
  } else if (std::strcmp(method, "resolveIcon") == 0) {
    const std::string name = ExtractString(args, "name");
    const std::vector<std::string> fallbacks =
        ExtractStringList(args, "fallbacks");
    const int size = static_cast<int>(ExtractInt(args, "size", 16));
    const int scale = static_cast<int>(ExtractInt(args, "scale", 1));
    int64_t color = 0;
    const bool has_color = HasIntKey(args, "color", &color);
    g_autoptr(FlValue) png =
        ResolveNamedIcon(name, fallbacks, size, scale, has_color, color);
    fl_method_call_respond_success(method_call, png, nullptr);
  } else if (std::strcmp(method, "resolveFileIcon") == 0) {
    const std::string path = ExtractString(args, "path");
    const int size = static_cast<int>(ExtractInt(args, "size", 16));
    const int scale = static_cast<int>(ExtractInt(args, "scale", 1));
    const bool has_is_dir =
        args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP &&
        fl_value_lookup_string(args, "isDirectory") != nullptr;
    const bool is_dir = ExtractBool(args, "isDirectory", false);
    g_autoptr(FlValue) png =
        ResolveFileIcon(path, is_dir, has_is_dir, size, scale);
    fl_method_call_respond_success(method_call, png, nullptr);
  } else {
    fl_method_call_respond_not_implemented(method_call, nullptr);
  }
}

}  // namespace

namespace libadwaitter {

void RegisterIconsBridge(FlPluginRegistrar* registrar, GtkWindow* window) {
  FlBinaryMessenger* messenger = fl_plugin_registrar_get_messenger(registrar);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      messenger, kIconsChannelName, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, icons_method_call_handler,
                                            window, nullptr);

  GtkSettings* settings = gtk_settings_get_default();
  if (settings != nullptr) {
    g_signal_connect_data(
        settings, "notify::gtk-icon-theme-name",
        G_CALLBACK(on_icon_theme_changed), g_object_ref(channel),
        [](gpointer data, GClosure*) { g_object_unref(data); },
        static_cast<GConnectFlags>(0));
  }
}

}  // namespace libadwaitter
