#include "file_actions/file_actions_bridge.h"

#include <gio/gdesktopappinfo.h>
#include <gio/gio.h>
#include <gdk/gdk.h>

#include <algorithm>
#include <cstring>
#include <set>
#include <string>
#include <sys/stat.h>
#include <vector>

namespace {

const char* kFileActionsChannelName = "libadwaitter/file_actions";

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

static std::string ToFileUri(const std::string& path_or_uri) {
  if (path_or_uri.rfind("file://", 0) == 0) {
    return path_or_uri;
  }
  g_autofree gchar* uri = g_filename_to_uri(path_or_uri.c_str(), nullptr, nullptr);
  if (uri != nullptr) {
    return std::string(uri);
  }
  return path_or_uri;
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

static std::string DetectContentType(const std::string& path_or_uri) {
  const std::string native = ToNativePath(path_or_uri);
  if (native.empty()) {
    return "application/octet-stream";
  }
  if (g_file_test(native.c_str(), G_FILE_TEST_IS_DIR)) {
    return "inode/directory";
  }
  g_autoptr(GFile) file = g_file_new_for_path(native.c_str());
  g_autoptr(GFileInfo) info = g_file_query_info(
      file, G_FILE_ATTRIBUTE_STANDARD_CONTENT_TYPE, G_FILE_QUERY_INFO_NONE,
      nullptr, nullptr);
  if (info != nullptr) {
    const char* ct = g_file_info_get_content_type(info);
    if (ct != nullptr && ct[0] != '\0') {
      return std::string(ct);
    }
  }
  gboolean uncertain = FALSE;
  g_autofree gchar* guessed =
      g_content_type_guess(native.c_str(), nullptr, 0, &uncertain);
  if (guessed != nullptr && guessed[0] != '\0') {
    return std::string(guessed);
  }
  return "application/octet-stream";
}

static std::string ExtractThemedIconName(GIcon* icon) {
  if (icon == nullptr) {
    return "";
  }
  if (G_IS_THEMED_ICON(icon)) {
    const gchar* const* names = g_themed_icon_get_names(G_THEMED_ICON(icon));
    if (names != nullptr && names[0] != nullptr) {
      return std::string(names[0]);
    }
  }
  return "";
}

static std::string TrimString(const std::string& input) {
  size_t start = 0;
  while (start < input.size() &&
         g_ascii_isspace(static_cast<gchar>(input[start]))) {
    ++start;
  }
  size_t end = input.size();
  while (end > start &&
         g_ascii_isspace(static_cast<gchar>(input[end - 1]))) {
    --end;
  }
  return input.substr(start, end - start);
}

static std::string AsciiLower(const std::string& input) {
  std::string out = input;
  for (char& ch : out) {
    ch = static_cast<char>(g_ascii_tolower(static_cast<gchar>(ch)));
  }
  return out;
}

static std::vector<std::string> SplitDesktopList(GKeyFile* key_file,
                                                 const char* group,
                                                 const char* key) {
  std::vector<std::string> out;
  g_autofree gchar* raw = g_key_file_get_string(key_file, group, key, nullptr);
  if (raw == nullptr || raw[0] == '\0') {
    return out;
  }
  std::string current;
  for (const char* p = raw; *p != '\0'; ++p) {
    if (*p == ';' || *p == ',') {
      std::string token = TrimString(current);
      if (!token.empty()) {
        out.push_back(std::move(token));
      }
      current.clear();
    } else {
      current.push_back(*p);
    }
  }
  std::string token = TrimString(current);
  if (!token.empty()) {
    out.push_back(std::move(token));
  }
  return out;
}

static bool IsMimePattern(const std::string& token) {
  if (token.empty() || token.find('/') == std::string::npos) {
    return false;
  }
  const std::string lower = AsciiLower(token);
  if (lower.rfind("konqpopupmenu/", 0) == 0 ||
      lower.rfind("kfileitemaction/", 0) == 0 ||
      lower.rfind("kparts/", 0) == 0 ||
      lower.rfind("kdedmodule/", 0) == 0 ||
      lower.rfind("kcmodule/", 0) == 0) {
    return false;
  }
  return true;
}

static bool IsTryExecAvailable(GKeyFile* key_file, const char* group) {
  g_autofree gchar* try_exec =
      g_key_file_get_string(key_file, group, "TryExec", nullptr);
  if (try_exec == nullptr || try_exec[0] == '\0') {
    return true;
  }
  if (g_path_is_absolute(try_exec)) {
    return g_file_test(try_exec, G_FILE_TEST_IS_EXECUTABLE) == TRUE;
  }
  g_autofree gchar* found = g_find_program_in_path(try_exec);
  return found != nullptr;
}

static bool IsDesktopGroupHidden(GKeyFile* key_file, const char* group) {
  if (g_key_file_has_key(key_file, group, "Hidden", nullptr) &&
      g_key_file_get_boolean(key_file, group, "Hidden", nullptr)) {
    return true;
  }
  if (g_key_file_has_key(key_file, group, "NoDisplay", nullptr) &&
      g_key_file_get_boolean(key_file, group, "NoDisplay", nullptr)) {
    return true;
  }
  return false;
}

static bool MimeMatchesPatterns(const std::string& mime,
                                const std::vector<std::string>& patterns,
                                bool all_are_dirs,
                                bool any_is_dir) {
  if (patterns.empty()) {
    return true;
  }
  for (const std::string& p : patterns) {
    if (p.empty()) {
      continue;
    }
    if (p == "all/all") {
      return true;
    }
    if (p == "all/allfiles") {
      if (!any_is_dir) {
        return true;
      }
      continue;
    }
    if (p == "inode/directory") {
      if (all_are_dirs) {
        return true;
      }
      continue;
    }
    if (p == "application/octet-stream") {
      if (!any_is_dir) {
        return true;
      }
      continue;
    }
    if (p == mime) {
      return true;
    }
    if (p.size() > 2 && p.compare(p.size() - 2, 2, "/*") == 0) {
      const std::string prefix = p.substr(0, p.size() - 1);
      if (mime.rfind(prefix, 0) == 0) {
        return true;
      }
    }
    if (g_content_type_is_a(mime.c_str(), p.c_str())) {
      return true;
    }
  }
  return false;
}

static bool MimeMatchesList(const std::string& mime,
                            gchar** patterns,
                            gsize count,
                            bool all_are_dirs,
                            bool any_is_dir) {
  if (count == 0 || patterns == nullptr) {
    return true;
  }
  std::vector<std::string> vec;
  vec.reserve(count);
  for (gsize i = 0; i < count; ++i) {
    if (patterns[i] != nullptr && patterns[i][0] != '\0') {
      vec.emplace_back(patterns[i]);
    }
  }
  return MimeMatchesPatterns(mime, vec, all_are_dirs, any_is_dir);
}

static FlValue* BuildOpenWithApps(const std::vector<std::string>& paths) {
  FlValue* result = fl_value_new_list();
  if (paths.empty()) {
    return result;
  }

  std::string content_type = DetectContentType(paths.front());
  for (size_t i = 1; i < paths.size(); ++i) {
    const std::string other = DetectContentType(paths[i]);
    if (other != content_type) {
      content_type = "application/octet-stream";
      break;
    }
  }

  g_autoptr(GAppInfo) default_app =
      g_app_info_get_default_for_type(content_type.c_str(), FALSE);
  const char* default_id =
      default_app != nullptr ? g_app_info_get_id(default_app) : nullptr;

  GList* apps = g_app_info_get_all_for_type(content_type.c_str());
  std::set<std::string> seen_ids;

  for (GList* l = apps; l != nullptr; l = l->next) {
    GAppInfo* info = G_APP_INFO(l->data);
    if (info == nullptr || !g_app_info_should_show(info)) {
      continue;
    }
    const char* id = g_app_info_get_id(info);
    if (id == nullptr || id[0] == '\0') {
      continue;
    }
    if (!seen_ids.insert(id).second) {
      continue;
    }
    const char* name = g_app_info_get_display_name(info);
    if (name == nullptr || name[0] == '\0') {
      name = g_app_info_get_name(info);
    }
    const char* desc = g_app_info_get_description(info);
    const std::string icon_name =
        ExtractThemedIconName(g_app_info_get_icon(info));
    const bool is_default =
        default_id != nullptr && std::strcmp(id, default_id) == 0;

    g_autoptr(FlValue) item = fl_value_new_map();
    fl_value_set_string_take(item, "id", fl_value_new_string(id));
    fl_value_set_string_take(item, "name",
                             fl_value_new_string(name != nullptr ? name : id));
    fl_value_set_string_take(
        item, "description",
        fl_value_new_string(desc != nullptr ? desc : ""));
    if (!icon_name.empty()) {
      fl_value_set_string_take(item, "iconName",
                               fl_value_new_string(icon_name.c_str()));
    }
    fl_value_set_string_take(item, "isDefault", fl_value_new_bool(is_default));
    fl_value_append(result, item);
  }

  g_list_free_full(apps, g_object_unref);
  return result;
}

static bool LaunchWithApp(GtkWindow* parent_window,
                          const std::string& app_id,
                          const std::vector<std::string>& paths) {
  if (app_id.empty() || paths.empty()) {
    return false;
  }

  g_autoptr(GAppInfo) target = nullptr;
  GDesktopAppInfo* desktop_info = g_desktop_app_info_new(app_id.c_str());
  if (desktop_info != nullptr) {
    target = G_APP_INFO(desktop_info);
  } else {
    GList* all_apps = g_app_info_get_all();
    for (GList* l = all_apps; l != nullptr; l = l->next) {
      GAppInfo* info = G_APP_INFO(l->data);
      const char* id = g_app_info_get_id(info);
      if (id != nullptr && app_id == id) {
        target = G_APP_INFO(g_object_ref(info));
        break;
      }
    }
    g_list_free_full(all_apps, g_object_unref);
  }

  if (target == nullptr) {
    return false;
  }

  GList* files = nullptr;
  for (const std::string& p : paths) {
    const std::string native = ToNativePath(p);
    files = g_list_append(files, g_file_new_for_path(native.c_str()));
  }

  GdkDisplay* display = parent_window != nullptr
                            ? gtk_widget_get_display(GTK_WIDGET(parent_window))
                            : gdk_display_get_default();
  g_autoptr(GAppLaunchContext) ctx =
      display != nullptr
          ? G_APP_LAUNCH_CONTEXT(gdk_display_get_app_launch_context(display))
          : nullptr;

  g_autoptr(GError) error = nullptr;
  const gboolean ok = g_app_info_launch(target, files, ctx, &error);
  g_list_free_full(files, g_object_unref);
  return ok == TRUE;
}

static void ScanNautilusScriptsDir(const std::string& dir_path,
                                   const std::string& group,
                                   int depth,
                                   FlValue* out_list) {
  if (depth > 3 || !g_file_test(dir_path.c_str(), G_FILE_TEST_IS_DIR)) {
    return;
  }
  GDir* dir = g_dir_open(dir_path.c_str(), 0, nullptr);
  if (dir == nullptr) {
    return;
  }
  const gchar* name = nullptr;
  while ((name = g_dir_read_name(dir)) != nullptr) {
    if (name[0] == '.') {
      continue;
    }
    g_autofree gchar* full = g_build_filename(dir_path.c_str(), name, nullptr);
    if (g_file_test(full, G_FILE_TEST_IS_DIR)) {
      const std::string next_group =
          group.empty() ? std::string(name) : (group + "/" + name);
      ScanNautilusScriptsDir(full, next_group, depth + 1, out_list);
    } else if (g_file_test(full, G_FILE_TEST_IS_EXECUTABLE)) {
      const std::string id = std::string("nautilus-script:") + full;
      g_autoptr(FlValue) item = fl_value_new_map();
      fl_value_set_string_take(item, "id", fl_value_new_string(id.c_str()));
      fl_value_set_string_take(item, "label", fl_value_new_string(name));
      fl_value_set_string_take(item, "source",
                               fl_value_new_string("nautilusScript"));
      fl_value_set_string_take(item, "group",
                               fl_value_new_string(group.c_str()));
      fl_value_set_string_take(item, "command", fl_value_new_string(full));
      fl_value_append(out_list, item);
    }
  }
  g_dir_close(dir);
}

static void ScanKdeServiceMenusDir(const std::string& dir_path,
                                   const std::string& mime,
                                   bool all_are_dirs,
                                   bool any_is_dir,
                                   size_t path_count,
                                   std::set<std::string>& seen_ids,
                                   FlValue* out_list) {
  if (!g_file_test(dir_path.c_str(), G_FILE_TEST_IS_DIR)) {
    return;
  }
  GDir* dir = g_dir_open(dir_path.c_str(), 0, nullptr);
  if (dir == nullptr) {
    return;
  }
  const gchar* name = nullptr;
  while ((name = g_dir_read_name(dir)) != nullptr) {
    if (name[0] == '.') {
      continue;
    }
    const std::string filename(name);
    if (filename.size() < 9 ||
        filename.compare(filename.size() - 8, 8, ".desktop") != 0) {
      continue;
    }
    g_autofree gchar* full = g_build_filename(dir_path.c_str(), name, nullptr);
    g_autoptr(GKeyFile) key_file = g_key_file_new();
    if (!g_key_file_load_from_file(key_file, full, G_KEY_FILE_NONE, nullptr)) {
      continue;
    }
    if (!g_key_file_has_group(key_file, "Desktop Entry")) {
      continue;
    }
    if (IsDesktopGroupHidden(key_file, "Desktop Entry") ||
        !IsTryExecAvailable(key_file, "Desktop Entry")) {
      continue;
    }

    if (g_key_file_has_key(key_file, "Desktop Entry", "X-KDE-Protocols",
                           nullptr)) {
      const auto protocols =
          SplitDesktopList(key_file, "Desktop Entry", "X-KDE-Protocols");
      if (!protocols.empty() &&
          std::find(protocols.begin(), protocols.end(), "file") ==
              protocols.end()) {
        continue;
      }
    }

    if (g_key_file_has_key(key_file, "Desktop Entry", "X-KDE-MinNumberOfUrls",
                           nullptr)) {
      const gint min_urls = g_key_file_get_integer(
          key_file, "Desktop Entry", "X-KDE-MinNumberOfUrls", nullptr);
      if (min_urls > 0 && path_count < static_cast<size_t>(min_urls)) {
        continue;
      }
    }
    if (g_key_file_has_key(key_file, "Desktop Entry", "X-KDE-MaxNumberOfUrls",
                           nullptr)) {
      const gint max_urls = g_key_file_get_integer(
          key_file, "Desktop Entry", "X-KDE-MaxNumberOfUrls", nullptr);
      if (max_urls > 0 && path_count > static_cast<size_t>(max_urls)) {
        continue;
      }
    }
    if (g_key_file_has_key(key_file, "Desktop Entry",
                           "X-KDE-RequiredNumberOfUrls", nullptr)) {
      const gint req_urls = g_key_file_get_integer(
          key_file, "Desktop Entry", "X-KDE-RequiredNumberOfUrls", nullptr);
      if (req_urls > 0 && path_count != static_cast<size_t>(req_urls)) {
        continue;
      }
    }

    std::vector<std::string> mime_patterns =
        SplitDesktopList(key_file, "Desktop Entry", "MimeType");
    for (const char* st_key : {"X-KDE-ServiceTypes", "ServiceTypes"}) {
      for (const std::string& token :
           SplitDesktopList(key_file, "Desktop Entry", st_key)) {
        if (IsMimePattern(token)) {
          mime_patterns.push_back(token);
        }
      }
    }
    if (!MimeMatchesPatterns(mime, mime_patterns, all_are_dirs, any_is_dir)) {
      continue;
    }

    std::vector<std::string> exclude_patterns;
    for (const char* ex_key :
         {"ExcludeServiceTypes", "X-KDE-ExcludeServiceTypes"}) {
      for (const std::string& token :
           SplitDesktopList(key_file, "Desktop Entry", ex_key)) {
        if (IsMimePattern(token)) {
          exclude_patterns.push_back(token);
        }
      }
    }
    if (!exclude_patterns.empty() &&
        MimeMatchesPatterns(mime, exclude_patterns, all_are_dirs, any_is_dir)) {
      continue;
    }

    g_autofree gchar* submenu = g_key_file_get_locale_string(
        key_file, "Desktop Entry", "X-KDE-Submenu", nullptr, nullptr);
    const std::string group_name = submenu != nullptr ? std::string(submenu) : "";

    gsize action_count = 0;
    gchar** actions = g_key_file_get_string_list(
        key_file, "Desktop Entry", "Actions", &action_count, nullptr);
    if (actions == nullptr || action_count == 0) {
      g_strfreev(actions);
      continue;
    }

    for (gsize i = 0; i < action_count; ++i) {
      const char* action_key = actions[i];
      if (action_key == nullptr || action_key[0] == '\0') {
        continue;
      }
      const std::string group_key = std::string("Desktop Action ") + action_key;
      if (!g_key_file_has_group(key_file, group_key.c_str())) {
        continue;
      }
      if (IsDesktopGroupHidden(key_file, group_key.c_str()) ||
          !IsTryExecAvailable(key_file, group_key.c_str())) {
        continue;
      }
      g_autofree gchar* label = g_key_file_get_locale_string(
          key_file, group_key.c_str(), "Name", nullptr, nullptr);
      g_autofree gchar* exec = g_key_file_get_string(
          key_file, group_key.c_str(), "Exec", nullptr);
      if (label == nullptr || label[0] == '\0' || exec == nullptr ||
          exec[0] == '\0') {
        continue;
      }
      g_autofree gchar* icon = g_key_file_get_string(
          key_file, group_key.c_str(), "Icon", nullptr);
      const std::string id =
          std::string("kde-servicemenu:") + filename + "::" + action_key;
      if (!seen_ids.insert(id).second) {
        continue;
      }
      g_autoptr(FlValue) item = fl_value_new_map();
      fl_value_set_string_take(item, "id", fl_value_new_string(id.c_str()));
      fl_value_set_string_take(item, "label", fl_value_new_string(label));
      fl_value_set_string_take(item, "source",
                               fl_value_new_string("kdeServiceMenu"));
      fl_value_set_string_take(item, "group",
                               fl_value_new_string(group_name.c_str()));
      fl_value_set_string_take(item, "command", fl_value_new_string(exec));
      if (icon != nullptr && icon[0] != '\0') {
        fl_value_set_string_take(item, "iconName", fl_value_new_string(icon));
      }
      fl_value_append(out_list, item);
    }
    g_strfreev(actions);
  }
  g_dir_close(dir);
}

static bool IsDbusNameOwned(GDBusConnection* conn, const char* bus_name) {
  g_autoptr(GError) err = nullptr;
  g_autoptr(GVariant) res = g_dbus_connection_call_sync(
      conn, "org.freedesktop.DBus", "/org/freedesktop/DBus",
      "org.freedesktop.DBus", "NameHasOwner", g_variant_new("(s)", bus_name),
      G_VARIANT_TYPE("(b)"), G_DBUS_CALL_FLAGS_NONE, 300, nullptr, &err);
  if (res == nullptr) {
    return false;
  }
  gboolean owned = FALSE;
  g_variant_get(res, "(b)", &owned);
  return owned == TRUE;
}

static bool KdeConnectDeviceHasSharePlugin(GDBusConnection* conn,
                                           const std::string& device_path) {
  g_autoptr(GError) err = nullptr;
  g_autoptr(GVariant) res = g_dbus_connection_call_sync(
      conn, "org.kde.kdeconnect", device_path.c_str(),
      "org.freedesktop.DBus.Properties", "Get",
      g_variant_new("(ss)", "org.kde.kdeconnect.device", "loadedPlugins"),
      G_VARIANT_TYPE("(v)"), G_DBUS_CALL_FLAGS_NONE, 300, nullptr, &err);
  if (res != nullptr) {
    g_autoptr(GVariant) inner = nullptr;
    g_variant_get(res, "(v)", &inner);
    if (inner != nullptr &&
        g_variant_is_of_type(inner, G_VARIANT_TYPE_STRING_ARRAY)) {
      GVariantIter iter;
      const gchar* plugin = nullptr;
      g_variant_iter_init(&iter, inner);
      while (g_variant_iter_next(&iter, "&s", &plugin)) {
        if (plugin != nullptr && std::strcmp(plugin, "kdeconnect_share") == 0) {
          return true;
        }
      }
      return false;
    }
  }
  // Fallback for older KDE Connect versions exposing hasPlugin(s).
  g_autoptr(GError) fallback_err = nullptr;
  g_autoptr(GVariant) has_res = g_dbus_connection_call_sync(
      conn, "org.kde.kdeconnect", device_path.c_str(),
      "org.kde.kdeconnect.device", "hasPlugin",
      g_variant_new("(s)", "kdeconnect_share"), G_VARIANT_TYPE("(b)"),
      G_DBUS_CALL_FLAGS_NONE, 300, nullptr, &fallback_err);
  if (has_res == nullptr) {
    return false;
  }
  gboolean has_plugin = FALSE;
  g_variant_get(has_res, "(b)", &has_plugin);
  return has_plugin == TRUE;
}

static std::string KdeConnectDeviceName(GDBusConnection* conn,
                                        const std::string& device_path) {
  g_autoptr(GError) err = nullptr;
  g_autoptr(GVariant) res = g_dbus_connection_call_sync(
      conn, "org.kde.kdeconnect", device_path.c_str(),
      "org.freedesktop.DBus.Properties", "Get",
      g_variant_new("(ss)", "org.kde.kdeconnect.device", "name"),
      G_VARIANT_TYPE("(v)"), G_DBUS_CALL_FLAGS_NONE, 300, nullptr, &err);
  if (res == nullptr) {
    return "";
  }
  g_autoptr(GVariant) inner = nullptr;
  g_variant_get(res, "(v)", &inner);
  if (inner != nullptr && g_variant_is_of_type(inner, G_VARIANT_TYPE_STRING)) {
    const gchar* name = g_variant_get_string(inner, nullptr);
    if (name != nullptr) {
      return std::string(name);
    }
  }
  return "";
}

static void ScanKdeConnectActions(const std::vector<std::string>& paths,
                                  bool is_background,
                                  bool any_is_dir,
                                  FlValue* out_list) {
  if (is_background || paths.empty() || any_is_dir) {
    return;
  }
  g_autoptr(GDBusConnection) conn =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (conn == nullptr || !IsDbusNameOwned(conn, "org.kde.kdeconnect")) {
    return;
  }

  g_autoptr(GError) err = nullptr;
  g_autoptr(GVariant) res = g_dbus_connection_call_sync(
      conn, "org.kde.kdeconnect", "/modules/kdeconnect",
      "org.kde.kdeconnect.daemon", "devices", g_variant_new("(bb)", TRUE, TRUE),
      G_VARIANT_TYPE("(as)"), G_DBUS_CALL_FLAGS_NONE, 500, nullptr, &err);
  if (res == nullptr) {
    return;
  }

  struct DeviceEntry {
    std::string id;
    std::string name;
  };
  std::vector<DeviceEntry> devices;

  g_autoptr(GVariant) list_var = g_variant_get_child_value(res, 0);
  if (list_var != nullptr) {
    GVariantIter iter;
    const gchar* device_id = nullptr;
    g_variant_iter_init(&iter, list_var);
    while (g_variant_iter_next(&iter, "&s", &device_id)) {
      if (device_id == nullptr || device_id[0] == '\0') {
        continue;
      }
      const std::string device_path =
          std::string("/modules/kdeconnect/devices/") + device_id;
      if (!KdeConnectDeviceHasSharePlugin(conn, device_path)) {
        continue;
      }
      std::string device_name = KdeConnectDeviceName(conn, device_path);
      if (device_name.empty()) {
        device_name = device_id;
      }
      devices.push_back({std::string(device_id), std::move(device_name)});
    }
  }

  const bool multiple = devices.size() > 1;
  for (const DeviceEntry& dev : devices) {
    const std::string id = std::string("kdeconnect:") + dev.id;
    const std::string label =
        multiple ? dev.name
                 : (std::string("Send to '") + dev.name + "' via KDE Connect");
    const std::string group = multiple ? "KDE Connect" : "";

    g_autoptr(FlValue) item = fl_value_new_map();
    fl_value_set_string_take(item, "id", fl_value_new_string(id.c_str()));
    fl_value_set_string_take(item, "label", fl_value_new_string(label.c_str()));
    fl_value_set_string_take(item, "source", fl_value_new_string("system"));
    fl_value_set_string_take(item, "group", fl_value_new_string(group.c_str()));
    fl_value_set_string_take(item, "command", fl_value_new_string(id.c_str()));
    fl_value_set_string_take(item, "iconName",
                             fl_value_new_string("kdeconnect"));
    fl_value_append(out_list, item);
  }
}

static bool RunKdeConnectAction(const std::string& device_id,
                                const std::vector<std::string>& paths) {
  if (device_id.empty() || paths.empty()) {
    return false;
  }
  g_autoptr(GDBusConnection) conn =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (conn == nullptr) {
    return false;
  }
  const std::string share_path =
      std::string("/modules/kdeconnect/devices/") + device_id + "/share";

  GVariantBuilder builder;
  g_variant_builder_init(&builder, G_VARIANT_TYPE("as"));
  std::string first_uri;
  for (const std::string& p : paths) {
    const std::string uri = ToFileUri(p);
    if (first_uri.empty()) {
      first_uri = uri;
    }
    g_variant_builder_add(&builder, "s", uri.c_str());
  }

  g_autoptr(GError) err = nullptr;
  g_autoptr(GVariant) res = g_dbus_connection_call_sync(
      conn, "org.kde.kdeconnect", share_path.c_str(),
      "org.kde.kdeconnect.device.share", "shareUrls",
      g_variant_new("(as)", &builder), nullptr, G_DBUS_CALL_FLAGS_NONE, 2000,
      nullptr, &err);
  if (res != nullptr) {
    return true;
  }

  if (paths.size() == 1 && !first_uri.empty()) {
    g_autoptr(GError) single_err = nullptr;
    g_autoptr(GVariant) single_res = g_dbus_connection_call_sync(
        conn, "org.kde.kdeconnect", share_path.c_str(),
        "org.kde.kdeconnect.device.share", "shareUrl",
        g_variant_new("(s)", first_uri.c_str()), nullptr,
        G_DBUS_CALL_FLAGS_NONE, 2000, nullptr, &single_err);
    return single_res != nullptr;
  }
  return false;
}

static void ScanFileManagerActionsDir(const std::string& dir_path,
                                      const std::string& mime,
                                      bool all_are_dirs,
                                      bool any_is_dir,
                                      bool is_background,
                                      std::set<std::string>& seen_ids,
                                      FlValue* out_list) {
  if (!g_file_test(dir_path.c_str(), G_FILE_TEST_IS_DIR)) {
    return;
  }
  GDir* dir = g_dir_open(dir_path.c_str(), 0, nullptr);
  if (dir == nullptr) {
    return;
  }
  const gchar* name = nullptr;
  while ((name = g_dir_read_name(dir)) != nullptr) {
    if (name[0] == '.') {
      continue;
    }
    const std::string filename(name);
    if (filename.size() < 9 ||
        filename.compare(filename.size() - 8, 8, ".desktop") != 0) {
      continue;
    }
    g_autofree gchar* full = g_build_filename(dir_path.c_str(), name, nullptr);
    g_autoptr(GKeyFile) key_file = g_key_file_new();
    if (!g_key_file_load_from_file(key_file, full, G_KEY_FILE_NONE, nullptr)) {
      continue;
    }
    if (!g_key_file_has_group(key_file, "Desktop Entry")) {
      continue;
    }
    const bool enabled =
        g_key_file_has_key(key_file, "Desktop Entry", "Enabled", nullptr)
            ? g_key_file_get_boolean(key_file, "Desktop Entry", "Enabled",
                                     nullptr)
            : true;
    if (!enabled) {
      continue;
    }
    const bool target_selection =
        g_key_file_has_key(key_file, "Desktop Entry", "TargetSelection",
                           nullptr)
            ? g_key_file_get_boolean(key_file, "Desktop Entry",
                                     "TargetSelection", nullptr)
            : true;
    const bool target_location =
        g_key_file_has_key(key_file, "Desktop Entry", "TargetLocation", nullptr)
            ? g_key_file_get_boolean(key_file, "Desktop Entry",
                                     "TargetLocation", nullptr)
            : false;
    if (is_background && !target_location) {
      continue;
    }
    if (!is_background && !target_selection) {
      continue;
    }
    g_autofree gchar* label = g_key_file_get_locale_string(
        key_file, "Desktop Entry", "Name", nullptr, nullptr);
    if (label == nullptr || label[0] == '\0') {
      continue;
    }
    g_autofree gchar* icon =
        g_key_file_get_string(key_file, "Desktop Entry", "Icon", nullptr);

    gsize profile_count = 0;
    gchar** profiles = g_key_file_get_string_list(
        key_file, "Desktop Entry", "Profiles", &profile_count, nullptr);
    if (profiles == nullptr || profile_count == 0) {
      g_strfreev(profiles);
      continue;
    }
    for (gsize i = 0; i < profile_count; ++i) {
      const char* profile_key = profiles[i];
      if (profile_key == nullptr || profile_key[0] == '\0') {
        continue;
      }
      const std::string group_key = std::string("X-Action-Profile ") + profile_key;
      if (!g_key_file_has_group(key_file, group_key.c_str())) {
        continue;
      }
      gsize mime_count = 0;
      gchar** mime_list = g_key_file_get_string_list(
          key_file, group_key.c_str(), "MimeTypes", &mime_count, nullptr);
      const bool mime_ok = MimeMatchesList(mime, mime_list, mime_count,
                                           all_are_dirs, any_is_dir);
      g_strfreev(mime_list);
      if (!mime_ok) {
        continue;
      }
      g_autofree gchar* exec = g_key_file_get_string(
          key_file, group_key.c_str(), "Exec", nullptr);
      if (exec == nullptr || exec[0] == '\0') {
        continue;
      }
      const std::string id =
          std::string("fma:") + filename + "::" + profile_key;
      if (!seen_ids.insert(id).second) {
        continue;
      }
      g_autoptr(FlValue) item = fl_value_new_map();
      fl_value_set_string_take(item, "id", fl_value_new_string(id.c_str()));
      fl_value_set_string_take(item, "label", fl_value_new_string(label));
      fl_value_set_string_take(item, "source",
                               fl_value_new_string("fileManagerAction"));
      fl_value_set_string_take(item, "group", fl_value_new_string(""));
      fl_value_set_string_take(item, "command", fl_value_new_string(exec));
      if (icon != nullptr && icon[0] != '\0') {
        fl_value_set_string_take(item, "iconName", fl_value_new_string(icon));
      }
      fl_value_append(out_list, item);
      break;
    }
    g_strfreev(profiles);
  }
  g_dir_close(dir);
}

static const char* kNautilusPythonHostScript = R"PY(
import importlib.util
import mimetypes
import os
import sys
import time as _time
import types
import urllib.parse

def _path_to_uri(p):
    if p.startswith("file://"):
        return p
    return "file://" + urllib.parse.quote(os.path.abspath(p))

def _uri_to_path(u):
    if u.startswith("file://"):
        return urllib.parse.unquote(u[7:])
    return u

class _FakeFileInfo:
    def __init__(self, path):
        self._path = _uri_to_path(path)
        self._uri = _path_to_uri(self._path)
        self._is_dir = os.path.isdir(self._path)
    def get_uri(self): return self._uri
    def get_name(self): return os.path.basename(self._path)
    def get_parent_uri(self): return _path_to_uri(os.path.dirname(self._path))
    def get_uri_scheme(self): return "file"
    def is_directory(self): return self._is_dir
    def is_gone(self): return not os.path.exists(self._path)
    def is_mime_type(self, mt):
        return self.get_mime_type() == mt
    def get_mime_type(self):
        if self._is_dir:
            return "inode/directory"
        mt, _ = mimetypes.guess_type(self._path)
        return mt or "application/octet-stream"
    def get_location(self):
        class _Loc:
            def __init__(self, p, u): self._p, self._u = p, u
            def get_path(self): return self._p
            def get_uri(self): return self._u
        return _Loc(self._path, self._uri)

class _FakeMenu:
    def __init__(self):
        self._items = []
    def append_item(self, item):
        self._items.append(item)
    def get_items(self):
        return list(self._items)

class _FakeMenuItem:
    def __init__(self, name="", label="", tip="", icon=""):
        self.name = name
        self.label = label
        self.tip = tip
        self.icon = icon
        self.submenu = None
        self._handlers = {}
    def set_submenu(self, menu):
        self.submenu = menu
    def connect(self, signal, callback, *args):
        self._handlers.setdefault(signal, []).append((callback, args))
    def activate(self):
        for cb, args in self._handlers.get("activate", []):
            cb(self, *args)

class _FakeMenuProvider:
    pass

_REAL_GLIB = None

def _pump_glib(timeout_ms=140):
    ctx = _REAL_GLIB.MainContext.default() if _REAL_GLIB is not None else None
    if ctx is None:
        return
    deadline = _time.monotonic() + (timeout_ms / 1000.0)
    # Give async D-Bus calls (e.g. GSConnect ObjectManager) a short window
    # to complete without stalling.
    idle_ticks = 0
    while _time.monotonic() < deadline:
        did_work = False
        while ctx.pending():
            ctx.iteration(False)
            did_work = True
        if did_work:
            idle_ticks = 0
        else:
            idle_ticks += 1
            if idle_ticks >= 3:
                break
        _time.sleep(0.008)

def _install_shims():
    global _REAL_GLIB
    # Prefer the real PyGObject gi/Gio/GLib/GObject so extensions like
    # GSConnect and Packet can talk to D-Bus natively, and only shim
    # gi.repository.Nautilus so they load outside the Nautilus process.
    try:
        import gi as _gi
        from gi.repository import GLib as _glib, GObject as _gobj
        _REAL_GLIB = _glib
        gi_mod = _gi
        repo_mod = sys.modules["gi.repository"]
    except Exception:
        gi_mod = sys.modules.get("gi") or types.ModuleType("gi")
        if not hasattr(gi_mod, "require_version"):
            gi_mod.require_version = lambda *a, **kw: None
        sys.modules["gi"] = gi_mod
        repo_mod = sys.modules.get("gi.repository") or types.ModuleType("gi.repository")
        sys.modules["gi.repository"] = repo_mod
        if "gi.repository.GObject" not in sys.modules:
            gobj = types.ModuleType("gi.repository.GObject")
            gobj.GObject = type("GObject", (), {})
            gobj.Object = gobj.GObject
            sys.modules["gi.repository.GObject"] = gobj
            setattr(repo_mod, "GObject", gobj)

    orig_require_version = getattr(gi_mod, "require_version", None)
    def _safe_require_version(namespace, version):
        if namespace == "Nautilus":
            return None
        if orig_require_version is not None:
            return orig_require_version(namespace, version)
        return None
    gi_mod.require_version = _safe_require_version

    nautilus = types.ModuleType("gi.repository.Nautilus")
    nautilus.MenuProvider = _FakeMenuProvider
    nautilus.MenuItem = _FakeMenuItem
    nautilus.Menu = _FakeMenu
    nautilus.FileInfo = _FakeFileInfo
    nautilus.InfoProvider = type("InfoProvider", (), {})
    nautilus.ColumnProvider = type("ColumnProvider", (), {})
    nautilus.PropertyPageProvider = type("PropertyPageProvider", (), {})
    nautilus.LocationWidgetProvider = type("LocationWidgetProvider", (), {})
    nautilus.OperationResult = types.SimpleNamespace(COMPLETE=0, FAILED=1, IN_PROGRESS=2)
    sys.modules["gi.repository.Nautilus"] = nautilus
    setattr(repo_mod, "Nautilus", nautilus)

def _ext_dirs():
    dirs = []
    data_home = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    dirs.append(os.path.join(data_home, "nautilus-python", "extensions"))
    data_dirs = os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    for d in data_dirs.split(":"):
        if d:
            dirs.append(os.path.join(d, "nautilus-python", "extensions"))
    return [d for d in dirs if os.path.isdir(d)]

def _load_providers(ext_file):
    try:
        spec = importlib.util.spec_from_file_location("adw_nautilus_ext", ext_file)
        if not spec or not spec.loader:
            return []
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
    except Exception:
        return []
    providers = []
    for attr in dir(mod):
        obj = getattr(mod, attr, None)
        if isinstance(obj, type) and issubclass(obj, _FakeMenuProvider) and obj is not _FakeMenuProvider:
            try:
                providers.append(obj())
            except Exception:
                pass
    return providers

def _invoke_provider(prov, files, is_bg):
    if is_bg and hasattr(prov, "get_background_items"):
        return prov.get_background_items(files[0]) if files else None
    elif not is_bg and hasattr(prov, "get_file_items"):
        return prov.get_file_items(files)
    return None

def _collect_items(ext_file, files, is_bg):
    out = []
    providers = _load_providers(ext_file)
    if providers:
        # First pump resolves async ObjectManager / DBusProxy init (GSConnect).
        # Warm-up invoke triggers lazy Gio.DBusActionGroup DescribeAll calls,
        # and the second pump receives the enabled action states.
        _pump_glib(140)
        for prov in providers:
            try:
                _invoke_provider(prov, files, is_bg)
            except Exception:
                pass
        _pump_glib(140)
    for p_idx, prov in enumerate(providers):
        try:
            raw = _invoke_provider(prov, files, is_bg)
        except Exception:
            continue
        if not raw:
            continue
        for item in raw:
            if item.submenu is not None:
                for sub in item.submenu.get_items():
                    out.append((item.label or "", sub))
            else:
                out.append(("", item))
    return out

def _esc(s):
    return (s or "").replace("\\", "\\\\").replace("\t", " ").replace("\n", " ").replace("\r", " ")

def main():
    _install_shims()
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    is_bg = sys.argv[2] == "1" if len(sys.argv) > 2 else False
    if mode == "--list":
        paths = sys.argv[3:]
        files = [_FakeFileInfo(p) for p in paths]
        for d in _ext_dirs():
            for entry in sorted(os.listdir(d)):
                if not entry.endswith(".py") or entry.startswith("."):
                    continue
                full = os.path.join(d, entry)
                items = _collect_items(full, files, is_bg)
                for idx, (group, item) in enumerate(items):
                    if not item.label:
                        continue
                    print("\t".join([
                        _esc(f"{full}::{idx}"),
                        _esc(item.label),
                        _esc(group),
                        _esc(item.icon),
                    ]))
    elif mode == "--activate":
        target = sys.argv[3] if len(sys.argv) > 3 else ""
        paths = sys.argv[4:]
        if "::" not in target:
            sys.exit(1)
        ext_file, idx_str = target.rsplit("::", 1)
        idx = int(idx_str)
        files = [_FakeFileInfo(p) for p in paths]
        items = _collect_items(ext_file, files, is_bg)
        if 0 <= idx < len(items):
            items[idx][1].activate()
            _pump_glib(120)
            sys.exit(0)
        sys.exit(1)

if __name__ == "__main__":
    main()
)PY";

static bool HasAnyNautilusPythonExtension() {
  auto has_py = [](const std::string& dir_path) {
    if (!g_file_test(dir_path.c_str(), G_FILE_TEST_IS_DIR)) return false;
    GDir* dir = g_dir_open(dir_path.c_str(), 0, nullptr);
    if (dir == nullptr) return false;
    bool found = false;
    const gchar* name = nullptr;
    while ((name = g_dir_read_name(dir)) != nullptr) {
      const std::string s(name);
      if (s.size() > 3 && s.compare(s.size() - 3, 3, ".py") == 0 &&
          s[0] != '.') {
        found = true;
        break;
      }
    }
    g_dir_close(dir);
    return found;
  };
  const char* data_home = g_get_user_data_dir();
  if (data_home != nullptr && data_home[0] != '\0') {
    g_autofree gchar* d =
        g_build_filename(data_home, "nautilus-python", "extensions", nullptr);
    if (has_py(d)) return true;
  }
  const char* const* sys_dirs = g_get_system_data_dirs();
  if (sys_dirs != nullptr) {
    for (int i = 0; sys_dirs[i] != nullptr; ++i) {
      g_autofree gchar* d = g_build_filename(sys_dirs[i], "nautilus-python",
                                             "extensions", nullptr);
      if (has_py(d)) return true;
    }
  }
  return false;
}

static void ScanNautilusPythonExtensions(const std::vector<std::string>& paths,
                                         bool is_background,
                                         FlValue* out_list) {
  if (!HasAnyNautilusPythonExtension()) {
    return;
  }
  g_autofree gchar* py = g_find_program_in_path("python3");
  if (py == nullptr) {
    return;
  }
  std::vector<std::string> args;
  args.push_back(py);
  args.push_back("-c");
  args.push_back(kNautilusPythonHostScript);
  args.push_back("--list");
  args.push_back(is_background ? "1" : "0");
  for (const std::string& p : paths) {
    args.push_back(ToNativePath(p));
  }
  std::vector<gchar*> argv;
  argv.reserve(args.size() + 1);
  for (auto& a : args) {
    argv.push_back(const_cast<gchar*>(a.c_str()));
  }
  argv.push_back(nullptr);

  g_autofree gchar* stdout_buf = nullptr;
  gint exit_status = 0;
  g_autoptr(GError) err = nullptr;
  if (!g_spawn_sync(nullptr, argv.data(), nullptr, G_SPAWN_STDERR_TO_DEV_NULL,
                    nullptr, nullptr, &stdout_buf, nullptr, &exit_status,
                    &err) ||
      stdout_buf == nullptr) {
    return;
  }
  gchar** lines = g_strsplit(stdout_buf, "\n", -1);
  if (lines == nullptr) {
    return;
  }
  for (int i = 0; lines[i] != nullptr; ++i) {
    if (lines[i][0] == '\0') continue;
    gchar** cols = g_strsplit(lines[i], "\t", 4);
    if (cols != nullptr && cols[0] != nullptr && cols[1] != nullptr) {
      const std::string target(cols[0]);
      const std::string label(cols[1]);
      const std::string group(cols[2] != nullptr ? cols[2] : "");
      const std::string icon(cols[3] != nullptr ? cols[3] : "");
      const std::string id = std::string("nautilus-ext:") + target;
      const std::string cmd =
          std::string(is_background ? "1:" : "0:") + target;

      g_autoptr(FlValue) item = fl_value_new_map();
      fl_value_set_string_take(item, "id", fl_value_new_string(id.c_str()));
      fl_value_set_string_take(item, "label", fl_value_new_string(label.c_str()));
      fl_value_set_string_take(item, "source",
                               fl_value_new_string("nautilusExtension"));
      fl_value_set_string_take(item, "group", fl_value_new_string(group.c_str()));
      fl_value_set_string_take(item, "command", fl_value_new_string(cmd.c_str()));
      if (!icon.empty()) {
        fl_value_set_string_take(item, "iconName",
                                 fl_value_new_string(icon.c_str()));
      }
      fl_value_append(out_list, item);
    }
    g_strfreev(cols);
  }
  g_strfreev(lines);
}

static FlValue* BuildSystemActions(const std::vector<std::string>& paths,
                                   bool is_background) {
  FlValue* result = fl_value_new_list();

  const char* data_home = g_get_user_data_dir();
  if (data_home != nullptr && data_home[0] != '\0') {
    g_autofree gchar* scripts_dir =
        g_build_filename(data_home, "nautilus", "scripts", nullptr);
    ScanNautilusScriptsDir(scripts_dir, "", 0, result);
  }

  std::string mime = "inode/directory";
  bool all_are_dirs = true;
  bool any_is_dir = true;
  if (!is_background && !paths.empty()) {
    all_are_dirs = true;
    any_is_dir = false;
    for (const std::string& p : paths) {
      const std::string native = ToNativePath(p);
      const bool is_dir = g_file_test(native.c_str(), G_FILE_TEST_IS_DIR);
      if (is_dir) {
        any_is_dir = true;
      } else {
        all_are_dirs = false;
      }
    }
    mime = DetectContentType(paths.front());
    for (size_t i = 1; i < paths.size(); ++i) {
      if (DetectContentType(paths[i]) != mime) {
        mime = "application/octet-stream";
        break;
      }
    }
  }

  const size_t effective_path_count = is_background ? 1 : paths.size();
  std::set<std::string> seen_kde_ids;
  std::set<std::string> seen_fma_ids;
  if (data_home != nullptr && data_home[0] != '\0') {
    g_autofree gchar* kio_user =
        g_build_filename(data_home, "kio", "servicemenus", nullptr);
    g_autofree gchar* k5_user =
        g_build_filename(data_home, "kservices5", "ServiceMenus", nullptr);
    g_autofree gchar* k6_user =
        g_build_filename(data_home, "kservices6", "ServiceMenus", nullptr);
    g_autofree gchar* fma_user =
        g_build_filename(data_home, "file-manager", "actions", nullptr);
    ScanKdeServiceMenusDir(kio_user, mime, all_are_dirs, any_is_dir,
                           effective_path_count, seen_kde_ids, result);
    ScanKdeServiceMenusDir(k5_user, mime, all_are_dirs, any_is_dir,
                           effective_path_count, seen_kde_ids, result);
    ScanKdeServiceMenusDir(k6_user, mime, all_are_dirs, any_is_dir,
                           effective_path_count, seen_kde_ids, result);
    ScanFileManagerActionsDir(fma_user, mime, all_are_dirs, any_is_dir,
                              is_background, seen_fma_ids, result);
  }
  const char* const* system_dirs = g_get_system_data_dirs();
  if (system_dirs != nullptr) {
    for (int i = 0; system_dirs[i] != nullptr; ++i) {
      g_autofree gchar* kio_sys =
          g_build_filename(system_dirs[i], "kio", "servicemenus", nullptr);
      g_autofree gchar* k5_sys = g_build_filename(
          system_dirs[i], "kservices5", "ServiceMenus", nullptr);
      g_autofree gchar* k6_sys = g_build_filename(
          system_dirs[i], "kservices6", "ServiceMenus", nullptr);
      g_autofree gchar* fma_sys = g_build_filename(
          system_dirs[i], "file-manager", "actions", nullptr);
      ScanKdeServiceMenusDir(kio_sys, mime, all_are_dirs, any_is_dir,
                             effective_path_count, seen_kde_ids, result);
      ScanKdeServiceMenusDir(k5_sys, mime, all_are_dirs, any_is_dir,
                             effective_path_count, seen_kde_ids, result);
      ScanKdeServiceMenusDir(k6_sys, mime, all_are_dirs, any_is_dir,
                             effective_path_count, seen_kde_ids, result);
      ScanFileManagerActionsDir(fma_sys, mime, all_are_dirs, any_is_dir,
                                is_background, seen_fma_ids, result);
    }
  }

  ScanKdeConnectActions(paths, is_background, any_is_dir, result);
  ScanNautilusPythonExtensions(paths, is_background, result);

  return result;
}

static std::string ShellQuote(const std::string& input) {
  g_autofree gchar* quoted = g_shell_quote(input.c_str());
  return quoted != nullptr ? std::string(quoted) : input;
}

static std::string JoinQuoted(const std::vector<std::string>& values) {
  std::string out;
  for (size_t i = 0; i < values.size(); ++i) {
    if (i > 0) out += ' ';
    out += ShellQuote(values[i]);
  }
  return out;
}

static std::string ExpandDesktopExec(const std::string& command,
                                     const std::vector<std::string>& paths) {
  std::vector<std::string> native_paths;
  std::vector<std::string> uris;
  std::vector<std::string> dirs;
  std::vector<std::string> names;
  for (const std::string& p : paths) {
    const std::string n = ToNativePath(p);
    native_paths.push_back(n);
    uris.push_back(ToFileUri(n));
    g_autofree gchar* d = g_path_get_dirname(n.c_str());
    g_autofree gchar* b = g_path_get_basename(n.c_str());
    dirs.emplace_back(d != nullptr ? d : "");
    names.emplace_back(b != nullptr ? b : "");
  }

  std::string expanded;
  expanded.reserve(command.size() + 64);
  bool replaced_placeholder = false;
  for (size_t i = 0; i < command.size(); ++i) {
    if (command[i] == '%' && i + 1 < command.size()) {
      const char code = command[++i];
      switch (code) {
        case 'f':
          if (!native_paths.empty()) expanded += ShellQuote(native_paths.front());
          replaced_placeholder = true;
          break;
        case 'F':
          expanded += JoinQuoted(native_paths);
          replaced_placeholder = true;
          break;
        case 'u':
          if (!uris.empty()) expanded += ShellQuote(uris.front());
          replaced_placeholder = true;
          break;
        case 'U':
          expanded += JoinQuoted(uris);
          replaced_placeholder = true;
          break;
        case 'd':
          if (!dirs.empty()) expanded += ShellQuote(dirs.front());
          replaced_placeholder = true;
          break;
        case 'D':
          expanded += JoinQuoted(dirs);
          replaced_placeholder = true;
          break;
        case 'n':
          if (!names.empty()) expanded += ShellQuote(names.front());
          replaced_placeholder = true;
          break;
        case 'N':
          expanded += JoinQuoted(names);
          replaced_placeholder = true;
          break;
        case '%':
          expanded += '%';
          break;
        default:
          // Ignore unknown field codes like %i, %c, %k.
          break;
      }
    } else {
      expanded += command[i];
    }
  }
  if (!replaced_placeholder && !native_paths.empty()) {
    expanded += ' ';
    expanded += JoinQuoted(native_paths);
  }
  return expanded;
}

static bool RunSystemAction(const std::string& source,
                            const std::string& command,
                            const std::vector<std::string>& paths,
                            const std::string& current_dir) {
  if (command.empty()) {
    return false;
  }

  std::string work_dir = ToNativePath(current_dir);
  if (work_dir.empty() && !paths.empty()) {
    const std::string first = ToNativePath(paths.front());
    if (g_file_test(first.c_str(), G_FILE_TEST_IS_DIR)) {
      work_dir = first;
    } else {
      g_autofree gchar* parent = g_path_get_dirname(first.c_str());
      if (parent != nullptr) work_dir = parent;
    }
  }

  if (source == "nautilusScript") {
    std::string selected_paths;
    std::string selected_uris;
    for (const std::string& p : paths) {
      const std::string n = ToNativePath(p);
      selected_paths += n;
      selected_paths += '\n';
      selected_uris += ToFileUri(n);
      selected_uris += '\n';
    }
    gchar** envp = g_get_environ();
    envp = g_environ_setenv(envp, "NAUTILUS_SCRIPT_SELECTED_FILE_PATHS",
                            selected_paths.c_str(), TRUE);
    envp = g_environ_setenv(envp, "NAUTILUS_SCRIPT_SELECTED_URIS",
                            selected_uris.c_str(), TRUE);
    if (!work_dir.empty()) {
      const std::string cur_uri = ToFileUri(work_dir);
      envp = g_environ_setenv(envp, "NAUTILUS_SCRIPT_CURRENT_URI",
                              cur_uri.c_str(), TRUE);
    }
    gchar* argv[] = {const_cast<gchar*>(command.c_str()), nullptr};
    g_autoptr(GError) error = nullptr;
    const gboolean ok = g_spawn_async(
        work_dir.empty() ? nullptr : work_dir.c_str(), argv, envp,
        G_SPAWN_DEFAULT, nullptr, nullptr, nullptr, &error);
    g_strfreev(envp);
    return ok == TRUE;
  }

  if (source == "kdeServiceMenu" || source == "fileManagerAction") {
    const std::string cmd_line = ExpandDesktopExec(command, paths);
    gint argc = 0;
    gchar** argv = nullptr;
    g_autoptr(GError) parse_err = nullptr;
    if (!g_shell_parse_argv(cmd_line.c_str(), &argc, &argv, &parse_err)) {
      return false;
    }
    g_autoptr(GError) spawn_err = nullptr;
    const gboolean ok = g_spawn_async(
        work_dir.empty() ? nullptr : work_dir.c_str(), argv, nullptr,
        static_cast<GSpawnFlags>(G_SPAWN_SEARCH_PATH), nullptr, nullptr,
        nullptr, &spawn_err);
    g_strfreev(argv);
    return ok == TRUE;
  }

  if (source == "nautilusExtension") {
    if (command.size() < 3 || command[1] != ':') {
      return false;
    }
    g_autofree gchar* py = g_find_program_in_path("python3");
    if (py == nullptr) {
      return false;
    }
    const std::string is_bg = command.substr(0, 1);
    const std::string target = command.substr(2);
    std::vector<std::string> args;
    args.push_back(py);
    args.push_back("-c");
    args.push_back(kNautilusPythonHostScript);
    args.push_back("--activate");
    args.push_back(is_bg);
    args.push_back(target);
    for (const std::string& p : paths) {
      args.push_back(ToNativePath(p));
    }
    std::vector<gchar*> argv;
    argv.reserve(args.size() + 1);
    for (auto& a : args) {
      argv.push_back(const_cast<gchar*>(a.c_str()));
    }
    argv.push_back(nullptr);
    g_autoptr(GError) spawn_err = nullptr;
    return g_spawn_async(work_dir.empty() ? nullptr : work_dir.c_str(),
                         argv.data(), nullptr, G_SPAWN_DEFAULT, nullptr,
                         nullptr, nullptr, &spawn_err) == TRUE;
  }

  if (source == "system" && command.rfind("kdeconnect:", 0) == 0) {
    return RunKdeConnectAction(command.substr(std::strlen("kdeconnect:")),
                               paths);
  }

  return false;
}

static bool OpenInTerminal(const std::string& path_or_uri) {
  std::string dir = ToNativePath(path_or_uri);
  if (!dir.empty() && !g_file_test(dir.c_str(), G_FILE_TEST_IS_DIR)) {
    g_autofree gchar* parent = g_path_get_dirname(dir.c_str());
    if (parent != nullptr) dir = parent;
  }
  const char* candidates[] = {
      "ptyxis",
      "kgx",
      "gnome-terminal",
      "konsole",
      "x-terminal-emulator",
      "kitty",
      "alacritty",
      "xfce4-terminal",
      "xterm",
  };
  for (const char* term : candidates) {
    g_autofree gchar* exe = g_find_program_in_path(term);
    if (exe == nullptr) {
      continue;
    }
    std::vector<std::string> args;
    args.push_back(exe);
    if (!dir.empty()) {
      if (std::strcmp(term, "konsole") == 0) {
        args.push_back("--workdir");
        args.push_back(dir);
      } else if (std::strcmp(term, "gnome-terminal") == 0) {
        args.push_back(std::string("--working-directory=") + dir);
      } else if (std::strcmp(term, "ptyxis") == 0 ||
                 std::strcmp(term, "kgx") == 0) {
        args.push_back(std::string("--working-directory=") + dir);
      } else if (std::strcmp(term, "kitty") == 0) {
        args.push_back("--directory");
        args.push_back(dir);
      } else if (std::strcmp(term, "alacritty") == 0) {
        args.push_back("--working-directory");
        args.push_back(dir);
      } else if (std::strcmp(term, "xfce4-terminal") == 0) {
        args.push_back(std::string("--working-directory=") + dir);
      }
    }
    std::vector<gchar*> argv;
    argv.reserve(args.size() + 1);
    for (auto& a : args) {
      argv.push_back(const_cast<gchar*>(a.c_str()));
    }
    argv.push_back(nullptr);
    g_autoptr(GError) err = nullptr;
    if (g_spawn_async(dir.empty() ? nullptr : dir.c_str(), argv.data(), nullptr,
                      G_SPAWN_SEARCH_PATH, nullptr, nullptr, nullptr, &err)) {
      return true;
    }
  }
  return false;
}

static bool RevealInFileManager(const std::string& path_or_uri) {
  if (path_or_uri.empty()) {
    return false;
  }
  const std::string uri = ToFileUri(path_or_uri);
  g_autoptr(GDBusConnection) conn =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (conn != nullptr) {
    GVariantBuilder builder;
    g_variant_builder_init(&builder, G_VARIANT_TYPE("as"));
    g_variant_builder_add(&builder, "s", uri.c_str());
    g_autoptr(GError) err = nullptr;
    g_autoptr(GVariant) res = g_dbus_connection_call_sync(
        conn, "org.freedesktop.FileManager1", "/org/freedesktop/FileManager1",
        "org.freedesktop.FileManager1", "ShowItems",
        g_variant_new("(ass)", &builder, ""), nullptr, G_DBUS_CALL_FLAGS_NONE,
        2000, nullptr, &err);
    if (res != nullptr) {
      return true;
    }
  }
  const std::string native = ToNativePath(path_or_uri);
  g_autofree gchar* parent = g_file_test(native.c_str(), G_FILE_TEST_IS_DIR)
                                 ? g_strdup(native.c_str())
                                 : g_path_get_dirname(native.c_str());
  if (parent != nullptr) {
    g_autofree gchar* parent_uri = g_filename_to_uri(parent, nullptr, nullptr);
    if (parent_uri != nullptr) {
      return g_app_info_launch_default_for_uri(parent_uri, nullptr, nullptr) ==
             TRUE;
    }
  }
  return false;
}

struct AsyncFileActionsRequest {
  FlMethodCall* method_call = nullptr;
  std::vector<std::string> paths;
  std::string path;
  bool is_background = false;

