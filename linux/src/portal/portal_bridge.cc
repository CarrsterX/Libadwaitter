#include "portal/portal_bridge.h"

#include <cstring>

#include "common/portal_result.h"
#include "common/sandbox_env.h"
#include "emoji/emoji_bridge.h"
#include "polkit/polkit_bridge.h"
#include "process/process_bridge.h"

namespace {

const char* kPortalChannelName = "libadwaitter/portal";

static FlMethodChannel *g_portal_channel = nullptr;
static GWeakRef g_portal_main_window_ref;
static gboolean g_portal_main_window_ref_inited = FALSE;
static GDBusConnection *g_fdo_bus = nullptr;
static GHashTable *g_fdo_notif_by_nid = nullptr;
static GHashTable *g_fdo_nid_by_id = nullptr;
static guint g_fdo_action_sub_id = 0;
static guint g_fdo_closed_sub_id = 0;

static GtkWindow *portal_ref_main_window() {
  if (!g_portal_main_window_ref_inited) return nullptr;
  return GTK_WINDOW(g_weak_ref_get(&g_portal_main_window_ref));
}

struct FdoNotifMeta {
  gchar *id;
  gchar *payload;
};

static void fdo_notif_meta_free(gpointer data) {
  FdoNotifMeta *meta = static_cast<FdoNotifMeta *>(data);
  if (meta == nullptr)
    return;
  g_free(meta->id);
  g_free(meta->payload);
  g_free(meta);
}

static void dispatch_notification_event(const gchar *id, const gchar *action_id,
                                        const gchar *payload) {
  g_autoptr(GtkWindow) main_win = portal_ref_main_window();
  if (main_win != nullptr) {
    gtk_window_present(main_win);
  }
  if (g_portal_channel == nullptr)
    return;
  g_autoptr(FlValue) map = fl_value_new_map();
  fl_value_set_string_take(map, "id",
                           fl_value_new_string(id != nullptr ? id : "default"));
  fl_value_set_string_take(
      map, "actionId",
      fl_value_new_string(action_id != nullptr ? action_id : ""));
  fl_value_set_string_take(
      map, "payload", fl_value_new_string(payload != nullptr ? payload : ""));
  fl_method_channel_invoke_method(g_portal_channel, "onNotificationAction", map,
                                  nullptr, nullptr, nullptr);
}

static void on_notification_action_activated(GSimpleAction *action,
                                             GVariant *parameter,
                                             gpointer user_data) {
  if (parameter == nullptr)
    return;
  const gchar *id = "";
  const gchar *action_id = "";
  const gchar *payload = "";
  g_variant_get(parameter, "(&s&s&s)", &id, &action_id, &payload);
  dispatch_notification_event(id, action_id, payload);
}

static void on_fdo_notification_action_invoked(
    GDBusConnection *connection, const gchar *sender_name,
    const gchar *object_path, const gchar *interface_name,
    const gchar *signal_name, GVariant *parameters, gpointer user_data) {
  if (parameters == nullptr || g_fdo_notif_by_nid == nullptr)
    return;
  guint32 nid = 0;
  const gchar *action_key = "";
  g_variant_get(parameters, "(u&s)", &nid, &action_key);
  FdoNotifMeta *meta = static_cast<FdoNotifMeta *>(
      g_hash_table_lookup(g_fdo_notif_by_nid, GUINT_TO_POINTER(nid)));
  if (meta == nullptr)
    return;
  const gchar *effective_action =
      (action_key != nullptr && strcmp(action_key, "default") == 0)
          ? ""
          : action_key;
  dispatch_notification_event(meta->id, effective_action, meta->payload);
}

static void on_fdo_notification_closed(
    GDBusConnection *connection, const gchar *sender_name,
    const gchar *object_path, const gchar *interface_name,
    const gchar *signal_name, GVariant *parameters, gpointer user_data) {
  if (parameters == nullptr || g_fdo_notif_by_nid == nullptr)
    return;
  guint32 nid = 0;
  guint32 reason = 0;
  g_variant_get(parameters, "(uu)", &nid, &reason);
  FdoNotifMeta *meta = static_cast<FdoNotifMeta *>(
      g_hash_table_lookup(g_fdo_notif_by_nid, GUINT_TO_POINTER(nid)));
  if (meta != nullptr && g_fdo_nid_by_id != nullptr) {
    gpointer current = g_hash_table_lookup(g_fdo_nid_by_id, meta->id);
    if (GPOINTER_TO_UINT(current) == nid) {
      g_hash_table_remove(g_fdo_nid_by_id, meta->id);
    }
  }
  g_hash_table_remove(g_fdo_notif_by_nid, GUINT_TO_POINTER(nid));
}

static void ensure_fdo_notifications_subscribed(GDBusConnection *bus) {
  if (bus == nullptr)
    return;
  if (g_fdo_bus == nullptr) {
    g_fdo_bus = G_DBUS_CONNECTION(g_object_ref(bus));
  }
  if (g_fdo_notif_by_nid == nullptr) {
    g_fdo_notif_by_nid = g_hash_table_new_full(g_direct_hash, g_direct_equal,
                                               nullptr, fdo_notif_meta_free);
  }
  if (g_fdo_nid_by_id == nullptr) {
    g_fdo_nid_by_id =
        g_hash_table_new_full(g_str_hash, g_str_equal, g_free, nullptr);
  }
  if (g_fdo_action_sub_id == 0) {
    g_fdo_action_sub_id = g_dbus_connection_signal_subscribe(
        bus, "org.freedesktop.Notifications", "org.freedesktop.Notifications",
        "ActionInvoked", "/org/freedesktop/Notifications", nullptr,
        G_DBUS_SIGNAL_FLAGS_NONE, on_fdo_notification_action_invoked, nullptr,
        nullptr);
  }
  if (g_fdo_closed_sub_id == 0) {
    g_fdo_closed_sub_id = g_dbus_connection_signal_subscribe(
        bus, "org.freedesktop.Notifications", "org.freedesktop.Notifications",
        "NotificationClosed", "/org/freedesktop/Notifications", nullptr,
        G_DBUS_SIGNAL_FLAGS_NONE, on_fdo_notification_closed, nullptr, nullptr);
  }
}

typedef struct {
  gint ref_count;
  FlMethodCall *method_call;
  GDBusConnection *connection;
  guint signal_id;
  gchar *expected_request_path;
  bool return_screenshot_uri;
  bool responded;
} PortalAsyncRequest;

static PortalAsyncRequest *portal_async_request_ref(PortalAsyncRequest *req) {
  if (req != nullptr) {
    g_atomic_int_inc(&req->ref_count);
  }
  return req;
}

static void portal_async_request_unref(gpointer data) {
  PortalAsyncRequest *req = static_cast<PortalAsyncRequest *>(data);
  if (req == nullptr)
    return;
  if (!g_atomic_int_dec_and_test(&req->ref_count))
    return;
  g_clear_pointer(&req->expected_request_path, g_free);
  g_clear_object(&req->connection);
  g_clear_object(&req->method_call);
  g_free(req);
}

static void portal_async_request_unsubscribe(PortalAsyncRequest *req) {
  if (req == nullptr || req->signal_id == 0 || req->connection == nullptr)
    return;
  guint sub_id = req->signal_id;
  req->signal_id = 0;
  g_dbus_connection_signal_unsubscribe(req->connection, sub_id);
}

static void on_portal_request_response(
    GDBusConnection *connection, const gchar *sender_name,
    const gchar *object_path, const gchar *interface_name,
    const gchar *signal_name, GVariant *parameters, gpointer user_data) {
  PortalAsyncRequest *req = static_cast<PortalAsyncRequest *>(user_data);
  if (req == nullptr || req->responded || req->method_call == nullptr)
    return;
  req->responded = true;

  guint32 response_code = 2;
  g_autoptr(GVariant) results = nullptr;
  g_variant_get(parameters, "(u@a{sv})", &response_code, &results);

  g_autoptr(FlValue) reply = nullptr;
  if (response_code == 0) {
    if (req->return_screenshot_uri && results != nullptr) {
      const gchar *uri = nullptr;
      if (g_variant_lookup(results, "uri", "&s", &uri) && uri != nullptr) {
        reply = libadwaitter::BuildPortalResult(
            "granted", fl_value_new_string(uri), nullptr);
      } else {
        reply = libadwaitter::BuildPortalResult("granted", nullptr, nullptr);
      }
    } else {
      reply = libadwaitter::BuildPortalResult("granted", fl_value_new_bool(TRUE),
                                              nullptr);
    }
  } else if (response_code == 1) {
    reply = libadwaitter::BuildPortalResult("cancelled", nullptr, nullptr);
  } else {
    reply = libadwaitter::BuildPortalResult(
        "denied", nullptr, "Permission denied by user or portal.");
  }

  FlMethodCall *call = req->method_call;
  req->method_call = nullptr;
  fl_method_call_respond_success(call, reply, nullptr);
  g_object_unref(call);

  portal_async_request_unsubscribe(req);
}

static void on_portal_dbus_call_finished(GObject *source_object,
                                         GAsyncResult *res,
                                         gpointer user_data) {
  PortalAsyncRequest *req = static_cast<PortalAsyncRequest *>(user_data);
  g_autoptr(GError) error = nullptr;
  g_autoptr(GVariant) result = g_dbus_connection_call_finish(
      G_DBUS_CONNECTION(source_object), res, &error);
  if (error != nullptr) {
    if (!req->responded && req->method_call != nullptr) {
      req->responded = true;
      g_autoptr(FlValue) reply = libadwaitter::BuildPortalResult(
          "unsupported", nullptr, error->message);
      FlMethodCall *call = req->method_call;
      req->method_call = nullptr;
      fl_method_call_respond_success(call, reply, nullptr);
      g_object_unref(call);
    }
    portal_async_request_unsubscribe(req);
    portal_async_request_unref(req);
    return;
  }

  if (result != nullptr && !req->responded) {
    const gchar *actual_path = nullptr;
    g_variant_get(result, "(&o)", &actual_path);
    if (actual_path != nullptr && actual_path[0] != '\0' &&
        (req->expected_request_path == nullptr ||
         strcmp(actual_path, req->expected_request_path) != 0)) {
      portal_async_request_unsubscribe(req);
      g_free(req->expected_request_path);
      req->expected_request_path = g_strdup(actual_path);
      req->signal_id = g_dbus_connection_signal_subscribe(
          req->connection, "org.freedesktop.portal.Desktop",
          "org.freedesktop.portal.Request", "Response", actual_path, nullptr,
          G_DBUS_SIGNAL_FLAGS_NONE, on_portal_request_response,
          portal_async_request_ref(req), portal_async_request_unref);
    }
  }
  portal_async_request_unref(req);
}

static void
dispatch_portal_request(FlMethodCall *method_call, const char *interface_name,
                        const char *method_name, GVariant *parameters,
                        const char *expected_request_path, GDBusConnection *bus,
                        bool return_screenshot_uri) {
  PortalAsyncRequest *req = g_new0(PortalAsyncRequest, 1);
  req->ref_count = 1;
  req->method_call = FL_METHOD_CALL(g_object_ref(method_call));
  req->connection = G_DBUS_CONNECTION(g_object_ref(bus));
  req->expected_request_path = g_strdup(expected_request_path);
  req->return_screenshot_uri = return_screenshot_uri;
  req->responded = false;

  req->signal_id = g_dbus_connection_signal_subscribe(
      bus, "org.freedesktop.portal.Desktop", "org.freedesktop.portal.Request",
      "Response", expected_request_path, nullptr, G_DBUS_SIGNAL_FLAGS_NONE,
      on_portal_request_response, portal_async_request_ref(req),
      portal_async_request_unref);

  g_dbus_connection_call(
      bus, "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
      interface_name, method_name, parameters, G_VARIANT_TYPE("(o)"),
      G_DBUS_CALL_FLAGS_NONE, -1, nullptr, on_portal_dbus_call_finished,
      portal_async_request_ref(req));

  portal_async_request_unref(req);
}

static gchar *build_portal_request_path(GDBusConnection *bus,
                                        const char *token) {
  const gchar *unique_name = g_dbus_connection_get_unique_name(bus);
  g_autofree gchar *sanitized =
      g_strdup(unique_name != nullptr ? unique_name : "");
  if (sanitized[0] == ':') {
    sanitized[0] = '_';
    for (gchar *p = sanitized + 1; *p != '\0'; ++p) {
      if (*p == '.')
        *p = '_';
    }
  }
  return g_strdup_printf("/org/freedesktop/portal/desktop/request/%s/%s",
                         sanitized[0] == '_' ? sanitized + 1 : sanitized,
                         token);
}

static gboolean is_kde_desktop() {
  const gchar *desktop = g_getenv("XDG_CURRENT_DESKTOP");
  if (desktop == nullptr || desktop[0] == '\0')
    return FALSE;
  g_autofree gchar *upper = g_ascii_strup(desktop, -1);
  return strstr(upper, "KDE") != nullptr;
}

static GVariant *build_notification_image_data(GdkPixbuf *source) {
  if (source == nullptr)
    return nullptr;
  gint width = gdk_pixbuf_get_width(source);
  gint height = gdk_pixbuf_get_height(source);
  if (width <= 0 || height <= 0)
    return nullptr;

  g_autoptr(GdkPixbuf) pixbuf = nullptr;
  constexpr gint kMaxIconSize = 128;
  if (width > kMaxIconSize || height > kMaxIconSize) {
    gint target_w = kMaxIconSize;
    gint target_h = kMaxIconSize;
    if (width >= height) {
      target_h = MAX(1, (height * kMaxIconSize) / width);
    } else {
      target_w = MAX(1, (width * kMaxIconSize) / height);
    }
    pixbuf = gdk_pixbuf_scale_simple(source, target_w, target_h,
                                     GDK_INTERP_BILINEAR);
  } else {
    pixbuf = GDK_PIXBUF(g_object_ref(source));
  }
  if (pixbuf == nullptr)
    return nullptr;

  width = gdk_pixbuf_get_width(pixbuf);
  height = gdk_pixbuf_get_height(pixbuf);
  gint rowstride = gdk_pixbuf_get_rowstride(pixbuf);
  gboolean has_alpha = gdk_pixbuf_get_has_alpha(pixbuf);
  gint bits_per_sample = gdk_pixbuf_get_bits_per_sample(pixbuf);
  gint channels = gdk_pixbuf_get_n_channels(pixbuf);
  gsize byte_len = gdk_pixbuf_get_byte_length(pixbuf);
  const guint8 *pixels = gdk_pixbuf_read_pixels(pixbuf);
  if (pixels == nullptr || byte_len == 0)
    return nullptr;

  GVariant *pixel_bytes = g_variant_new_from_data(
      G_VARIANT_TYPE("ay"), pixels, byte_len, TRUE,
      reinterpret_cast<GDestroyNotify>(g_object_unref), g_object_ref(pixbuf));
  return g_variant_new("(iiibii@ay)", width, height, rowstride, has_alpha,
                       bits_per_sample, channels, pixel_bytes);
}

static gboolean is_system_dark_mode(GDBusConnection *bus, GtkWindow *window) {
  if (bus != nullptr) {
    g_autoptr(GError) err = nullptr;
    g_autoptr(GVariant) res = g_dbus_connection_call_sync(
        bus, "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
        "org.freedesktop.portal.Settings", "Read",
        g_variant_new("(ss)", "org.freedesktop.appearance", "color-scheme"),
        G_VARIANT_TYPE("(v)"), G_DBUS_CALL_FLAGS_NONE, 200, nullptr, &err);
    if (res != nullptr) {
      g_autoptr(GVariant) outer = nullptr;
      g_variant_get(res, "(v)", &outer);
      if (outer != nullptr) {
        g_autoptr(GVariant) inner = g_variant_is_of_type(outer, G_VARIANT_TYPE_VARIANT)
                                        ? g_variant_get_variant(outer)
                                        : g_variant_ref(outer);
        if (inner != nullptr &&
            g_variant_is_of_type(inner, G_VARIANT_TYPE_UINT32)) {
          guint32 scheme = g_variant_get_uint32(inner);
          if (scheme == 1)
            return TRUE;
          if (scheme == 2)
            return FALSE;
        }
      }
    }
  }
  if (window != nullptr) {
    GtkStyleContext *ctx = gtk_widget_get_style_context(GTK_WIDGET(window));
    if (ctx != nullptr) {
      GdkRGBA fg = {0.0, 0.0, 0.0, 1.0};
      gtk_style_context_get_color(ctx, GTK_STATE_FLAG_NORMAL, &fg);
      return (0.2126 * fg.red + 0.7152 * fg.green + 0.0722 * fg.blue) > 0.5;
    }
  }
  return FALSE;
}

static void tint_symbolic_pixbuf(GdkPixbuf *pixbuf, guint8 r, guint8 g,
                                 guint8 b) {
  if (pixbuf == nullptr || !gdk_pixbuf_get_has_alpha(pixbuf) ||
      gdk_pixbuf_get_n_channels(pixbuf) != 4 ||
      gdk_pixbuf_get_bits_per_sample(pixbuf) != 8) {
    return;
  }
  gint width = gdk_pixbuf_get_width(pixbuf);
  gint height = gdk_pixbuf_get_height(pixbuf);
  gint rowstride = gdk_pixbuf_get_rowstride(pixbuf);
  guint8 *pixels = gdk_pixbuf_get_pixels(pixbuf);
  for (gint y = 0; y < height; ++y) {
    guint8 *row = pixels + y * rowstride;
    for (gint x = 0; x < width; ++x) {
      guint8 *px = row + x * 4;
      if (px[3] > 0) {
        px[0] = r;
        px[1] = g;
        px[2] = b;
      }
    }
  }
}

static GdkPixbuf *load_symbolic_icon_pixbuf(const gchar *app_id,
                                            GtkIconTheme *icon_theme,
                                            const gchar *symbolic_icon_name) {
  g_autoptr(GdkPixbuf) loaded = nullptr;
  if (icon_theme != nullptr && symbolic_icon_name != nullptr &&
      gtk_icon_theme_has_icon(icon_theme, symbolic_icon_name)) {
    loaded = gtk_icon_theme_load_icon(icon_theme, symbolic_icon_name, 64,
                                      GTK_ICON_LOOKUP_FORCE_SIZE, nullptr);
  }
  if (loaded == nullptr && app_id != nullptr) {
    g_autofree gchar *exe_path = g_file_read_link("/proc/self/exe", nullptr);
    if (exe_path != nullptr) {
      g_autofree gchar *exe_dir = g_path_get_dirname(exe_path);
      g_autofree gchar *svg_name = g_strconcat(app_id, "-symbolic.svg", nullptr);
      g_autofree gchar *png_name = g_strconcat(app_id, "-symbolic.png", nullptr);
      g_autofree gchar *data_svg =
          g_build_filename(exe_dir, "data", svg_name, nullptr);
      g_autofree gchar *data_png =
          g_build_filename(exe_dir, "data", png_name, nullptr);
      g_autofree gchar *share_svg = g_build_filename(
          exe_dir, "..", "share", "icons", "hicolor", "symbolic", "apps",
          svg_name, nullptr);
      const gchar *candidates[] = {data_svg, data_png, share_svg};
      for (const gchar *path : candidates) {
        if (g_file_test(path, G_FILE_TEST_EXISTS)) {
          loaded = gdk_pixbuf_new_from_file_at_scale(path, 64, 64, TRUE,
                                                     nullptr);
          if (loaded != nullptr)
            break;
        }
      }
    }
  }
  if (loaded == nullptr)
    return nullptr;
  if (!gdk_pixbuf_get_has_alpha(loaded)) {
    return gdk_pixbuf_add_alpha(loaded, FALSE, 0, 0, 0);
  }
  return GDK_PIXBUF(g_steal_pointer(&loaded));
}

static gchar *resolve_app_header_icon(const gchar *app_id,
                                      GtkIconTheme *icon_theme,
                                      GtkWindow *window) {
  if (icon_theme != nullptr && app_id != nullptr &&
      gtk_icon_theme_has_icon(icon_theme, app_id)) {
    return g_strdup(app_id);
  }
  if (window != nullptr) {
    const gchar *stored_path = static_cast<const gchar *>(
        g_object_get_data(G_OBJECT(window), "libadwaitter-app-icon-path"));
    if (stored_path != nullptr && stored_path[0] != '\0' &&
        g_file_test(stored_path, G_FILE_TEST_EXISTS)) {
      return g_strdup(stored_path);
    }
    const gchar *win_icon_name = gtk_window_get_icon_name(window);
    if (win_icon_name != nullptr && win_icon_name[0] != '\0') {
      return g_strdup(win_icon_name);
    }
  }
  if (app_id != nullptr) {
    g_autofree gchar *exe_path = g_file_read_link("/proc/self/exe", nullptr);
    if (exe_path != nullptr) {
      g_autofree gchar *exe_dir = g_path_get_dirname(exe_path);
      g_autofree gchar *png_name = g_strconcat(app_id, ".png", nullptr);
      g_autofree gchar *svg_name = g_strconcat(app_id, ".svg", nullptr);
      g_autofree gchar *data_png =
          g_build_filename(exe_dir, "data", png_name, nullptr);
      g_autofree gchar *data_svg =
          g_build_filename(exe_dir, "data", svg_name, nullptr);
      g_autofree gchar *share_svg = g_build_filename(
          exe_dir, "..", "share", "icons", "hicolor", "scalable", "apps",
          svg_name, nullptr);
      const gchar *candidates[] = {data_png, data_svg, share_svg};
      for (const gchar *path : candidates) {
        if (g_file_test(path, G_FILE_TEST_EXISTS)) {
          return g_strdup(path);
        }
      }
    }
  }
  return g_strdup("");
}

static GtkWindow *resolve_active_window(GtkWindow *fallback) {
  GList *toplevels = gtk_window_list_toplevels();
  GtkWindow *active = nullptr;
  for (GList *l = toplevels; l != nullptr; l = l->next) {
    GtkWindow *w = GTK_WINDOW(l->data);
    if (w != nullptr && gtk_widget_get_visible(GTK_WIDGET(w)) &&
        gtk_window_is_active(w)) {
      active = w;
      break;
    }
  }
  g_list_free(toplevels);
  return active != nullptr ? active : fallback;
}

struct FileChooserAsyncContext {
  FlMethodCall *method_call;
  bool is_save;
};

static void on_file_chooser_response(GtkNativeDialog *dialog,
                                     gint response_id,
                                     gpointer user_data) {
  auto *ctx = static_cast<FileChooserAsyncContext *>(user_data);
  g_autoptr(FlValue) reply = nullptr;
  if (response_id == GTK_RESPONSE_ACCEPT) {
    if (ctx->is_save) {
      g_autofree gchar *path =
          gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dialog));
      reply = libadwaitter::BuildPortalResult(
          "granted", path != nullptr ? fl_value_new_string(path) : nullptr,
          nullptr);
    } else {
      FlValue *list = fl_value_new_list();
      GSList *files = gtk_file_chooser_get_filenames(GTK_FILE_CHOOSER(dialog));
      for (GSList *iter = files; iter != nullptr; iter = iter->next) {
        gchar *path = static_cast<gchar *>(iter->data);
        fl_value_append_take(list, fl_value_new_string(path));
        g_free(path);
      }
      g_slist_free(files);
      reply = libadwaitter::BuildPortalResult("granted", list, nullptr);
    }
  } else {
    reply = libadwaitter::BuildPortalResult("cancelled", nullptr, nullptr);
  }
  fl_method_call_respond_success(ctx->method_call, reply, nullptr);
  gtk_native_dialog_hide(dialog);
  g_object_unref(ctx->method_call);
  g_object_unref(dialog);
  delete ctx;
}

