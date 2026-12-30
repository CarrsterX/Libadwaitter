#include "file_actions/file_actions_bridge.h"

#include "common/sandbox_env.h"

#include <gio/gdesktopappinfo.h>
#include <gio/gio.h>
#include <gdk/gdk.h>

#include <algorithm>
#include <cstring>
#include <errno.h>
#include <limits.h>
#include <mutex>
#include <poll.h>
#include <set>
#include <signal.h>
#include <stdlib.h>
#include <string>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include <unordered_map>
#include <vector>

namespace {

const char* kFileActionsChannelName = "libadwaitter/file_actions";

struct CachedSystemAction {
  std::string source;
  std::string command;
};

std::mutex g_actions_cache_mutex;
std::unordered_map<std::string, CachedSystemAction> g_discovered_actions_cache;

static bool IsPathWithinDirectory(const std::string& path,
                                  const std::string& dir) {
  if (path.empty() || dir.empty()) return false;
  g_autofree gchar* parent_c = g_path_get_dirname(path.c_str());
  g_autofree gchar* base_c = g_path_get_basename(path.c_str());
  if (parent_c == nullptr || base_c == nullptr || base_c[0] == '\0' ||
      std::strcmp(base_c, ".") == 0 || std::strcmp(base_c, "..") == 0 ||
      std::strchr(base_c, '/') != nullptr) {
    return false;
  }
  char resolved_parent[PATH_MAX];
  char resolved_dir[PATH_MAX];
  if (::realpath(parent_c, resolved_parent) == nullptr ||
      ::realpath(dir.c_str(), resolved_dir) == nullptr) {
    return false;
  }
  const std::string p(resolved_parent);
  const std::string d(resolved_dir);
  if (p == d) {
    return g_file_test(path.c_str(), G_FILE_TEST_IS_REGULAR) == TRUE;
  }
  const std::string prefix = (d.back() == '/') ? d : (d + '/');
  return p.compare(0, prefix.size(), prefix) == 0 &&
         g_file_test(path.c_str(), G_FILE_TEST_IS_REGULAR) == TRUE;
}

static std::string ToNativePath(const std::string& path_or_uri) {
  std::string raw = path_or_uri;
  if (path_or_uri.rfind("file://", 0) == 0) {
    g_autofree gchar* filename =
        g_filename_from_uri(path_or_uri.c_str(), nullptr, nullptr);
    if (filename != nullptr) {
      raw.assign(filename);
    }
  }
  if (!raw.empty() && raw[0] != '/') {
    g_autofree gchar* canonical = g_canonicalize_filename(raw.c_str(), nullptr);
    if (canonical != nullptr) {
      return std::string(canonical);
    }
  }
  return raw;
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
      if (!g_variant_is_object_path(device_path.c_str())) {
        continue;
      }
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
  if (!g_variant_is_object_path(share_path.c_str())) {
    return false;
  }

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

def _pump_glib(timeout_ms=260):
    ctx = _REAL_GLIB.MainContext.default() if _REAL_GLIB is not None else None
    if ctx is None:
        return
    deadline = _time.monotonic() + (timeout_ms / 1000.0)
    # Give async D-Bus calls (e.g. GSConnect ObjectManager and DBusActionGroup)
    # enough time to receive replies without stalling excessively.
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
            if idle_ticks >= 8:
                break
        _time.sleep(0.01)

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
        _pump_glib(260)
        for prov in providers:
            try:
                _invoke_provider(prov, files, is_bg)
            except Exception:
                pass
        _pump_glib(260)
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

def _unesc(s):
    return (s or "").replace("\\\\", "\\")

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
        target = _unesc(sys.argv[3] if len(sys.argv) > 3 else "")
        paths = sys.argv[4:]
        if "::" not in target:
            sys.exit(1)
        ext_file, idx_str = target.rsplit("::", 1)
        idx = int(idx_str)
        # Validate the entry's parent directory (not realpath of the file itself)
        # so symlinked extensions inside nautilus-python/extensions (like
        # nautilus-gsconnect.py) remain allowed while path traversal is blocked.
        abs_ext = os.path.abspath(ext_file)
        ext_dir = os.path.realpath(os.path.dirname(abs_ext))
        ext_name = os.path.basename(abs_ext)
        allowed = False
        if ext_name.endswith(".py") and not ext_name.startswith(".") and os.path.isfile(abs_ext):
            for d in _ext_dirs():
                if os.path.realpath(d) == ext_dir:
                    allowed = True
                    break
        if not allowed:
            sys.exit(1)
        files = [_FakeFileInfo(p) for p in paths]
        items = _collect_items(abs_ext, files, is_bg)
        if 0 <= idx < len(items):
            items[idx][1].activate()
            _pump_glib(220)
            try:
                from gi.repository import Gio as _gio
                _gio.bus_get_sync(_gio.BusType.SESSION, None).flush_sync(None)
            except Exception:
                pass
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

  GPid child_pid = 0;
  gint stdout_fd = -1;
  g_autoptr(GError) err = nullptr;
  if (!g_spawn_async_with_pipes(
          nullptr, argv.data(), nullptr,
          static_cast<GSpawnFlags>(G_SPAWN_DO_NOT_REAP_CHILD |
                                   G_SPAWN_STDERR_TO_DEV_NULL),
          nullptr, nullptr, &child_pid, nullptr, &stdout_fd, nullptr, &err) ||
      stdout_fd < 0) {
    return;
  }

  std::string stdout_str;
  const gint64 deadline_us = g_get_monotonic_time() + 3000 * G_TIME_SPAN_MILLISECOND;
  char buf[4096];
  bool timed_out = false;
  while (true) {
    const gint64 remaining_us = deadline_us - g_get_monotonic_time();
    if (remaining_us <= 0) {
      timed_out = true;
      break;
    }
    struct pollfd pfd {};
    pfd.fd = stdout_fd;
    pfd.events = POLLIN;
    int timeout_ms = static_cast<int>(remaining_us / 1000);
    if (timeout_ms < 1) timeout_ms = 1;
    int pr = poll(&pfd, 1, timeout_ms);
    if (pr < 0) {
      if (errno == EINTR) continue;
      break;
    }
    if (pr == 0) {
      timed_out = true;
      break;
    }
    ssize_t n = read(stdout_fd, buf, sizeof(buf));
    if (n > 0) {
      stdout_str.append(buf, static_cast<size_t>(n));
      if (stdout_str.size() > 512 * 1024) {
        timed_out = true;
        break;
      }
    } else if (n == -1 && errno == EINTR) {
      continue;
    } else {
      break;
    }
  }
  close(stdout_fd);
  if (timed_out) {
    kill(child_pid, SIGKILL);
  }
  int wait_status = 0;
  while (waitpid(child_pid, &wait_status, 0) == -1 && errno == EINTR) {
  }
  g_spawn_close_pid(child_pid);
  if (timed_out || stdout_str.empty()) {
    return;
  }
  gchar** lines = g_strsplit(stdout_str.c_str(), "\n", -1);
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

  {
    std::lock_guard<std::mutex> lock(g_actions_cache_mutex);
    if (g_discovered_actions_cache.size() > 2048) {
      g_discovered_actions_cache.clear();
    }
    const size_t count = fl_value_get_length(result);
    for (size_t i = 0; i < count; ++i) {
      FlValue* item = fl_value_get_list_value(result, i);
      if (item == nullptr || fl_value_get_type(item) != FL_VALUE_TYPE_MAP) {
        continue;
      }
      const std::string id = ExtractString(item, "id");
      const std::string source = ExtractString(item, "source");
      const std::string command = ExtractString(item, "command");
      if (!id.empty() && !source.empty() && !command.empty()) {
        g_discovered_actions_cache[id] = CachedSystemAction{source, command};
      }
    }
  }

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

static bool IsPosixShellExecutable(const std::string& exe) {
  g_autofree gchar* base = g_path_get_basename(exe.c_str());
  if (base == nullptr) return false;
  return std::strcmp(base, "sh") == 0 || std::strcmp(base, "bash") == 0 ||
         std::strcmp(base, "dash") == 0 || std::strcmp(base, "zsh") == 0 ||
         std::strcmp(base, "ash") == 0 || std::strcmp(base, "ksh") == 0;
}

static std::string EscapeInsideSingleQuotes(const std::string& input) {
  std::string out;
  out.reserve(input.size() + 8);
  for (char ch : input) {
    if (ch == '\'') {
      out += "'\\''";
    } else {
      out += ch;
    }
  }
  return out;
}

static std::string JoinSingleQuotedContent(
    const std::vector<std::string>& values) {
  std::string out;
  for (size_t i = 0; i < values.size(); ++i) {
    if (i > 0) out += ' ';
    out += EscapeInsideSingleQuotes(values[i]);
  }
  return out;
}

static std::string ExpandShellScriptPlaceholders(
    const std::string& script,
    const std::vector<std::string>& native_paths,
    const std::vector<std::string>& uris,
    const std::vector<std::string>& dirs,
    const std::vector<std::string>& names,
    bool* replaced_placeholder) {
  enum class QuoteState { kUnquoted, kSingle, kDouble };

  auto emit_value = [](QuoteState state, const std::string& val,
                       bool is_list, const std::vector<std::string>& list_vals,
                       std::string* out) {
    if (state == QuoteState::kSingle) {
      *out += is_list ? JoinSingleQuotedContent(list_vals)
                      : EscapeInsideSingleQuotes(val);
    } else if (state == QuoteState::kDouble) {
      // Close the active double-quoted segment, emit POSIX single-quoted
      // literal data, and reopen double quotes so $(...), `...`, and $VAR
      // can never be expanded by the shell.
      *out += '"';
      *out += is_list ? JoinQuoted(list_vals) : ShellQuote(val);
      *out += '"';
    } else {
      *out += is_list ? JoinQuoted(list_vals) : ShellQuote(val);
    }
  };

  auto emit_code = [&](QuoteState state, char code, std::string* out) -> bool {
    switch (code) {
      case 'f':
        if (!native_paths.empty()) {
          emit_value(state, native_paths.front(), false, native_paths, out);
        }
        *replaced_placeholder = true;
        return true;
      case 'F':
        emit_value(state, std::string(), true, native_paths, out);
        *replaced_placeholder = true;
        return true;
      case 'u':
        if (!uris.empty()) emit_value(state, uris.front(), false, uris, out);
        *replaced_placeholder = true;
        return true;
      case 'U':
        emit_value(state, std::string(), true, uris, out);
        *replaced_placeholder = true;
        return true;
      case 'd':
        if (!dirs.empty()) emit_value(state, dirs.front(), false, dirs, out);
        *replaced_placeholder = true;
        return true;
      case 'D':
        emit_value(state, std::string(), true, dirs, out);
        *replaced_placeholder = true;
        return true;
      case 'n':
        if (!names.empty()) emit_value(state, names.front(), false, names, out);
        *replaced_placeholder = true;
        return true;
      case 'N':
        emit_value(state, std::string(), true, names, out);
        *replaced_placeholder = true;
        return true;
      case '%':
        *out += '%';
        return true;
      default:
        return false;
    }
  };

  QuoteState state = QuoteState::kUnquoted;
  bool escaped = false;
  std::string out;
  out.reserve(script.size() + 64);

  for (size_t i = 0; i < script.size(); ++i) {
    const char ch = script[i];
    if (escaped) {
      escaped = false;
      out += ch;
      continue;
    }
    if (state != QuoteState::kSingle && ch == '\\') {
      escaped = true;
      out += ch;
      continue;
    }
    // When unquoted, unwrap standalone quoted placeholders like "%f" or '%F'
    // and emit POSIX-safe ShellQuote directly.
    if (state == QuoteState::kUnquoted && (ch == '"' || ch == '\'') &&
        i + 3 < script.size() && script[i + 1] == '%' && script[i + 3] == ch) {
      const char code = script[i + 2];
      if (code == 'f' || code == 'F' || code == 'u' || code == 'U' ||
          code == 'd' || code == 'D' || code == 'n' || code == 'N') {
        i += 3;
        emit_code(QuoteState::kUnquoted, code, &out);
        continue;
      }
    }
    if (ch == '\'' && state != QuoteState::kDouble) {
      state = (state == QuoteState::kSingle) ? QuoteState::kUnquoted
                                             : QuoteState::kSingle;
      out += ch;
      continue;
    }
    if (ch == '"' && state != QuoteState::kSingle) {
      state = (state == QuoteState::kDouble) ? QuoteState::kUnquoted
                                             : QuoteState::kDouble;
      out += ch;
      continue;
    }
    if (ch == '%' && i + 1 < script.size()) {
      const char code = script[++i];
      emit_code(state, code, &out);
    } else {
      out += ch;
    }
  }
  return out;
}

static bool BuildDesktopExecArgv(const std::string& command,
                                 const std::vector<std::string>& paths,
                                 std::vector<std::string>* out_argv) {
  gint argc = 0;
  gchar** raw_argv = nullptr;
  g_autoptr(GError) parse_err = nullptr;
  if (!g_shell_parse_argv(command.c_str(), &argc, &raw_argv, &parse_err) ||
      argc <= 0 || raw_argv == nullptr) {
    if (raw_argv != nullptr) g_strfreev(raw_argv);
    return false;
  }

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

  const bool is_shell = IsPosixShellExecutable(raw_argv[0]);
  bool next_is_shell_script = false;
  bool replaced_placeholder = false;

  for (gint i = 0; i < argc; ++i) {
    const std::string tok(raw_argv[i]);
    if (is_shell && next_is_shell_script) {
      next_is_shell_script = false;
      out_argv->push_back(ExpandShellScriptPlaceholders(
          tok, native_paths, uris, dirs, names, &replaced_placeholder));
      continue;
    }
    if (is_shell && i > 0 && tok == "-c") {
      next_is_shell_script = true;
      out_argv->push_back(tok);
      continue;
    }

    if (tok == "%F") {
      out_argv->insert(out_argv->end(), native_paths.begin(),
                       native_paths.end());
      replaced_placeholder = true;
      continue;
    }
    if (tok == "%U") {
      out_argv->insert(out_argv->end(), uris.begin(), uris.end());
      replaced_placeholder = true;
      continue;
    }
    if (tok == "%D") {
      out_argv->insert(out_argv->end(), dirs.begin(), dirs.end());
      replaced_placeholder = true;
      continue;
    }
    if (tok == "%N") {
      out_argv->insert(out_argv->end(), names.begin(), names.end());
      replaced_placeholder = true;
      continue;
    }
    if (tok == "%f") {
      if (!native_paths.empty()) out_argv->push_back(native_paths.front());
      replaced_placeholder = true;
      continue;
    }
    if (tok == "%u") {
      if (!uris.empty()) out_argv->push_back(uris.front());
      replaced_placeholder = true;
      continue;
    }
    if (tok == "%d") {
      if (!dirs.empty()) out_argv->push_back(dirs.front());
      replaced_placeholder = true;
      continue;
    }
    if (tok == "%n") {
      if (!names.empty()) out_argv->push_back(names.front());
      replaced_placeholder = true;
      continue;
    }
    if (tok.size() == 2 && tok[0] == '%' && tok[1] != '%') {
      // Ignore standalone deprecated/unknown field codes (%i, %c, %k, etc.).
      continue;
    }

    std::string expanded;
    expanded.reserve(tok.size() + 32);
    for (size_t j = 0; j < tok.size(); ++j) {
      if (tok[j] == '%' && j + 1 < tok.size()) {
        const char code = tok[++j];
        switch (code) {
          case 'f':
            if (!native_paths.empty()) expanded += native_paths.front();
            replaced_placeholder = true;
            break;
          case 'u':
            if (!uris.empty()) expanded += uris.front();
            replaced_placeholder = true;
            break;
          case 'd':
            if (!dirs.empty()) expanded += dirs.front();
            replaced_placeholder = true;
            break;
          case 'n':
            if (!names.empty()) expanded += names.front();
            replaced_placeholder = true;
            break;
          case '%':
            expanded += '%';
            break;
          default:
            break;
        }
      } else {
        expanded += tok[j];
      }
    }
    out_argv->push_back(std::move(expanded));
  }

  g_strfreev(raw_argv);

  if (!replaced_placeholder && !native_paths.empty()) {
    out_argv->insert(out_argv->end(), native_paths.begin(), native_paths.end());
  }
  return !out_argv->empty();
}

static bool RunSystemAction(const std::string& id,
                            const std::vector<std::string>& paths,
                            const std::string& current_dir) {
  if (id.empty()) {
    return false;
  }

  CachedSystemAction action;
  {
    std::lock_guard<std::mutex> lock(g_actions_cache_mutex);
    auto it = g_discovered_actions_cache.find(id);
    if (it == g_discovered_actions_cache.end()) {
      return false;
    }
    action = it->second;
  }

  const std::string& source = action.source;
  const std::string& command = action.command;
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
    const char* data_home = g_get_user_data_dir();
    if (data_home == nullptr || data_home[0] == '\0') {
      return false;
    }
    g_autofree gchar* scripts_dir =
        g_build_filename(data_home, "nautilus", "scripts", nullptr);
    if (scripts_dir == nullptr ||
        !IsPathWithinDirectory(command, scripts_dir)) {
      return false;
    }
    std::string selected_paths;
    std::string selected_uris;
    for (const std::string& p : paths) {
      const std::string n = ToNativePath(p);
      if (n.find('\n') != std::string::npos ||
          n.find('\r') != std::string::npos) {
        return false;
      }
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
    std::vector<std::string> argv_storage;
    if (!BuildDesktopExecArgv(command, paths, &argv_storage)) {
      return false;
    }
    std::vector<gchar*> argv;
    argv.reserve(argv_storage.size() + 1);
    for (auto& a : argv_storage) {
      argv.push_back(const_cast<gchar*>(a.c_str()));
    }
    argv.push_back(nullptr);
    g_autoptr(GError) spawn_err = nullptr;
    const gboolean ok = g_spawn_async(
        work_dir.empty() ? nullptr : work_dir.c_str(), argv.data(), nullptr,
        static_cast<GSpawnFlags>(G_SPAWN_SEARCH_PATH), nullptr, nullptr,
        nullptr, &spawn_err);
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

static bool IsExecutableFile(const std::string& path_or_uri) {
  const std::string native = ToNativePath(path_or_uri);
  if (native.empty() || g_file_test(native.c_str(), G_FILE_TEST_IS_DIR) ||
      !g_file_test(native.c_str(), G_FILE_TEST_EXISTS)) {
    return false;
  }
  if (!g_file_test(native.c_str(), G_FILE_TEST_IS_EXECUTABLE)) {
    return false;
  }

  g_autofree gchar* base = g_path_get_basename(native.c_str());
  if (base != nullptr) {
    const std::string lower = AsciiLower(base);
    const char* exts[] = {
        ".appimage", ".sh", ".bash", ".zsh", ".run",
        ".bin",      ".py", ".pl",   ".rb",  ".desktop",
    };
    for (const char* ext : exts) {
      const size_t ext_len = std::strlen(ext);
      if (lower.size() > ext_len &&
          lower.compare(lower.size() - ext_len, ext_len, ext) == 0) {
        return true;
      }
    }
  }

  // Sniff ELF magic bytes or shebang header (covers extensionless binaries
  // and scripts while avoiding false positives on FAT/NTFS +x data files).
  FILE* fp = std::fopen(native.c_str(), "rb");
  if (fp != nullptr) {
    unsigned char header[4] = {};
    const size_t n = std::fread(header, 1, sizeof(header), fp);
    std::fclose(fp);
    if (n >= 4 && header[0] == 0x7F && header[1] == 'E' && header[2] == 'L' &&
        header[3] == 'F') {
      return true;
    }
    if (n >= 2 && header[0] == '#' && header[1] == '!') {
      return true;
    }
  }

  const std::string mime = DetectContentType(native);
  return g_content_type_can_be_executable(mime.c_str()) == TRUE;
}

static bool RunExecutableFile(GtkWindow* parent_window,
                              const std::string& path_or_uri,
                              bool in_terminal,
                              bool as_admin) {
  const std::string native = ToNativePath(path_or_uri);
  if (native.empty() || native[0] != '/' || !IsExecutableFile(native)) {
    return false;
  }
  g_autofree gchar* parent_dir = g_path_get_dirname(native.c_str());
  const std::string dir = parent_dir != nullptr ? std::string(parent_dir) : "";

  std::string pkexec_path;
  if (as_admin) {
    if (!libadwaitter::CheckPolkitElevationSupport(&pkexec_path, nullptr)) {
      return false;
    }
  }

  if (!in_terminal) {
    if (as_admin) {
      const std::string env_path = libadwaitter::ResolveFixedEnvPath();
      if (env_path.empty()) {
        return false;
      }
      std::vector<std::string> args;
      args.push_back(pkexec_path);
      args.push_back(env_path);
      // Only forward minimal display authentication variables; never forward
      // XDG_RUNTIME_DIR or DBUS_SESSION_BUS_ADDRESS to root processes.
      const char* preserved_vars[] = {
          "DISPLAY",
          "WAYLAND_DISPLAY",
          "XAUTHORITY",
      };
      for (const char* var : preserved_vars) {
        const char* val = g_getenv(var);
        if (val != nullptr && val[0] != '\0') {
          args.push_back(std::string(var) + "=" + val);
        }
      }
      args.push_back("--");
      args.push_back(native);
      std::vector<gchar*> argv;
      argv.reserve(args.size() + 1);
      for (auto& a : args) {
        argv.push_back(const_cast<gchar*>(a.c_str()));
      }
      argv.push_back(nullptr);
      g_autoptr(GError) err = nullptr;
      return g_spawn_async(dir.empty() ? nullptr : dir.c_str(), argv.data(),
                           nullptr, G_SPAWN_DEFAULT, nullptr, nullptr, nullptr,
                           &err) == TRUE;
    }
    const std::string lower = AsciiLower(native);
    if (lower.size() > 8 &&
        lower.compare(lower.size() - 8, 8, ".desktop") == 0) {
      g_autoptr(GDesktopAppInfo) desktop_info =
          g_desktop_app_info_new_from_filename(native.c_str());
      if (desktop_info != nullptr) {
        GdkDisplay* display =
            parent_window != nullptr
                ? gtk_widget_get_display(GTK_WIDGET(parent_window))
                : gdk_display_get_default();
        g_autoptr(GAppLaunchContext) ctx =
            display != nullptr
                ? G_APP_LAUNCH_CONTEXT(
                      gdk_display_get_app_launch_context(display))
                : nullptr;
        g_autoptr(GError) err = nullptr;
        return g_app_info_launch(G_APP_INFO(desktop_info), nullptr, ctx,
                                 &err) == TRUE;
      }
    }
    gchar* argv[] = {const_cast<gchar*>(native.c_str()), nullptr};
    g_autoptr(GError) err = nullptr;
    return g_spawn_async(dir.empty() ? nullptr : dir.c_str(), argv, nullptr,
                         G_SPAWN_DEFAULT, nullptr, nullptr, nullptr,
                         &err) == TRUE;
  }

  const std::string quoted = ShellQuote(native);
  const std::string run_cmd =
      as_admin ? (ShellQuote(pkexec_path) + " " + quoted) : quoted;
  const std::string shell_cmd =
      run_cmd +
      "; status=$?; echo; printf 'Process exited with code %s. Press Enter to "
      "close...' \"$status\"; read -r _";

  const char* candidates[] = {
      "ptyxis",
      "kgx",
      "gnome-terminal",
      "konsole",
      "kitty",
      "alacritty",
      "xfce4-terminal",
      "x-terminal-emulator",
      "xterm",
  };
  for (const char* term : candidates) {
    g_autofree gchar* exe = g_find_program_in_path(term);
    if (exe == nullptr) {
      continue;
    }
    std::vector<std::string> args;
    args.push_back(exe);
    if (std::strcmp(term, "konsole") == 0) {
      if (!dir.empty()) {
        args.push_back("--workdir");
        args.push_back(dir);
      }
      args.push_back("-e");
    } else if (std::strcmp(term, "gnome-terminal") == 0 ||
               std::strcmp(term, "ptyxis") == 0 ||
               std::strcmp(term, "kgx") == 0) {
      if (!dir.empty()) {
        args.push_back(std::string("--working-directory=") + dir);
      }
      args.push_back("--");
    } else if (std::strcmp(term, "kitty") == 0) {
      if (!dir.empty()) {
        args.push_back("--directory");
        args.push_back(dir);
      }
    } else if (std::strcmp(term, "alacritty") == 0) {
      if (!dir.empty()) {
        args.push_back("--working-directory");
        args.push_back(dir);
      }
      args.push_back("-e");
    } else if (std::strcmp(term, "xfce4-terminal") == 0) {
      if (!dir.empty()) {
        args.push_back(std::string("--working-directory=") + dir);
      }
      args.push_back("-e");
    } else {
      args.push_back("-e");
    }
    args.push_back("/bin/sh");
    args.push_back("-c");
    args.push_back(shell_cmd);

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

static bool ContainsControlChars(const std::string& value) {
  for (unsigned char ch : value) {
    if (ch == '\r' || ch == '\n' || ch == '\0') {
      return true;
    }
  }
  return false;
}

static std::string StripControlChars(const std::string& value) {
  std::string out;
  out.reserve(value.size());
  for (unsigned char ch : value) {
    if (ch >= 0x20 && ch != 0x7f) {
      out.push_back(static_cast<char>(ch));
    }
  }
  return out;
}

static std::string EscapeDesktopExecArg(const std::string& arg) {
  std::string out = "\"";
  for (char ch : arg) {
    if (ch == '%') {
      out += "%%";
      continue;
    }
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
  if (target.empty() || ContainsControlChars(target) ||
      !g_file_test(target.c_str(), G_FILE_TEST_EXISTS)) {
    return "";
  }
  const bool is_dir = g_file_test(target.c_str(), G_FILE_TEST_IS_DIR);
  const bool is_exec =
      !is_dir && g_file_test(target.c_str(), G_FILE_TEST_IS_EXECUTABLE);

  g_autofree gchar* target_dir = g_path_get_dirname(target.c_str());
  const std::string dest_dir = dest_dir_raw.empty()
                                   ? std::string(target_dir ? target_dir : "")
                                   : ToNativePath(dest_dir_raw);
  if (dest_dir.empty() || ContainsControlChars(dest_dir)) {
    return "";
  }

  g_autofree gchar* base_c = g_path_get_basename(target.c_str());
  const std::string safe_base =
      StripControlChars((base_c && base_c[0] != '\0') ? base_c : "Shortcut");
  const std::string base = safe_base.empty() ? "Shortcut" : safe_base;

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
  if (desktop_path.empty() ||
      g_file_test(desktop_path.c_str(), G_FILE_TEST_EXISTS)) {
    return "";
  }

  const std::string exec_line =
      is_exec ? EscapeDesktopExecArg(target)
              : ("xdg-open " + EscapeDesktopExecArg(target));
  const char* icon =
      is_dir ? "folder" : (is_exec ? "application-x-executable"
                                   : "text-x-generic");

  g_autoptr(GKeyFile) key_file = g_key_file_new();
  g_key_file_set_string(key_file, "Desktop Entry", "Version", "1.0");
  g_key_file_set_string(key_file, "Desktop Entry", "Type", "Application");
  g_key_file_set_string(key_file, "Desktop Entry", "Name", base.c_str());
  g_key_file_set_string(key_file, "Desktop Entry", "Exec", exec_line.c_str());
  if (target_dir && target_dir[0] != '\0') {
    g_key_file_set_string(key_file, "Desktop Entry", "Path", target_dir);
  }
  g_key_file_set_string(key_file, "Desktop Entry", "Icon", icon);
  g_key_file_set_boolean(key_file, "Desktop Entry", "Terminal", FALSE);

  gsize content_len = 0;
  g_autoptr(GError) serialize_err = nullptr;
  g_autofree gchar* content =
      g_key_file_to_data(key_file, &content_len, &serialize_err);
  if (content == nullptr) {
    return "";
  }

  g_autoptr(GError) err = nullptr;
  if (!g_file_set_contents(desktop_path.c_str(), content,
                           static_cast<gssize>(content_len), &err)) {
    return "";
  }
  ::chmod(desktop_path.c_str(), 0755);
  return desktop_path;
}

struct OpenWithDialogAsyncContext {
  FlMethodCall* method_call = nullptr;
  std::vector<std::string> paths;
};

static void on_open_with_dialog_response(GtkDialog* dialog,
                                         gint response,
                                         gpointer user_data) {
  auto* ctx = static_cast<OpenWithDialogAsyncContext*>(user_data);
  bool launched = false;
  if (response == GTK_RESPONSE_OK) {
    g_autoptr(GAppInfo) app_info =
        gtk_app_chooser_get_app_info(GTK_APP_CHOOSER(dialog));
    if (app_info != nullptr) {
      GList* files = nullptr;
      for (const auto& p : ctx->paths) {
        const std::string target = ToNativePath(p);
        if (!target.empty()) {
          files = g_list_append(files, g_file_new_for_path(target.c_str()));
        }
      }
      if (files != nullptr) {
        GdkDisplay* display = gtk_widget_get_display(GTK_WIDGET(dialog));
        if (display == nullptr) {
          display = gdk_display_get_default();
        }
        g_autoptr(GAppLaunchContext) launch_ctx =
            display != nullptr
                ? G_APP_LAUNCH_CONTEXT(
                      gdk_display_get_app_launch_context(display))
                : nullptr;
        launched =
            g_app_info_launch(app_info, files, launch_ctx, nullptr) == TRUE;
        g_list_free_full(files, g_object_unref);
      }
    }
  }
  const bool ok = launched || response == GTK_RESPONSE_CANCEL ||
                  response == GTK_RESPONSE_DELETE_EVENT;
  g_autoptr(FlValue) res = fl_value_new_bool(ok);
  fl_method_call_respond_success(ctx->method_call, res, nullptr);
  g_object_unref(ctx->method_call);
  delete ctx;
  gtk_widget_destroy(GTK_WIDGET(dialog));
}

static void ShowOpenWithDialogAsync(GtkWindow* parent_window,
                                    const std::vector<std::string>& paths,
                                    FlMethodCall* method_call) {
  if (paths.empty()) {
    g_autoptr(FlValue) ok = fl_value_new_bool(FALSE);
    fl_method_call_respond_success(method_call, ok, nullptr);
    return;
  }
  const std::string native_path = ToNativePath(paths.front());
  if (native_path.empty()) {
    g_autoptr(FlValue) ok = fl_value_new_bool(FALSE);
    fl_method_call_respond_success(method_call, ok, nullptr);
    return;
  }
  g_autoptr(GFile) file = g_file_new_for_path(native_path.c_str());
  GtkWidget* dialog =
      gtk_app_chooser_dialog_new(parent_window, GTK_DIALOG_MODAL, file);
  if (dialog == nullptr) {
    g_autoptr(FlValue) ok = fl_value_new_bool(FALSE);
    fl_method_call_respond_success(method_call, ok, nullptr);
    return;
  }
  auto* ctx = new OpenWithDialogAsyncContext{
      FL_METHOD_CALL(g_object_ref(method_call)), paths};
  g_signal_connect(dialog, "response", G_CALLBACK(on_open_with_dialog_response),
                   ctx);
  gtk_widget_show(dialog);
}

struct FileActionsBridgeState {
  FlMethodChannel* channel = nullptr;
  GWeakRef window_ref;
};

static void file_actions_bridge_state_free(gpointer data) {
  auto* state = static_cast<FileActionsBridgeState*>(data);
  if (state == nullptr) return;
  if (state->channel != nullptr) {
    fl_method_channel_set_method_call_handler(state->channel, nullptr, nullptr,
                                              nullptr);
  }
  g_weak_ref_clear(&state->window_ref);
  g_clear_object(&state->channel);
  g_free(state);
}

static void file_actions_method_call_handler(FlMethodChannel* channel,
                                             FlMethodCall* method_call,
                                             gpointer user_data) {
  auto* state = static_cast<FileActionsBridgeState*>(user_data);
  g_autoptr(GtkWindow) parent_window =
      state != nullptr ? GTK_WINDOW(g_weak_ref_get(&state->window_ref))
                       : nullptr;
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
    ShowOpenWithDialogAsync(parent_window, paths, method_call);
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
    const std::string id = ExtractString(args, "id");
    const auto paths = ExtractStringList(args, "paths");
    const std::string current_dir = ExtractString(args, "currentDirectory");
    g_autoptr(FlValue) ok =
        fl_value_new_bool(RunSystemAction(id, paths, current_dir));
    fl_method_call_respond_success(method_call, ok, nullptr);
  } else if (std::strcmp(method, "isExecutable") == 0) {
    const std::string path = ExtractString(args, "path");
    g_autoptr(FlValue) ok = fl_value_new_bool(IsExecutableFile(path));
    fl_method_call_respond_success(method_call, ok, nullptr);
  } else if (std::strcmp(method, "runExecutable") == 0) {
    const std::string path = ExtractString(args, "path");
    const bool in_terminal = ExtractBool(args, "inTerminal", false);
    const bool as_admin = ExtractBool(args, "asAdmin", false);
    g_autoptr(FlValue) ok = fl_value_new_bool(
        RunExecutableFile(parent_window, path, in_terminal, as_admin));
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
  auto* state = g_new0(FileActionsBridgeState, 1);
  state->channel = channel;
  g_weak_ref_init(&state->window_ref, window);
  g_object_set_data_full(G_OBJECT(window), "libadwaitter-file-actions-bridge",
                         state, file_actions_bridge_state_free);
  fl_method_channel_set_method_call_handler(
      channel, file_actions_method_call_handler, state, nullptr);
}

}  // namespace libadwaitter
