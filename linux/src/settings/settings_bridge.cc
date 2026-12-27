#include "settings/settings_bridge.h"

#include <cstring>

namespace {

const char* kSettingsChannelName = "libadwaitter/settings";

static gboolean get_system_enable_animations() {
  GSettingsSchemaSource *source = g_settings_schema_source_get_default();
  if (source != nullptr) {
    g_autoptr(GSettingsSchema) a11y_schema = g_settings_schema_source_lookup(
        source, "org.gnome.desktop.a11y.interface", TRUE);
    if (a11y_schema != nullptr &&
        g_settings_schema_has_key(a11y_schema, "reduced-motion")) {
      g_autoptr(GSettings) a11y_settings =
          g_settings_new("org.gnome.desktop.a11y.interface");
      g_autofree gchar *rm =
          g_settings_get_string(a11y_settings, "reduced-motion");
      if (rm != nullptr && strcmp(rm, "reduce") == 0) {
        return FALSE;
      }
    }
    g_autoptr(GSettingsSchema) schema = g_settings_schema_source_lookup(
        source, "org.gnome.desktop.interface", TRUE);
    if (schema != nullptr &&
        g_settings_schema_has_key(schema, "enable-animations")) {
      g_autoptr(GSettings) gsettings =
          g_settings_new("org.gnome.desktop.interface");
      return g_settings_get_boolean(gsettings, "enable-animations");
    }
  }
  GtkSettings *settings = gtk_settings_get_default();
  if (settings != nullptr) {
    gboolean enabled = TRUE;
    g_object_get(settings, "gtk-enable-animations", &enabled, NULL);
    return enabled;
  }
  return TRUE;
}

static gdouble get_system_duration_factor() {
  const gchar *current_desktop = g_getenv("XDG_CURRENT_DESKTOP");
  if (current_desktop != nullptr && strstr(current_desktop, "KDE") != nullptr) {
    const gchar *config_dir = g_get_user_config_dir();
    g_autofree gchar *path =
        g_build_filename(config_dir, "kdeglobals", nullptr);
    g_autoptr(GKeyFile) key_file = g_key_file_new();
    if (g_key_file_load_from_file(key_file, path, G_KEY_FILE_NONE, nullptr)) {
      GError *error = nullptr;
      gdouble factor = g_key_file_get_double(key_file, "KDE",
                                             "AnimationDurationFactor", &error);
      if (error == nullptr) {
        return factor;
      }
      g_clear_error(&error);
    }
  }
  return 1.0;
}

static FlValue *build_animation_settings_map() {
  FlValue *map = fl_value_new_map();
  fl_value_set_string_take(map, "enableAnimations",
                           fl_value_new_bool(get_system_enable_animations()));
  fl_value_set_string_take(map, "durationFactor",
                           fl_value_new_float(get_system_duration_factor()));
  const gchar *current_desktop = g_getenv("XDG_CURRENT_DESKTOP");
  fl_value_set_string_take(map, "desktop",
                           fl_value_new_string(current_desktop != nullptr
                                                   ? current_desktop
                                                   : "GNOME"));
  return map;
}

static gchar *get_window_button_layout() {
  GSettingsSchemaSource *source = g_settings_schema_source_get_default();
  if (source != nullptr) {
    g_autoptr(GSettingsSchema) wm_schema = g_settings_schema_source_lookup(
        source, "org.gnome.desktop.wm.preferences", TRUE);
    if (wm_schema != nullptr &&
        g_settings_schema_has_key(wm_schema, "button-layout")) {
      g_autoptr(GSettings) wm_settings =
          g_settings_new("org.gnome.desktop.wm.preferences");
      gchar *layout = g_settings_get_string(wm_settings, "button-layout");
      if (layout != nullptr && layout[0] != '\0') {
        return layout;
      }
      g_free(layout);
    }
  }

  GtkSettings *settings = gtk_settings_get_default();
  if (settings != nullptr) {
    gchar *gtk_layout = nullptr;
    g_object_get(settings, "gtk-decoration-layout", &gtk_layout, NULL);
    if (gtk_layout != nullptr && gtk_layout[0] != '\0') {
      return gtk_layout;
    }
    g_free(gtk_layout);
  }

  return g_strdup(":close");
}

static void on_wm_button_layout_changed(GSettings *settings, const gchar *key,
                                        gpointer user_data) {
  FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
  g_autofree gchar *layout = get_window_button_layout();
  g_autoptr(FlValue) val = fl_value_new_string(layout);
  fl_method_channel_invoke_method(channel, "onWindowButtonLayoutChanged", val,
                                  nullptr, nullptr, nullptr);
}

static void on_gtk_decoration_layout_changed(GObject *object, GParamSpec *pspec,
                                             gpointer user_data) {
  FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
  g_autofree gchar *layout = get_window_button_layout();
  g_autoptr(FlValue) val = fl_value_new_string(layout);
  fl_method_channel_invoke_method(channel, "onWindowButtonLayoutChanged", val,
                                  nullptr, nullptr, nullptr);
}

static gdouble get_system_text_scaling_factor() {
  GSettingsSchemaSource *source = g_settings_schema_source_get_default();
  if (source != nullptr) {
    g_autoptr(GSettingsSchema) schema = g_settings_schema_source_lookup(
        source, "org.gnome.desktop.interface", TRUE);
    if (schema != nullptr &&
        g_settings_schema_has_key(schema, "text-scaling-factor")) {
      g_autoptr(GSettings) gsettings =
          g_settings_new("org.gnome.desktop.interface");
      gdouble factor = g_settings_get_double(gsettings, "text-scaling-factor");
      if (factor >= 0.5 && factor <= 3.0) {
        return factor;
      }
    }
  }
  return 1.0;
}

static gboolean get_system_overlay_scrolling() {
  GSettingsSchemaSource *source = g_settings_schema_source_get_default();
  if (source != nullptr) {
    g_autoptr(GSettingsSchema) schema = g_settings_schema_source_lookup(
        source, "org.gnome.desktop.interface", TRUE);
    if (schema != nullptr &&
        g_settings_schema_has_key(schema, "overlay-scrolling")) {
      g_autoptr(GSettings) gsettings =
          g_settings_new("org.gnome.desktop.interface");
      return g_settings_get_boolean(gsettings, "overlay-scrolling");
    }
  }
  GtkSettings *settings = gtk_settings_get_default();
  if (settings != nullptr &&
      g_object_class_find_property(G_OBJECT_GET_CLASS(settings),
                                   "gtk-overlay-scrolling") != nullptr) {
    gboolean overlay = TRUE;
    g_object_get(settings, "gtk-overlay-scrolling", &overlay, NULL);
    return overlay;
  }
  return TRUE;
}

static gboolean get_system_show_status_shapes() {
  GSettingsSchemaSource *source = g_settings_schema_source_get_default();
  if (source != nullptr) {
    g_autoptr(GSettingsSchema) schema = g_settings_schema_source_lookup(
        source, "org.gnome.desktop.a11y.interface", TRUE);
    if (schema != nullptr &&
        g_settings_schema_has_key(schema, "show-status-shapes")) {
      g_autoptr(GSettings) gsettings =
          g_settings_new("org.gnome.desktop.a11y.interface");
      return g_settings_get_boolean(gsettings, "show-status-shapes");
    }
  }
  return FALSE;
}

static FlValue *build_accessibility_settings_map() {
  FlValue *map = fl_value_new_map();
  fl_value_set_string_take(map, "textScalingFactor",
                           fl_value_new_float(get_system_text_scaling_factor()));
  fl_value_set_string_take(map, "overlayScrolling",
                           fl_value_new_bool(get_system_overlay_scrolling()));
  fl_value_set_string_take(map, "showStatusShapes",
                           fl_value_new_bool(get_system_show_status_shapes()));
  return map;
}

static void on_interface_animations_changed(GSettings *settings,
                                            const gchar *key,
                                            gpointer user_data) {
  FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
  g_autoptr(FlValue) map = build_animation_settings_map();
  fl_method_channel_invoke_method(channel, "onAnimationSettingsChanged", map,
                                  nullptr, nullptr, nullptr);
}

static void on_interface_a11y_settings_changed(GSettings *settings,
                                               const gchar *key,
                                               gpointer user_data) {
  FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
  g_autoptr(FlValue) map = build_accessibility_settings_map();
  fl_method_channel_invoke_method(channel, "onAccessibilitySettingsChanged",
                                  map, nullptr, nullptr, nullptr);
}

static void on_gtk_animations_changed(GObject *object, GParamSpec *pspec,
                                      gpointer user_data) {
  FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
  g_autoptr(FlValue) map = build_animation_settings_map();
  fl_method_channel_invoke_method(channel, "onAnimationSettingsChanged", map,
                                  nullptr, nullptr, nullptr);
}

static void on_gtk_overlay_scrolling_changed(GObject *object, GParamSpec *pspec,
                                             gpointer user_data) {
  FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
  g_autoptr(FlValue) map = build_accessibility_settings_map();
  fl_method_channel_invoke_method(channel, "onAccessibilitySettingsChanged",
                                  map, nullptr, nullptr, nullptr);
}

static void settings_method_call_handler(FlMethodChannel *channel,
                                         FlMethodCall *method_call,
                                         gpointer user_data) {
  const gchar *method = fl_method_call_get_name(method_call);
  if (strcmp(method, "getAnimationSettings") == 0) {
    g_autoptr(FlValue) map = build_animation_settings_map();
    fl_method_call_respond_success(method_call, map, nullptr);
  } else if (strcmp(method, "getWindowButtonLayout") == 0) {
    g_autofree gchar *layout = get_window_button_layout();
    g_autoptr(FlValue) val = fl_value_new_string(layout);
    fl_method_call_respond_success(method_call, val, nullptr);
  } else if (strcmp(method, "getAccessibilitySettings") == 0) {
    g_autoptr(FlValue) map = build_accessibility_settings_map();
    fl_method_call_respond_success(method_call, map, nullptr);
  } else {
    fl_method_call_respond_not_implemented(method_call, nullptr);
  }
}

struct SettingsBridgeState {
  FlMethodChannel *channel = nullptr;
  GSettings *wm_settings = nullptr;
  GSettings *iface_settings = nullptr;
  GSettings *a11y_settings = nullptr;
  GWeakRef gtk_settings_ref;
  gulong gtk_anim_handler_id = 0;
  gulong gtk_layout_handler_id = 0;
  gulong gtk_overlay_handler_id = 0;
};

static void settings_bridge_state_free(gpointer data) {
  auto *state = static_cast<SettingsBridgeState *>(data);
  if (state == nullptr) return;
  if (state->channel != nullptr) {
    fl_method_channel_set_method_call_handler(state->channel, nullptr, nullptr,
                                              nullptr);
  }
  g_autoptr(GtkSettings) gtk_settings =
      GTK_SETTINGS(g_weak_ref_get(&state->gtk_settings_ref));
  if (gtk_settings != nullptr) {
    if (state->gtk_anim_handler_id != 0) {
      g_signal_handler_disconnect(gtk_settings, state->gtk_anim_handler_id);
    }
    if (state->gtk_layout_handler_id != 0) {
      g_signal_handler_disconnect(gtk_settings, state->gtk_layout_handler_id);
    }
    if (state->gtk_overlay_handler_id != 0) {
      g_signal_handler_disconnect(gtk_settings, state->gtk_overlay_handler_id);
    }
  }
  g_weak_ref_clear(&state->gtk_settings_ref);
  g_clear_object(&state->wm_settings);
  g_clear_object(&state->iface_settings);
  g_clear_object(&state->a11y_settings);
  g_clear_object(&state->channel);
  g_free(state);
}

}  // namespace