  ~AsyncFileActionsRequest() {
    if (method_call != nullptr) {
      g_object_unref(method_call);
    }
  }
};

static void DestroyFlValue(gpointer data) {
  if (data != nullptr) {
    fl_value_unref(static_cast<FlValue*>(data));
  }
}

static void RespondAsyncFlValue(GObject* source_object,
                                GAsyncResult* res,
                                gpointer user_data) {
  auto* req = static_cast<AsyncFileActionsRequest*>(user_data);
  g_autoptr(GError) error = nullptr;
  FlValue* val = static_cast<FlValue*>(
      g_task_propagate_pointer(G_TASK(res), &error));
  if (val != nullptr) {
    fl_method_call_respond_success(req->method_call, val, nullptr);
    fl_value_unref(val);
  } else {
    g_autoptr(FlValue) empty = fl_value_new_list();
    fl_method_call_respond_success(req->method_call, empty, nullptr);
  }
  delete req;
}

static void RespondAsyncBool(GObject* source_object,
                             GAsyncResult* res,
                             gpointer user_data) {
  auto* req = static_cast<AsyncFileActionsRequest*>(user_data);
  g_autoptr(GError) error = nullptr;
  const gboolean ok = g_task_propagate_boolean(G_TASK(res), &error);
  g_autoptr(FlValue) val = fl_value_new_bool(ok);
  fl_method_call_respond_success(req->method_call, val, nullptr);
  delete req;
}

static void OpenWithAppsWorker(GTask* task,
                               gpointer source_object,
                               gpointer task_data,
                               GCancellable* cancellable) {
  auto* req = static_cast<AsyncFileActionsRequest*>(task_data);
  FlValue* list = BuildOpenWithApps(req->paths);
  g_task_return_pointer(task, list, DestroyFlValue);
}

static void SystemActionsWorker(GTask* task,
                                gpointer source_object,
                                gpointer task_data,
                                GCancellable* cancellable) {
  auto* req = static_cast<AsyncFileActionsRequest*>(task_data);
  FlValue* list = BuildSystemActions(req->paths, req->is_background);
  g_task_return_pointer(task, list, DestroyFlValue);
}

static void RevealWorker(GTask* task,
                         gpointer source_object,
                         gpointer task_data,
                         GCancellable* cancellable) {
  auto* req = static_cast<AsyncFileActionsRequest*>(task_data);
  g_task_return_boolean(task, RevealInFileManager(req->path) ? TRUE : FALSE);
}

static std::string EscapeDesktopExecArg(const std::string& arg) {
  std::string out = "\"";
  for (char ch : arg) {
    if (ch == '"' || ch == '\\' || ch == '$' || ch == '`') {
      out.push_back('\\');
    }
    out.push_back(ch);
  }
  out.push_back('"');
  return out;
}

static std::string CreateDesktopShortcut(const std::string& path_or_uri,
                                         const std::string& dest_dir_raw) {
  const std::string target = ToNativePath(path_or_uri);
  if (target.empty() || !g_file_test(target.c_str(), G_FILE_TEST_EXISTS)) {
    return "";
  }
  const bool is_dir = g_file_test(target.c_str(), G_FILE_TEST_IS_DIR);
  const bool is_exec =
      !is_dir && g_file_test(target.c_str(), G_FILE_TEST_IS_EXECUTABLE);

  g_autofree gchar* target_dir = g_path_get_dirname(target.c_str());
  const std::string dest_dir = dest_dir_raw.empty()
                                   ? std::string(target_dir ? target_dir : "")
                                   : ToNativePath(dest_dir_raw);
  if (dest_dir.empty()) {
    return "";
  }

  g_autofree gchar* base_c = g_path_get_basename(target.c_str());
  const std::string base = (base_c && base_c[0] != '\0') ? base_c : "Shortcut";

  g_autofree gchar* initial_path =
      g_build_filename(dest_dir.c_str(), (base + ".desktop").c_str(), nullptr);
  std::string desktop_path = initial_path ? initial_path : "";
  int suffix = 2;
  while (!desktop_path.empty() &&
         g_file_test(desktop_path.c_str(), G_FILE_TEST_EXISTS) &&
         suffix < 1000) {
    const std::string candidate_name =
        base + " (" + std::to_string(suffix++) + ").desktop";
    g_autofree gchar* candidate =
        g_build_filename(dest_dir.c_str(), candidate_name.c_str(), nullptr);
    desktop_path = candidate ? candidate : "";
  }
  if (desktop_path.empty()) {
    return "";
  }

  const std::string exec_line =
      is_exec ? EscapeDesktopExecArg(target)
              : ("xdg-open " + EscapeDesktopExecArg(target));
  const char* icon =
      is_dir ? "folder" : (is_exec ? "application-x-executable"
                                   : "text-x-generic");

  std::string content = "[Desktop Entry]\n";
  content += "Version=1.0\n";
  content += "Type=Application\n";
  content += "Name=" + base + "\n";
  content += "Exec=" + exec_line + "\n";
  if (target_dir && target_dir[0] != '\0') {
    content += "Path=" + std::string(target_dir) + "\n";
  }
  content += "Icon=" + std::string(icon) + "\n";
  content += "Terminal=false\n";

  GError* err = nullptr;
  if (!g_file_set_contents(desktop_path.c_str(), content.c_str(),
                           static_cast<gssize>(content.size()), &err)) {
    if (err) {
      g_error_free(err);
    }
    return "";
  }
  ::chmod(desktop_path.c_str(), 0755);
  return desktop_path;
}

static bool ShowOpenWithDialog(GtkWindow* parent_window,
                               const std::vector<std::string>& paths) {
  if (paths.empty()) {
    return false;
  }
  const std::string native_path = ToNativePath(paths.front());
  if (native_path.empty()) {
    return false;
  }
  g_autoptr(GFile) file = g_file_new_for_path(native_path.c_str());
  GtkWidget* dialog =
      gtk_app_chooser_dialog_new(parent_window, GTK_DIALOG_MODAL, file);
  if (dialog == nullptr) {
    return false;
  }
  const gint response = gtk_dialog_run(GTK_DIALOG(dialog));
  bool launched = false;
  if (response == GTK_RESPONSE_OK) {
    g_autoptr(GAppInfo) app_info =
        gtk_app_chooser_get_app_info(GTK_APP_CHOOSER(dialog));
    if (app_info != nullptr) {
      GList* files = nullptr;
      for (const auto& p : paths) {
        const std::string target = ToNativePath(p);
        if (!target.empty()) {
          files = g_list_append(files, g_file_new_for_path(target.c_str()));
        }
      }
      if (files != nullptr) {
        launched = g_app_info_launch(app_info, files, nullptr, nullptr) == TRUE;
        g_list_free_full(files, g_object_unref);
      }
    }
  }
  gtk_widget_destroy(dialog);
  return launched || response == GTK_RESPONSE_CANCEL ||
         response == GTK_RESPONSE_DELETE_EVENT;
}

static void file_actions_method_call_handler(FlMethodChannel* channel,
                                             FlMethodCall* method_call,
                                             gpointer user_data) {
  GtkWindow* parent_window = GTK_WINDOW(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);

  if (std::strcmp(method, "isSupported") == 0) {
    g_autoptr(FlValue) ok = fl_value_new_bool(TRUE);
    fl_method_call_respond_success(method_call, ok, nullptr);
  } else if (std::strcmp(method, "getOpenWithApps") == 0) {
    auto* req = new AsyncFileActionsRequest();
    req->method_call = FL_METHOD_CALL(g_object_ref(method_call));
    req->paths = ExtractStringList(args, "paths");
    g_autoptr(GTask) task =
        g_task_new(nullptr, nullptr, RespondAsyncFlValue, req);
    g_task_set_task_data(task, req, nullptr);
    g_task_run_in_thread(task, OpenWithAppsWorker);
  } else if (std::strcmp(method, "openWithApp") == 0) {
    const std::string app_id = ExtractString(args, "appId");
    const auto paths = ExtractStringList(args, "paths");
    g_autoptr(FlValue) ok =
        fl_value_new_bool(LaunchWithApp(parent_window, app_id, paths));
    fl_method_call_respond_success(method_call, ok, nullptr);
  } else if (std::strcmp(method, "showOpenWithDialog") == 0) {
    const auto paths = ExtractStringList(args, "paths");
    g_autoptr(FlValue) ok =
        fl_value_new_bool(ShowOpenWithDialog(parent_window, paths));
    fl_method_call_respond_success(method_call, ok, nullptr);
  } else if (std::strcmp(method, "getSystemActions") == 0) {
    auto* req = new AsyncFileActionsRequest();
    req->method_call = FL_METHOD_CALL(g_object_ref(method_call));
    req->paths = ExtractStringList(args, "paths");
    req->is_background = ExtractBool(args, "isBackground", false);
    g_autoptr(GTask) task =
        g_task_new(nullptr, nullptr, RespondAsyncFlValue, req);
    g_task_set_task_data(task, req, nullptr);
    g_task_run_in_thread(task, SystemActionsWorker);
  } else if (std::strcmp(method, "runSystemAction") == 0) {
    const std::string source = ExtractString(args, "source");
    const std::string command = ExtractString(args, "command");
    const auto paths = ExtractStringList(args, "paths");
    const std::string current_dir = ExtractString(args, "currentDirectory");
    g_autoptr(FlValue) ok = fl_value_new_bool(
        RunSystemAction(source, command, paths, current_dir));
    fl_method_call_respond_success(method_call, ok, nullptr);
  } else if (std::strcmp(method, "openInTerminal") == 0) {
    const std::string path = ExtractString(args, "path");
    g_autoptr(FlValue) ok = fl_value_new_bool(OpenInTerminal(path));
    fl_method_call_respond_success(method_call, ok, nullptr);
  } else if (std::strcmp(method, "revealInFileManager") == 0) {
    auto* req = new AsyncFileActionsRequest();
    req->method_call = FL_METHOD_CALL(g_object_ref(method_call));
    req->path = ExtractString(args, "path");
    g_autoptr(GTask) task = g_task_new(nullptr, nullptr, RespondAsyncBool, req);
    g_task_set_task_data(task, req, nullptr);
    g_task_run_in_thread(task, RevealWorker);
  } else if (std::strcmp(method, "createShortcut") == 0) {
    const std::string path = ExtractString(args, "path");
    const std::string dest_dir = ExtractString(args, "destinationDir");
    const std::string created = CreateDesktopShortcut(path, dest_dir);
    if (created.empty()) {
      fl_method_call_respond_success(method_call, nullptr, nullptr);
    } else {
      g_autoptr(FlValue) val = fl_value_new_string(created.c_str());
      fl_method_call_respond_success(method_call, val, nullptr);
    }
  } else {
    fl_method_call_respond_not_implemented(method_call, nullptr);
  }
}

}  // namespace

namespace libadwaitter {

void RegisterFileActionsBridge(FlPluginRegistrar* registrar,
                               GtkWindow* window) {
  FlBinaryMessenger* messenger = fl_plugin_registrar_get_messenger(registrar);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      messenger, kFileActionsChannelName, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      channel, file_actions_method_call_handler, window, nullptr);
}

}  // namespace libadwaitter