static void portal_method_call_handler(FlMethodChannel *channel,
                                       FlMethodCall *method_call,
                                       gpointer user_data) {
  g_autoptr(GtkWindow) window = portal_ref_main_window();
  const gchar *method = fl_method_call_get_name(method_call);
  FlValue *args = fl_method_call_get_args(method_call);

  if (strcmp(method, "getSandboxInfo") == 0) {
    const libadwaitter::SandboxEnvInfo env = libadwaitter::DetectSandboxEnv();

    g_autoptr(FlValue) map = fl_value_new_map();
    fl_value_set_string_take(map, "isFlatpak",
                             fl_value_new_bool(env.is_flatpak ? TRUE : FALSE));
    fl_value_set_string_take(map, "isSnap",
                             fl_value_new_bool(env.is_snap ? TRUE : FALSE));
    fl_value_set_string_take(map, "isWayland",
                             fl_value_new_bool(env.is_wayland ? TRUE : FALSE));
    if (!env.flatpak_id.empty()) {
      fl_value_set_string_take(map, "flatpakId",
                               fl_value_new_string(env.flatpak_id.c_str()));
    }
    if (!env.snap_name.empty()) {
      fl_value_set_string_take(map, "snapName",
                               fl_value_new_string(env.snap_name.c_str()));
    }
    if (!env.snap_confinement.empty()) {
      fl_value_set_string_take(
          map, "snapConfinement",
          fl_value_new_string(env.snap_confinement.c_str()));
    }
    fl_method_call_respond_success(method_call, map, nullptr);
  } else if (strcmp(method, "share") == 0) {
    const gchar *text = nullptr;
    FlValue *files_val = nullptr;
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue *v = nullptr;
      if ((v = fl_value_lookup_string(args, "text")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_STRING) {
        text = fl_value_get_string(v);
      }
      if ((v = fl_value_lookup_string(args, "filePaths")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_LIST &&
          fl_value_get_length(v) > 0) {
        files_val = v;
      }
    }
    gboolean shared_any = FALSE;
    g_autofree gchar *last_err = nullptr;
    if (files_val != nullptr) {
      const size_t file_count = fl_value_get_length(files_val);
      for (size_t i = 0; i < file_count; ++i) {
        FlValue *item = fl_value_get_list_value(files_val, i);
        if (item == nullptr || fl_value_get_type(item) != FL_VALUE_TYPE_STRING) {
          continue;
        }
        const gchar *raw = fl_value_get_string(item);
        if (raw == nullptr || raw[0] == '\0') continue;
        g_autofree gchar *uri = g_str_has_prefix(raw, "file://")
                                    ? g_strdup(raw)
                                    : g_filename_to_uri(raw, nullptr, nullptr);
        if (uri != nullptr) {
          g_autoptr(GError) err = nullptr;
          if (gtk_show_uri_on_window(window, uri, GDK_CURRENT_TIME, &err)) {
            shared_any = TRUE;
          } else if (err != nullptr) {
            g_free(last_err);
            last_err = g_strdup(err->message);
          }
        }
      }
    }
    if (text != nullptr && text[0] != '\0') {
      GtkClipboard *clipboard = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
      if (clipboard != nullptr) {
        gtk_clipboard_set_text(clipboard, text, -1);
        shared_any = TRUE;
      }
    }
    g_autoptr(FlValue) reply =
        shared_any
            ? libadwaitter::BuildPortalResult("granted", nullptr, nullptr)
            : libadwaitter::BuildPortalResult(
                  "error", nullptr,
                  last_err != nullptr ? last_err : "Nothing to share.");
    fl_method_call_respond_success(method_call, reply, nullptr);
  } else if (strcmp(method, "openUri") == 0) {
    const gchar *uri = nullptr;
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue *uri_val = fl_value_lookup_string(args, "uri");
      if (uri_val != nullptr &&
          fl_value_get_type(uri_val) == FL_VALUE_TYPE_STRING) {
        uri = fl_value_get_string(uri_val);
      }
    }
    if (uri == nullptr) {
      g_autoptr(FlValue) reply =
          libadwaitter::BuildPortalResult("error", nullptr, "Missing uri argument.");
      fl_method_call_respond_success(method_call, reply, nullptr);
      return;
    }
    g_autoptr(GError) error = nullptr;
    if (gtk_show_uri_on_window(window, uri, GDK_CURRENT_TIME, &error)) {
      g_autoptr(FlValue) reply =
          libadwaitter::BuildPortalResult("granted", nullptr, nullptr);
      fl_method_call_respond_success(method_call, reply, nullptr);
    } else {
      g_autoptr(FlValue) reply = libadwaitter::BuildPortalResult(
          "error", nullptr,
          error != nullptr ? error->message : "Failed to open URI.");
      fl_method_call_respond_success(method_call, reply, nullptr);
    }
  } else if (strcmp(method, "sendNotification") == 0) {
    const gchar *id = "default";
    const gchar *title = "";
    const gchar *body = nullptr;
    const gchar *icon_name = nullptr;
    const gchar *priority_str = "normal";
    const gchar *payload = "";
    const gchar *category = nullptr;
    FlValue *actions_val = nullptr;
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue *v = nullptr;
      if ((v = fl_value_lookup_string(args, "id")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
        id = fl_value_get_string(v);
      if ((v = fl_value_lookup_string(args, "title")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
        title = fl_value_get_string(v);
      if ((v = fl_value_lookup_string(args, "body")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
        body = fl_value_get_string(v);
      if ((v = fl_value_lookup_string(args, "iconName")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
        icon_name = fl_value_get_string(v);
      if ((v = fl_value_lookup_string(args, "priority")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
        priority_str = fl_value_get_string(v);
      if ((v = fl_value_lookup_string(args, "payload")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
        payload = fl_value_get_string(v);
      if ((v = fl_value_lookup_string(args, "category")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
        category = fl_value_get_string(v);
      if ((v = fl_value_lookup_string(args, "actions")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_LIST)
        actions_val = v;
    }
    gboolean is_flatpak = g_file_test("/.flatpak-info", G_FILE_TEST_EXISTS);
    if (!is_flatpak) {
      g_autoptr(GError) bus_err = nullptr;
      g_autoptr(GDBusConnection) bus =
          g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, &bus_err);
      if (bus != nullptr) {
        ensure_fdo_notifications_subscribed(bus);
        guint32 replaces_id = 0;
        if (g_fdo_nid_by_id != nullptr) {
          replaces_id =
              GPOINTER_TO_UINT(g_hash_table_lookup(g_fdo_nid_by_id, id));
        }
        GVariantBuilder actions_builder;
        g_variant_builder_init(&actions_builder, G_VARIANT_TYPE("as"));
        g_variant_builder_add(&actions_builder, "s", "default");
        g_variant_builder_add(&actions_builder, "s", "Open");
        if (actions_val != nullptr) {
          size_t count = fl_value_get_length(actions_val);
          for (size_t i = 0; i < count; ++i) {
            FlValue *item = fl_value_get_list_value(actions_val, i);
            if (item != nullptr &&
                fl_value_get_type(item) == FL_VALUE_TYPE_MAP) {
              FlValue *aid_v = fl_value_lookup_string(item, "id");
              FlValue *label_v = fl_value_lookup_string(item, "label");
              if (aid_v != nullptr && label_v != nullptr &&
                  fl_value_get_type(aid_v) == FL_VALUE_TYPE_STRING &&
                  fl_value_get_type(label_v) == FL_VALUE_TYPE_STRING) {
                g_variant_builder_add(&actions_builder, "s",
                                      fl_value_get_string(aid_v));
                g_variant_builder_add(&actions_builder, "s",
                                      fl_value_get_string(label_v));
              }
            }
          }
        }
        GVariantBuilder hints_builder;
        g_variant_builder_init(&hints_builder, G_VARIANT_TYPE("a{sv}"));
        guchar urgency = 1;
        if (strcmp(priority_str, "low") == 0)
          urgency = 0;
        else if (strcmp(priority_str, "urgent") == 0 ||
                 strcmp(priority_str, "high") == 0)
          urgency = 2;
        g_variant_builder_add(&hints_builder, "{sv}", "urgency",
                              g_variant_new_byte(urgency));
        g_variant_builder_add(&hints_builder, "{sv}", "desktop-entry",
                              g_variant_new_string(libadwaitter::GetApplicationId()));
        if (category != nullptr && category[0] != '\0') {
          g_variant_builder_add(&hints_builder, "{sv}", "category",
                                g_variant_new_string(category));
        }
        const gchar *app_id = libadwaitter::GetApplicationId();
        const gchar *app_name = g_get_application_name();
        if (app_name == nullptr)
          app_name = app_id;

        GtkIconTheme *icon_theme = gtk_icon_theme_get_default();
        g_autofree gchar *default_symbolic_icon =
            g_strconcat(app_id, "-symbolic", nullptr);
        g_autofree gchar *resolved_icon = nullptr;
        gboolean attach_window_icon_data = FALSE;

        if (icon_name != nullptr && icon_name[0] != '\0') {
          resolved_icon = g_strdup(icon_name);
        } else if (!is_kde_desktop() && icon_theme != nullptr &&
                   gtk_icon_theme_has_icon(icon_theme, default_symbolic_icon)) {
          resolved_icon = g_strdup(default_symbolic_icon);
        } else {
          g_autoptr(GdkPixbuf) symbolic_px = load_symbolic_icon_pixbuf(
              app_id, icon_theme, default_symbolic_icon);
          if (symbolic_px != nullptr) {
            if (is_system_dark_mode(bus, window)) {
              tint_symbolic_pixbuf(symbolic_px, 255, 255, 255);
            } else {
              tint_symbolic_pixbuf(symbolic_px, 36, 31, 49);
            }
            GVariant *image_data = build_notification_image_data(symbolic_px);
            if (image_data != nullptr) {
              g_variant_builder_add(&hints_builder, "{sv}", "image-data",
                                    image_data);
            }
            resolved_icon =
                resolve_app_header_icon(app_id, icon_theme, window);
          } else if (icon_theme != nullptr &&
                     gtk_icon_theme_has_icon(icon_theme, app_id)) {
            resolved_icon = g_strdup(app_id);
          } else {
            resolved_icon =
                resolve_app_header_icon(app_id, icon_theme, window);
            attach_window_icon_data = TRUE;
          }
        }

        if (attach_window_icon_data && window != nullptr) {
          GVariant *image_data =
              build_notification_image_data(gtk_window_get_icon(window));
          if (image_data != nullptr) {
            g_variant_builder_add(&hints_builder, "{sv}", "image-data",
                                  image_data);
          }
        }

        g_autoptr(GError) call_err = nullptr;
        g_autoptr(GVariant) res = g_dbus_connection_call_sync(
            bus, "org.freedesktop.Notifications",
            "/org/freedesktop/Notifications", "org.freedesktop.Notifications",
            "Notify",
            g_variant_new("(susssasa{sv}i)", app_name, replaces_id,
                          resolved_icon != nullptr ? resolved_icon : "", title,
                          body != nullptr ? body : "", &actions_builder,
                          &hints_builder, -1),
            G_VARIANT_TYPE("(u)"), G_DBUS_CALL_FLAGS_NONE, -1, nullptr,
            &call_err);
        if (res != nullptr) {
          guint32 nid = 0;
          g_variant_get(res, "(u)", &nid);
          FdoNotifMeta *meta = g_new0(FdoNotifMeta, 1);
          meta->id = g_strdup(id);
          meta->payload = g_strdup(payload);
          g_hash_table_replace(g_fdo_notif_by_nid, GUINT_TO_POINTER(nid), meta);
          g_hash_table_replace(g_fdo_nid_by_id, g_strdup(id),
                               GUINT_TO_POINTER(nid));
          g_autoptr(FlValue) reply =
              libadwaitter::BuildPortalResult("granted", nullptr, nullptr);
          fl_method_call_respond_success(method_call, reply, nullptr);
          return;
        }
      }
    }
    g_autoptr(GNotification) notification = g_notification_new(title);
    if (body != nullptr)
      g_notification_set_body(notification, body);
    if (icon_name != nullptr) {
      g_autoptr(GIcon) icon = g_themed_icon_new(icon_name);
      g_notification_set_icon(notification, icon);
    }
#if GLIB_CHECK_VERSION(2, 70, 0)
    if (category != nullptr && category[0] != '\0') {
      g_notification_set_category(notification, category);
    }
#endif
    if (strcmp(priority_str, "low") == 0) {
      g_notification_set_priority(notification, G_NOTIFICATION_PRIORITY_LOW);
    } else if (strcmp(priority_str, "high") == 0) {
      g_notification_set_priority(notification, G_NOTIFICATION_PRIORITY_HIGH);
    } else if (strcmp(priority_str, "urgent") == 0) {
      g_notification_set_priority(notification, G_NOTIFICATION_PRIORITY_URGENT);
    } else {
      g_notification_set_priority(notification, G_NOTIFICATION_PRIORITY_NORMAL);
    }
    g_notification_set_default_action_and_target_value(
        notification, "app.libadwaitter-notify",
        g_variant_new("(sss)", id, "", payload));
    if (actions_val != nullptr) {
      size_t count = fl_value_get_length(actions_val);
      for (size_t i = 0; i < count; ++i) {
        FlValue *item = fl_value_get_list_value(actions_val, i);
        if (item != nullptr && fl_value_get_type(item) == FL_VALUE_TYPE_MAP) {
          FlValue *aid_v = fl_value_lookup_string(item, "id");
          FlValue *label_v = fl_value_lookup_string(item, "label");
          if (aid_v != nullptr && label_v != nullptr &&
              fl_value_get_type(aid_v) == FL_VALUE_TYPE_STRING &&
              fl_value_get_type(label_v) == FL_VALUE_TYPE_STRING) {
            g_notification_add_button_with_target_value(
                notification, fl_value_get_string(label_v),
                "app.libadwaitter-notify",
                g_variant_new("(sss)", id, fl_value_get_string(aid_v),
                              payload));
          }
        }
      }
    }
    GApplication *default_app = g_application_get_default();
    if (default_app != nullptr) {
      g_application_send_notification(default_app, id, notification);
      g_autoptr(FlValue) reply =
          libadwaitter::BuildPortalResult("granted", nullptr, nullptr);
      fl_method_call_respond_success(method_call, reply, nullptr);
    } else {
      g_autoptr(FlValue) reply = libadwaitter::BuildPortalResult(
          "unsupported", nullptr, "No default GApplication available.");
      fl_method_call_respond_success(method_call, reply, nullptr);
    }
  } else if (strcmp(method, "withdrawNotification") == 0) {
    const gchar *id = "default";
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue *v = fl_value_lookup_string(args, "id");
      if (v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_STRING) {
        id = fl_value_get_string(v);
      }
    }
    if (g_fdo_nid_by_id != nullptr) {
      guint32 nid = GPOINTER_TO_UINT(g_hash_table_lookup(g_fdo_nid_by_id, id));
      if (nid != 0) {
        g_autoptr(GDBusConnection) bus =
            g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
        if (bus != nullptr) {
          g_dbus_connection_call(
              bus, "org.freedesktop.Notifications",
              "/org/freedesktop/Notifications", "org.freedesktop.Notifications",
              "CloseNotification", g_variant_new("(u)", nid), nullptr,
              G_DBUS_CALL_FLAGS_NONE, -1, nullptr, nullptr, nullptr);
        }
        g_hash_table_remove(g_fdo_nid_by_id, id);
        if (g_fdo_notif_by_nid != nullptr) {
          g_hash_table_remove(g_fdo_notif_by_nid, GUINT_TO_POINTER(nid));
        }
      }
    }
    GApplication *default_app = g_application_get_default();
    if (default_app != nullptr) {
      g_application_withdraw_notification(default_app, id);
    }
    g_autoptr(FlValue) reply = libadwaitter::BuildPortalResult("granted", nullptr, nullptr);
    fl_method_call_respond_success(method_call, reply, nullptr);
  } else if (strcmp(method, "checkElevationSupport") == 0) {
    libadwaitter::HandleCheckElevationSupport(method_call);
  } else if (strcmp(method, "requestAdminAuthorization") == 0) {
    libadwaitter::HandleRequestAdminAuthorization(method_call, args);
  } else if (strcmp(method, "startElevated") == 0) {
    libadwaitter::HandleStartElevated(method_call, args);
  } else if (strcmp(method, "startCommand") == 0) {
    libadwaitter::HandleStartCommand(method_call, args);
  } else if (strcmp(method, "cancelProcess") == 0) {
    libadwaitter::HandleCancelProcess(method_call, args);
  } else if (strcmp(method, "pickEmoji") == 0) {
    libadwaitter::HandlePickEmoji(method_call, args,
                                  resolve_active_window(window));
  } else if (strcmp(method, "openFiles") == 0) {
    const gchar *title = "Open File";
    gboolean multiple = FALSE;
    gboolean directory = FALSE;
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue *v = nullptr;
      if ((v = fl_value_lookup_string(args, "title")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
        title = fl_value_get_string(v);
      if ((v = fl_value_lookup_string(args, "multiple")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_BOOL)
        multiple = fl_value_get_bool(v);
      if ((v = fl_value_lookup_string(args, "directory")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_BOOL)
        directory = fl_value_get_bool(v);
    }
    GtkWindow *parent = resolve_active_window(window);
    GtkFileChooserAction action = directory
                                      ? GTK_FILE_CHOOSER_ACTION_SELECT_FOLDER
                                      : GTK_FILE_CHOOSER_ACTION_OPEN;
    GtkFileChooserNative *chooser =
        gtk_file_chooser_native_new(title, parent, action, "_Open", "_Cancel");
    gtk_file_chooser_set_select_multiple(GTK_FILE_CHOOSER(chooser), multiple);
    gtk_native_dialog_set_modal(GTK_NATIVE_DIALOG(chooser), TRUE);
    auto *ctx = new FileChooserAsyncContext{
        FL_METHOD_CALL(g_object_ref(method_call)), false};
    g_signal_connect(chooser, "response",
                     G_CALLBACK(on_file_chooser_response), ctx);
    gtk_native_dialog_show(GTK_NATIVE_DIALOG(chooser));
  } else if (strcmp(method, "saveFile") == 0) {
    const gchar *title = "Save File";
    const gchar *current_name = nullptr;
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue *v = nullptr;
      if ((v = fl_value_lookup_string(args, "title")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
        title = fl_value_get_string(v);
      if ((v = fl_value_lookup_string(args, "currentName")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
        current_name = fl_value_get_string(v);
    }
    GtkWindow *parent = resolve_active_window(window);
    GtkFileChooserNative *chooser = gtk_file_chooser_native_new(
        title, parent, GTK_FILE_CHOOSER_ACTION_SAVE, "_Save", "_Cancel");
    gtk_file_chooser_set_do_overwrite_confirmation(GTK_FILE_CHOOSER(chooser),
                                                   TRUE);
    if (current_name != nullptr) {
      gtk_file_chooser_set_current_name(GTK_FILE_CHOOSER(chooser),
                                        current_name);
    }
    gtk_native_dialog_set_modal(GTK_NATIVE_DIALOG(chooser), TRUE);
    auto *ctx = new FileChooserAsyncContext{
        FL_METHOD_CALL(g_object_ref(method_call)), true};
    g_signal_connect(chooser, "response",
                     G_CALLBACK(on_file_chooser_response), ctx);
    gtk_native_dialog_show(GTK_NATIVE_DIALOG(chooser));
  } else if (strcmp(method, "inhibit") == 0) {
    const gchar *reason = "Application activity";
    gboolean idle = TRUE;
    gboolean suspend = FALSE;
    gboolean logout = FALSE;
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue *v = nullptr;
      if ((v = fl_value_lookup_string(args, "reason")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
        reason = fl_value_get_string(v);
      if ((v = fl_value_lookup_string(args, "idle")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_BOOL)
        idle = fl_value_get_bool(v);
      if ((v = fl_value_lookup_string(args, "suspend")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_BOOL)
        suspend = fl_value_get_bool(v);
      if ((v = fl_value_lookup_string(args, "logout")) != nullptr &&
          fl_value_get_type(v) == FL_VALUE_TYPE_BOOL)
        logout = fl_value_get_bool(v);
    }
    int flags = 0;
    if (logout)
      flags |= GTK_APPLICATION_INHIBIT_LOGOUT;
    if (suspend)
      flags |= GTK_APPLICATION_INHIBIT_SUSPEND;
    if (idle)
      flags |= GTK_APPLICATION_INHIBIT_IDLE;
    GApplication *default_app = g_application_get_default();
    guint cookie =
        (default_app != nullptr && GTK_IS_APPLICATION(default_app))
            ? gtk_application_inhibit(
                  GTK_APPLICATION(default_app), window,
                  static_cast<GtkApplicationInhibitFlags>(flags), reason)
            : 0;
    g_autoptr(FlValue) reply = nullptr;
    if (cookie != 0) {
      g_autofree gchar *handle = g_strdup_printf("%u", cookie);
      reply =
          libadwaitter::BuildPortalResult("granted", fl_value_new_string(handle), nullptr);
    } else {
      reply = libadwaitter::BuildPortalResult("unsupported", nullptr,
                                  "Session inhibit not supported by desktop.");
    }
    fl_method_call_respond_success(method_call, reply, nullptr);
  } else if (strcmp(method, "uninhibit") == 0) {
    GApplication *default_app = g_application_get_default();
    if (default_app != nullptr && GTK_IS_APPLICATION(default_app) &&
        args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue *v = fl_value_lookup_string(args, "handle");
      if (v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_STRING) {
        guint cookie = static_cast<guint>(
            g_ascii_strtoull(fl_value_get_string(v), nullptr, 10));
        if (cookie != 0) {
          gtk_application_uninhibit(GTK_APPLICATION(default_app), cookie);
        }
      }
    }
    g_autoptr(FlValue) reply = libadwaitter::BuildPortalResult("granted", nullptr, nullptr);
    fl_method_call_respond_success(method_call, reply, nullptr);
  } else if (strcmp(method, "requestBackground") == 0 ||
             strcmp(method, "requestCamera") == 0 ||
             strcmp(method, "takeScreenshot") == 0) {
    g_autoptr(GError) bus_error = nullptr;
    g_autoptr(GDBusConnection) bus =
        g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, &bus_error);
    if (bus == nullptr) {
      g_autoptr(FlValue) reply = libadwaitter::BuildPortalResult(
          "error", nullptr,
          bus_error != nullptr ? bus_error->message : "No session D-Bus.");
      fl_method_call_respond_success(method_call, reply, nullptr);
      return;
    }

    g_autofree gchar *token =
        g_strdup_printf("libadwaitter_%u", g_random_int());
    g_autofree gchar *request_path = build_portal_request_path(bus, token);

    GVariantBuilder options;
    g_variant_builder_init(&options, G_VARIANT_TYPE_VARDICT);
    g_variant_builder_add(&options, "{sv}", "handle_token",
                          g_variant_new_string(token));

    if (strcmp(method, "requestBackground") == 0) {
      const gchar *reason = "Allow running in background";
      gboolean autostart = FALSE;
      if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
        FlValue *v = nullptr;
        if ((v = fl_value_lookup_string(args, "reason")) != nullptr &&
            fl_value_get_type(v) == FL_VALUE_TYPE_STRING)
          reason = fl_value_get_string(v);
        if ((v = fl_value_lookup_string(args, "autostart")) != nullptr &&
            fl_value_get_type(v) == FL_VALUE_TYPE_BOOL)
          autostart = fl_value_get_bool(v);
      }
      g_variant_builder_add(&options, "{sv}", "reason",
                            g_variant_new_string(reason));
      g_variant_builder_add(&options, "{sv}", "autostart",
                            g_variant_new_boolean(autostart));
      dispatch_portal_request(
          method_call, "org.freedesktop.portal.Background", "RequestBackground",
          g_variant_new("(sa{sv})", "", &options), request_path, bus, false);
    } else if (strcmp(method, "requestCamera") == 0) {
      dispatch_portal_request(
          method_call, "org.freedesktop.portal.Camera", "AccessCamera",
          g_variant_new("(a{sv})", &options), request_path, bus, false);
    } else {
      gboolean interactive = TRUE;
      if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
        FlValue *v = fl_value_lookup_string(args, "interactive");
        if (v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_BOOL)
          interactive = fl_value_get_bool(v);
      }
      g_variant_builder_add(&options, "{sv}", "interactive",
                            g_variant_new_boolean(interactive));
      dispatch_portal_request(
          method_call, "org.freedesktop.portal.Screenshot", "Screenshot",
          g_variant_new("(sa{sv})", "", &options), request_path, bus, true);
    }
  } else {
    fl_method_call_respond_not_implemented(method_call, nullptr);
  }
}

}  // namespace

namespace libadwaitter {

void RegisterPortalBridge(FlPluginRegistrar* registrar, GtkWindow* window) {
  if (g_portal_channel != nullptr) {
    fl_method_channel_set_method_call_handler(g_portal_channel, nullptr,
                                              nullptr, nullptr);
    g_clear_object(&g_portal_channel);
  }
  FlBinaryMessenger* messenger = fl_plugin_registrar_get_messenger(registrar);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* portal_channel = fl_method_channel_new(
      messenger, kPortalChannelName, FL_METHOD_CODEC(codec));
  g_portal_channel = portal_channel;
  if (!g_portal_main_window_ref_inited) {
    g_weak_ref_init(&g_portal_main_window_ref, window);
    g_portal_main_window_ref_inited = TRUE;
  } else {
    g_weak_ref_set(&g_portal_main_window_ref, window);
  }
  fl_method_channel_set_method_call_handler(
      portal_channel, portal_method_call_handler, nullptr, nullptr);

  GtkApplication* application = gtk_window_get_application(window);
  if (application != nullptr &&
      g_action_map_lookup_action(G_ACTION_MAP(application),
                                 "libadwaitter-notify") == nullptr) {
    g_autoptr(GSimpleAction) notify_action =
        g_simple_action_new("libadwaitter-notify", G_VARIANT_TYPE("(sss)"));
    g_signal_connect(notify_action, "activate",
                     G_CALLBACK(on_notification_action_activated), nullptr);
    g_action_map_add_action(G_ACTION_MAP(application), G_ACTION(notify_action));
  }
}

void EmitProcessEvent(FlValue* event_map) {
  if (g_portal_channel == nullptr || event_map == nullptr) {
    return;
  }
  fl_method_channel_invoke_method(g_portal_channel, "onProcessEvent",
                                  event_map, nullptr, nullptr, nullptr);
}

void UnregisterPortalBridge() {
  ShutdownProcessRunner();
  if (g_fdo_bus != nullptr) {
    if (g_fdo_action_sub_id != 0) {
      g_dbus_connection_signal_unsubscribe(g_fdo_bus, g_fdo_action_sub_id);
      g_fdo_action_sub_id = 0;
    }
    if (g_fdo_closed_sub_id != 0) {
      g_dbus_connection_signal_unsubscribe(g_fdo_bus, g_fdo_closed_sub_id);
      g_fdo_closed_sub_id = 0;
    }
    g_clear_object(&g_fdo_bus);
  }
  g_clear_pointer(&g_fdo_notif_by_nid, g_hash_table_unref);
  g_clear_pointer(&g_fdo_nid_by_id, g_hash_table_unref);
  if (g_portal_main_window_ref_inited) {
    g_weak_ref_clear(&g_portal_main_window_ref);
    g_portal_main_window_ref_inited = FALSE;
  }
  if (g_portal_channel != nullptr) {
    fl_method_channel_set_method_call_handler(g_portal_channel, nullptr,
                                              nullptr, nullptr);
    g_clear_object(&g_portal_channel);
  }
}

}  // namespace libadwaitter