namespace libadwaitter {

void RegisterSettingsBridge(FlPluginRegistrar* registrar, GtkWindow* window) {
  FlBinaryMessenger* messenger = fl_plugin_registrar_get_messenger(registrar);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* settings_channel = fl_method_channel_new(
      messenger, kSettingsChannelName, FL_METHOD_CODEC(codec));
  auto* state = g_new0(SettingsBridgeState, 1);
  state->channel = settings_channel;
  g_weak_ref_init(&state->gtk_settings_ref, nullptr);
  g_object_set_data_full(G_OBJECT(window), "libadwaitter-settings-bridge",
                         state, settings_bridge_state_free);
  fl_method_channel_set_method_call_handler(settings_channel,
                                            settings_method_call_handler,
                                            state, nullptr);

  GSettingsSchemaSource* schema_source = g_settings_schema_source_get_default();
  if (schema_source != nullptr) {
    g_autoptr(GSettingsSchema) wm_schema = g_settings_schema_source_lookup(
        schema_source, "org.gnome.desktop.wm.preferences", TRUE);
    if (wm_schema != nullptr &&
        g_settings_schema_has_key(wm_schema, "button-layout")) {
      state->wm_settings =
          g_settings_new("org.gnome.desktop.wm.preferences");
      g_signal_connect(state->wm_settings, "changed::button-layout",
                       G_CALLBACK(on_wm_button_layout_changed),
                       settings_channel);
      g_free(g_settings_get_string(state->wm_settings, "button-layout"));
    }

    g_autoptr(GSettingsSchema) iface_schema = g_settings_schema_source_lookup(
        schema_source, "org.gnome.desktop.interface", TRUE);
    if (iface_schema != nullptr) {
      state->iface_settings =
          g_settings_new("org.gnome.desktop.interface");
      if (g_settings_schema_has_key(iface_schema, "text-scaling-factor")) {
        g_signal_connect(state->iface_settings, "changed::text-scaling-factor",
                         G_CALLBACK(on_interface_a11y_settings_changed),
                         settings_channel);
        (void)g_settings_get_double(state->iface_settings,
                                    "text-scaling-factor");
      }
      if (g_settings_schema_has_key(iface_schema, "overlay-scrolling")) {
        g_signal_connect(state->iface_settings, "changed::overlay-scrolling",
                         G_CALLBACK(on_interface_a11y_settings_changed),
                         settings_channel);
        (void)g_settings_get_boolean(state->iface_settings,
                                     "overlay-scrolling");
      }
      if (g_settings_schema_has_key(iface_schema, "enable-animations")) {
        g_signal_connect(state->iface_settings, "changed::enable-animations",
                         G_CALLBACK(on_interface_animations_changed),
                         settings_channel);
        (void)g_settings_get_boolean(state->iface_settings,
                                     "enable-animations");
      }
    }

    g_autoptr(GSettingsSchema) a11y_schema = g_settings_schema_source_lookup(
        schema_source, "org.gnome.desktop.a11y.interface", TRUE);
    if (a11y_schema != nullptr) {
      state->a11y_settings =
          g_settings_new("org.gnome.desktop.a11y.interface");
      if (g_settings_schema_has_key(a11y_schema, "show-status-shapes")) {
        g_signal_connect(state->a11y_settings, "changed::show-status-shapes",
                         G_CALLBACK(on_interface_a11y_settings_changed),
                         settings_channel);
        (void)g_settings_get_boolean(state->a11y_settings,
                                     "show-status-shapes");
      }
      if (g_settings_schema_has_key(a11y_schema, "reduced-motion")) {
        g_signal_connect(state->a11y_settings, "changed::reduced-motion",
                         G_CALLBACK(on_interface_animations_changed),
                         settings_channel);
        g_free(g_settings_get_string(state->a11y_settings, "reduced-motion"));
      }
    }
  }

  GtkSettings* default_settings = gtk_settings_get_default();
  if (default_settings != nullptr) {
    g_weak_ref_set(&state->gtk_settings_ref, default_settings);
    state->gtk_anim_handler_id = g_signal_connect(
        default_settings, "notify::gtk-enable-animations",
        G_CALLBACK(on_gtk_animations_changed), settings_channel);
    state->gtk_layout_handler_id = g_signal_connect(
        default_settings, "notify::gtk-decoration-layout",
        G_CALLBACK(on_gtk_decoration_layout_changed), settings_channel);
    if (g_object_class_find_property(G_OBJECT_GET_CLASS(default_settings),
                                     "gtk-overlay-scrolling") != nullptr) {
      state->gtk_overlay_handler_id = g_signal_connect(
          default_settings, "notify::gtk-overlay-scrolling",
          G_CALLBACK(on_gtk_overlay_scrolling_changed), settings_channel);
    }
  }
}

}  // namespace libadwaitter
