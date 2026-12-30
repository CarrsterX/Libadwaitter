#include "window/window_bridge.h"
#include "tray/tray_bridge.h"
#include "window/wayland_icon.h"

#include <algorithm>
#include <cmath>
#include <cstring>

namespace {

const char* kWindowChannelName = "libadwaitter/window";

static GHashTable *g_windows_by_view_id = nullptr;
static GHashTable *g_popups_by_view_id = nullptr;

static gint safe_double_to_int(double value, gint fallback, gint min_val,
                               gint max_val) {
  if (!std::isfinite(value)) {
    return fallback;
  }
  const double clamped = std::max(static_cast<double>(min_val),
                                  std::min(static_cast<double>(max_val), value));
  return static_cast<gint>(std::lround(clamped));
}

static double extract_finite_double(FlValue *map, const char *key,
                                    double fallback) {
  if (map == nullptr || fl_value_get_type(map) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue *v = fl_value_lookup_string(map, key);
  if (v == nullptr) {
    return fallback;
  }
  double out = fallback;
  if (fl_value_get_type(v) == FL_VALUE_TYPE_FLOAT) {
    out = fl_value_get_float(v);
  } else if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) {
    out = static_cast<double>(fl_value_get_int(v));
  }
  return std::isfinite(out) ? out : fallback;
}

static int64_t extract_int64(FlValue *map, const char *key, int64_t fallback) {
  if (map == nullptr || fl_value_get_type(map) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue *v = fl_value_lookup_string(map, key);
  if (v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_INT) {
    return fl_value_get_int(v);
  }
  return fallback;
}

static const gchar *extract_string(FlValue *map, const char *key,
                                   const gchar *fallback) {
  if (map == nullptr || fl_value_get_type(map) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue *v = fl_value_lookup_string(map, key);
  if (v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_STRING) {
    const gchar *s = fl_value_get_string(v);
    return s != nullptr ? s : fallback;
  }
  return fallback;
}

static gboolean extract_bool(FlValue *map, const char *key, gboolean fallback) {
  if (map == nullptr || fl_value_get_type(map) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue *v = fl_value_lookup_string(map, key);
  if (v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_BOOL) {
    return fl_value_get_bool(v);
  }
  return fallback;
}

struct SubWindowDrawState {
  GtkWidget *view;
  gint last_width;
  gint last_height;
  gint full_draws_remaining;
  cairo_surface_t *corner_shadow_atlas;
  gint corner_shadow_scale;
  gboolean corner_shadow_active;
};

static void destroy_sub_window_draw_state(gpointer data) {
  auto *state = static_cast<SubWindowDrawState *>(data);
  if (state != nullptr) {
    if (state->corner_shadow_atlas != nullptr) {
      cairo_surface_destroy(state->corner_shadow_atlas);
      state->corner_shadow_atlas = nullptr;
    }
    g_free(state);
  }
}

static void apply_managed_window_rgba_visual(GtkWindow *win) {
  if (win == nullptr) return;
  GdkScreen *screen = gtk_window_get_screen(win);
  if (screen != nullptr) {
    GdkVisual *visual = gdk_screen_get_rgba_visual(screen);
    if (visual != nullptr && gdk_screen_is_composited(screen)) {
      gtk_widget_set_app_paintable(GTK_WIDGET(win), TRUE);
      gtk_widget_set_visual(GTK_WIDGET(win), visual);
    }
  }
}

// Applies Libadwaitter's frameless CSD setup strictly to windows owned by
// Libadwaitter without monkey-patching GTK_TYPE_WINDOW globally.
static void apply_managed_window_csd(GtkWindow *win) {
  if (win == nullptr) return;
  apply_managed_window_rgba_visual(win);
  GtkStyleContext *ctx = gtk_widget_get_style_context(GTK_WIDGET(win));
  if (ctx != nullptr) {
    gtk_style_context_add_class(ctx, "libadwaitter-csd");
  }
  if (gtk_window_get_titlebar(win) == nullptr) {
    GtkWidget *empty_titlebar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_widget_set_size_request(empty_titlebar, 0, 0);
    gtk_style_context_add_class(gtk_widget_get_style_context(empty_titlebar),
                                "libadwaitter-empty-titlebar");
    gtk_window_set_titlebar(win, empty_titlebar);
  }
  gtk_window_set_decorated(win, TRUE);
}

static gboolean window_draw_cb(GtkWidget *widget, cairo_t *cr,
                               gpointer user_data);
static gboolean on_sub_window_draw_after(GtkWidget *widget, cairo_t *cr,
                                         gpointer user_data);
static gboolean on_sub_window_state_invalidate(GtkWidget *widget,
                                               GdkEventWindowState *event,
                                               gpointer user_data);
static void on_sub_window_active_invalidate(GObject *object, GParamSpec *pspec,
                                            gpointer user_data);
static void on_sub_window_style_invalidate(GtkWidget *widget,
                                           gpointer user_data);
static void on_sub_window_size_allocate(GtkWidget *widget,
                                        GtkAllocation *allocation,
                                        gpointer user_data);
static void apply_window_shadow_margin(GtkWindow *window, gint margin);

static GdkGravity anchor_string_to_gravity(const gchar *name,
                                           GdkGravity fallback) {
  if (name == nullptr) return fallback;
  if (strcmp(name, "topLeft") == 0) return GDK_GRAVITY_NORTH_WEST;
  if (strcmp(name, "top") == 0) return GDK_GRAVITY_NORTH;
  if (strcmp(name, "topRight") == 0) return GDK_GRAVITY_NORTH_EAST;
  if (strcmp(name, "left") == 0) return GDK_GRAVITY_WEST;
  if (strcmp(name, "center") == 0) return GDK_GRAVITY_CENTER;
  if (strcmp(name, "right") == 0) return GDK_GRAVITY_EAST;
  if (strcmp(name, "bottomLeft") == 0) return GDK_GRAVITY_SOUTH_WEST;
  if (strcmp(name, "bottom") == 0) return GDK_GRAVITY_SOUTH;
  if (strcmp(name, "bottomRight") == 0) return GDK_GRAVITY_SOUTH_EAST;
  return fallback;
}

static void on_sub_window_destroyed(GtkWidget *widget, gpointer user_data) {
  FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
  const int64_t view_id = static_cast<int64_t>(GPOINTER_TO_INT(
      g_object_get_data(G_OBJECT(widget), "libadwaitter-view-id")));
  if (g_windows_by_view_id != nullptr && view_id > 0) {
    g_hash_table_remove(g_windows_by_view_id,
                        GINT_TO_POINTER(static_cast<gint>(view_id)));
  }
  if (channel != nullptr && view_id > 0) {
    g_autoptr(FlValue) args = fl_value_new_map();
    fl_value_set_string_take(args, "viewId", fl_value_new_int(view_id));
    fl_method_channel_invoke_method(channel, "onSubWindowDestroyed", args,
                                    nullptr, nullptr, nullptr);
  }
}

static void on_sub_window_destroyed_cleanup(GtkWidget *widget,
                                            gpointer user_data) {
  const gint view_id = GPOINTER_TO_INT(
      g_object_get_data(G_OBJECT(widget), "libadwaitter-view-id"));
  if (g_windows_by_view_id != nullptr && view_id > 0) {
    gpointer current =
        g_hash_table_lookup(g_windows_by_view_id, GINT_TO_POINTER(view_id));
    if (current == widget) {
      g_hash_table_remove(g_windows_by_view_id, GINT_TO_POINTER(view_id));
    }
  }
}

static gboolean on_sub_window_delete_event(GtkWidget *widget, GdkEvent *event,
                                           gpointer user_data) {
  FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
  const int64_t view_id = static_cast<int64_t>(GPOINTER_TO_INT(
      g_object_get_data(G_OBJECT(widget), "libadwaitter-view-id")));
  if (channel != nullptr && view_id > 0) {
    g_autoptr(FlValue) args = fl_value_new_map();
    fl_value_set_string_take(args, "viewId", fl_value_new_int(view_id));
    fl_method_channel_invoke_method(channel, "onSubWindowCloseRequested", args,
                                    nullptr, nullptr, nullptr);
    return TRUE;
  }
  return FALSE;
}

static void on_popup_window_destroyed_cleanup(GtkWidget *widget,
                                              gpointer user_data) {
  const gint view_id = GPOINTER_TO_INT(
      g_object_get_data(G_OBJECT(widget), "libadwaitter-view-id"));
  if (g_popups_by_view_id != nullptr && view_id > 0) {
    gpointer current =
        g_hash_table_lookup(g_popups_by_view_id, GINT_TO_POINTER(view_id));
    if (current == widget) {
      g_hash_table_remove(g_popups_by_view_id, GINT_TO_POINTER(view_id));
    }
  }
}

static void on_popup_window_destroyed(GtkWidget *widget, gpointer user_data) {
  FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
  const int64_t view_id = static_cast<int64_t>(GPOINTER_TO_INT(
      g_object_get_data(G_OBJECT(widget), "libadwaitter-view-id")));
  if (channel != nullptr && view_id > 0) {
    g_autoptr(FlValue) args = fl_value_new_map();
    fl_value_set_string_take(args, "viewId", fl_value_new_int(view_id));
    fl_method_channel_invoke_method(channel, "onPopupDestroyed", args, nullptr,
                                    nullptr, nullptr);
  }
}

static void on_popup_first_frame(FlView *view, gpointer user_data) {
  GtkWindow *popup_win = GTK_WINDOW(user_data);
  if (popup_win != nullptr &&
      GPOINTER_TO_INT(g_object_get_data(G_OBJECT(popup_win),
                                        "libadwaitter-popup-shown")) == 0) {
    g_object_set_data(G_OBJECT(popup_win), "libadwaitter-popup-shown",
                      GINT_TO_POINTER(1));
    gtk_widget_show(GTK_WIDGET(popup_win));
  }
}

static void on_popup_moved_to_rect(GdkWindow *window,
                                   const GdkRectangle *flipped_rect,
                                   const GdkRectangle *final_rect,
                                   gboolean flipped_x, gboolean flipped_y,
                                   gpointer user_data) {
  FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
  if (channel == nullptr || window == nullptr || final_rect == nullptr) {
    return;
  }
  gpointer widget_ptr = nullptr;
  gdk_window_get_user_data(window, &widget_ptr);
  if (widget_ptr == nullptr || !GTK_IS_WINDOW(widget_ptr)) {
    return;
  }
  GtkWindow *popup_win = GTK_WINDOW(widget_ptr);
  const int64_t view_id = static_cast<int64_t>(GPOINTER_TO_INT(
      g_object_get_data(G_OBJECT(popup_win), "libadwaitter-view-id")));
  const gint parent_ox = GPOINTER_TO_INT(
      g_object_get_data(G_OBJECT(popup_win), "libadwaitter-parent-origin-x"));
  const gint parent_oy = GPOINTER_TO_INT(
      g_object_get_data(G_OBJECT(popup_win), "libadwaitter-parent-origin-y"));
  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "viewId", fl_value_new_int(view_id));
  fl_value_set_string_take(args, "offsetX",
                           fl_value_new_float(static_cast<double>(final_rect->x)));
  fl_value_set_string_take(args, "offsetY",
                           fl_value_new_float(static_cast<double>(final_rect->y)));
  fl_value_set_string_take(args, "parentOriginX",
                           fl_value_new_float(static_cast<double>(parent_ox)));
  fl_value_set_string_take(args, "parentOriginY",
                           fl_value_new_float(static_cast<double>(parent_oy)));
  fl_method_channel_invoke_method(channel, "onPopupPlacementChanged", args,
                                  nullptr, nullptr, nullptr);
}

static GtkWindow *resolve_target_window(GtkWindow *default_window,
                                        FlValue *args) {
  if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP &&
      g_windows_by_view_id != nullptr) {
    FlValue *v = fl_value_lookup_string(args, "viewId");
    if (v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_INT) {
      gint view_id = static_cast<gint>(fl_value_get_int(v));
      gpointer found =
          g_hash_table_lookup(g_windows_by_view_id, GINT_TO_POINTER(view_id));
      if (found != nullptr) {
        return GTK_WINDOW(found);
      }
    }
  }
  return default_window;
}

static GtkWindow *lookup_sub_window(int64_t view_id) {
  if (view_id <= 0 || g_windows_by_view_id == nullptr) {
    return nullptr;
  }
  gpointer found = g_hash_table_lookup(
      g_windows_by_view_id, GINT_TO_POINTER(static_cast<gint>(view_id)));
  if (found != nullptr && GTK_IS_WINDOW(found)) {
    return GTK_WINDOW(found);
  }
  return nullptr;
}

static gboolean is_gdk_window_tiled(GtkWindow *window) {
  GdkWindow *gdk_win = gtk_widget_get_window(GTK_WIDGET(window));
  if (gdk_win == nullptr) return FALSE;
  GdkWindowState state = gdk_window_get_state(gdk_win);
  return (state &
          (GDK_WINDOW_STATE_TILED | GDK_WINDOW_STATE_TOP_TILED |
           GDK_WINDOW_STATE_RIGHT_TILED | GDK_WINDOW_STATE_BOTTOM_TILED |
           GDK_WINDOW_STATE_LEFT_TILED | GDK_WINDOW_STATE_FULLSCREEN)) != 0;
}

static gboolean on_window_state_changed(GtkWidget *widget,
                                        GdkEventWindowState *event,
                                        gpointer user_data) {
  FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
  if (channel == nullptr || event == nullptr) return FALSE;
  gint view_id = GPOINTER_TO_INT(
      g_object_get_data(G_OBJECT(widget), "libadwaitter-view-id"));
  GdkWindowState state = event->new_window_state;
  gboolean is_max = (state & GDK_WINDOW_STATE_MAXIMIZED) != 0;
  gboolean is_fullscreen = (state & GDK_WINDOW_STATE_FULLSCREEN) != 0;
  gboolean is_tiled =
      (state & (GDK_WINDOW_STATE_TILED | GDK_WINDOW_STATE_TOP_TILED |
                GDK_WINDOW_STATE_RIGHT_TILED | GDK_WINDOW_STATE_BOTTOM_TILED |
                GDK_WINDOW_STATE_LEFT_TILED | GDK_WINDOW_STATE_FULLSCREEN)) !=
      0;
  gboolean is_hidden =
      (state & (GDK_WINDOW_STATE_ICONIFIED | GDK_WINDOW_STATE_WITHDRAWN)) != 0;
  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "viewId", fl_value_new_int(view_id));
  fl_value_set_string_take(args, "isMaximized", fl_value_new_bool(is_max));
  fl_value_set_string_take(args, "isFullscreen",
                           fl_value_new_bool(is_fullscreen));
  fl_value_set_string_take(args, "isTiled", fl_value_new_bool(is_tiled));
  fl_value_set_string_take(args, "isHidden", fl_value_new_bool(is_hidden));
  fl_method_channel_invoke_method(channel, "onWindowStateChanged", args,
                                  nullptr, nullptr, nullptr);
  return FALSE;
}

static void on_window_active_changed(GObject *object, GParamSpec *pspec,
                                     gpointer user_data) {
  GtkWindow *window = GTK_WINDOW(object);
  FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
  if (channel == nullptr) return;
  gint view_id = GPOINTER_TO_INT(
      g_object_get_data(G_OBJECT(window), "libadwaitter-view-id"));
  gboolean active = gtk_window_is_active(window);
  gboolean is_dragging =
      GPOINTER_TO_INT(g_object_get_data(G_OBJECT(window),
                                        "libadwaitter-interactive-drag")) != 0;
  gboolean is_dnd_drag =
      GPOINTER_TO_INT(g_object_get_data(G_OBJECT(window),
                                        "libadwaitter-dnd-drag")) != 0;

  if (active) {
    g_object_set_data(G_OBJECT(window), "libadwaitter-interactive-drag",
                      GINT_TO_POINTER(0));
  } else if (is_dragging || is_dnd_drag) {
    return;
  }

  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "viewId", fl_value_new_int(view_id));
  fl_value_set_string_take(args, "isActive", fl_value_new_bool(active));
  fl_method_channel_invoke_method(channel, "onWindowActiveChanged", args,
                                  nullptr, nullptr, nullptr);
}

static gboolean on_touchpad_pinch_event(GtkWidget *widget, GdkEvent *event,
                                        gpointer user_data) {
  if (event == nullptr || event->type != GDK_TOUCHPAD_PINCH) {
    return FALSE;
  }
  FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
  if (channel == nullptr) {
    return FALSE;
  }
  const GdkEventTouchpadPinch *pinch = &event->touchpad_pinch;
  const gchar *phase_str = nullptr;
  switch (pinch->phase) {
    case GDK_TOUCHPAD_GESTURE_PHASE_BEGIN:
      phase_str = "start";
      break;
    case GDK_TOUCHPAD_GESTURE_PHASE_UPDATE:
      phase_str = "update";
      break;
    case GDK_TOUCHPAD_GESTURE_PHASE_END:
    case GDK_TOUCHPAD_GESTURE_PHASE_CANCEL:
      phase_str = "end";
      break;
    default:
      return FALSE;
  }

  gint view_id = 0;
  GtkWidget *toplevel = gtk_widget_get_toplevel(widget);
  if (GTK_IS_WINDOW(toplevel)) {
    view_id = GPOINTER_TO_INT(
        g_object_get_data(G_OBJECT(toplevel), "libadwaitter-view-id"));
  }

  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "viewId", fl_value_new_int(view_id));
  fl_value_set_string_take(args, "phase", fl_value_new_string(phase_str));
  fl_value_set_string_take(args, "scale", fl_value_new_float(pinch->scale));
  fl_value_set_string_take(args, "x", fl_value_new_float(pinch->x));
  fl_value_set_string_take(args, "y", fl_value_new_float(pinch->y));
  fl_method_channel_invoke_method(channel, "onTouchpadPinch", args, nullptr,
                                  nullptr, nullptr);
  return FALSE;
}

static void attach_touchpad_pinch(GtkWindow *window, GtkWidget *view,
                                  FlMethodChannel *channel) {
  if (window == nullptr || view == nullptr || channel == nullptr) {
    return;
  }
  gtk_widget_add_events(GTK_WIDGET(window), GDK_TOUCHPAD_GESTURE_MASK);
  gtk_widget_add_events(view, GDK_TOUCHPAD_GESTURE_MASK);
  g_signal_connect_object(view, "event", G_CALLBACK(on_touchpad_pinch_event),
                          channel, static_cast<GConnectFlags>(0));
}

static gboolean on_window_post_drag_event(GtkWidget *widget, GdkEvent *event,
                                          gpointer user_data) {
  gboolean is_dragging =
      GPOINTER_TO_INT(g_object_get_data(G_OBJECT(widget),
                                        "libadwaitter-interactive-drag")) != 0;
  if (is_dragging) {
    g_object_set_data(G_OBJECT(widget), "libadwaitter-interactive-drag",
                      GINT_TO_POINTER(0));
    GtkWindow *window = GTK_WINDOW(widget);
    FlMethodChannel *channel = FL_METHOD_CHANNEL(user_data);
    if (channel == nullptr) return FALSE;
    gint view_id = GPOINTER_TO_INT(
        g_object_get_data(G_OBJECT(window), "libadwaitter-view-id"));
    gboolean active = gtk_window_is_active(window);
    if (!active) {
      g_autoptr(FlValue) args = fl_value_new_map();
      fl_value_set_string_take(args, "viewId", fl_value_new_int(view_id));
      fl_value_set_string_take(args, "isActive", fl_value_new_bool(FALSE));
      fl_method_channel_invoke_method(channel, "onWindowActiveChanged", args,
                                      nullptr, nullptr, nullptr);
    }
  }
  return FALSE;
}

typedef struct {
  GWeakRef device_ref;
  gint button;
  gdouble x;
  gdouble y;
  gdouble root_x;
  gdouble root_y;
  guint32 timestamp;
} LastPointerState;

static void last_pointer_state_free(gpointer data) {
  auto *state = static_cast<LastPointerState *>(data);
  if (state == nullptr) return;
  g_weak_ref_clear(&state->device_ref);
  g_free(state);
}

static gboolean on_capture_pointer_event(GtkWidget *widget, GdkEvent *event,
                                         gpointer user_data) {
  GtkWindow *window = GTK_WINDOW(user_data);
  if (window == nullptr || event == nullptr) return FALSE;
  LastPointerState *state = static_cast<LastPointerState *>(
      g_object_get_data(G_OBJECT(window), "libadwaitter-last-pointer"));
  if (state == nullptr) {
    state = g_new0(LastPointerState, 1);
    g_weak_ref_init(&state->device_ref, nullptr);
    g_object_set_data_full(G_OBJECT(window), "libadwaitter-last-pointer", state,
                           last_pointer_state_free);
  }
  GdkDevice *dev = gdk_event_get_device(event);
  if (dev != nullptr) {
    g_weak_ref_set(&state->device_ref, dev);
  }
  gdouble wx = 0, wy = 0;
  if (gdk_event_get_coords(event, &wx, &wy)) {
    state->x = wx;
    state->y = wy;
  }
  gdouble rx = 0, ry = 0;
  if (gdk_event_get_root_coords(event, &rx, &ry)) {
    state->root_x = rx;
    state->root_y = ry;
  }
  guint32 ts = gdk_event_get_time(event);
  if (ts != GDK_CURRENT_TIME) {
    state->timestamp = ts;
  }
  guint btn = 0;
  if (gdk_event_get_button(event, &btn) && btn > 0) {
    state->button = static_cast<gint>(btn);
  } else if (state->button == 0) {
    state->button = 1;
  }
  return FALSE;
}

static void release_fl_view_pointer_state(GtkWindow *window,
                                          LastPointerState *state) {
  GtkWidget *view_widget =
      GTK_WIDGET(g_object_get_data(G_OBJECT(window), "libadwaitter-fl-view"));
  if (view_widget == nullptr) return;
  GdkWindow *view_gdk_win = gtk_widget_get_window(view_widget);
  if (view_gdk_win == nullptr) return;

  GdkEvent *rel = gdk_event_new(GDK_BUTTON_RELEASE);
  rel->button.window = GDK_WINDOW(g_object_ref(view_gdk_win));
  rel->button.send_event = TRUE;
  rel->button.time = state != nullptr ? state->timestamp : GDK_CURRENT_TIME;
  rel->button.x = state != nullptr ? state->x : 0.0;
  rel->button.y = state != nullptr ? state->y : 0.0;
  rel->button.x_root = state != nullptr ? state->root_x : 0.0;
  rel->button.y_root = state != nullptr ? state->root_y : 0.0;
  rel->button.button =
      (state != nullptr && state->button > 0) ? state->button : 1;
  rel->button.state = GDK_BUTTON1_MASK;
  if (state != nullptr) {
    g_autoptr(GdkDevice) dev = GDK_DEVICE(g_weak_ref_get(&state->device_ref));
    if (dev != nullptr) {
      gdk_event_set_device(rel, dev);
    }
  }
  gtk_widget_event(view_widget, rel);
  gdk_event_free(rel);
}

struct WindowBridgeState {
  FlMethodChannel *channel = nullptr;
  FlEngine *engine = nullptr;
  GWeakRef window_ref;
  gint main_view_id = 0;
};

static void window_bridge_state_free(gpointer data) {
  auto *state = static_cast<WindowBridgeState *>(data);
  if (state == nullptr) return;
  if (state->channel != nullptr) {
    fl_method_channel_set_method_call_handler(state->channel, nullptr, nullptr,
                                              nullptr);
  }
  if (g_windows_by_view_id != nullptr) {
    g_hash_table_remove(g_windows_by_view_id, GINT_TO_POINTER(0));
    g_hash_table_remove(g_windows_by_view_id,
                        GINT_TO_POINTER(state->main_view_id));
  }
  g_weak_ref_clear(&state->window_ref);
  g_clear_object(&state->engine);
  g_clear_object(&state->channel);
  g_free(state);
}

static void on_sub_window_first_frame(FlView *view, gpointer user_data) {
  GtkWindow *sub_win = GTK_WINDOW(user_data);
  if (sub_win != nullptr &&
      GPOINTER_TO_INT(g_object_get_data(G_OBJECT(sub_win),
                                        "libadwaitter-sub-shown")) == 0) {
    g_object_set_data(G_OBJECT(sub_win), "libadwaitter-sub-shown",
                      GINT_TO_POINTER(1));
    if (view != nullptr) {
      gtk_widget_grab_focus(GTK_WIDGET(view));
    }
    gtk_window_present_with_time(sub_win, gtk_get_current_event_time());
  }
}

static void apply_geometry_constraints(GtkWindow *win, FlValue *args) {
  if (win == nullptr || args == nullptr ||
      fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return;
  }
  GdkGeometry geom{};
  GdkWindowHints hints = static_cast<GdkWindowHints>(0);

  const double min_w = extract_finite_double(args, "minWidth", -1.0);
  const double min_h = extract_finite_double(args, "minHeight", -1.0);
  const double max_w = extract_finite_double(args, "maxWidth", -1.0);
  const double max_h = extract_finite_double(args, "maxHeight", -1.0);

  if (min_w >= 0.0 || min_h >= 0.0) {
    geom.min_width = min_w >= 0.0 ? safe_double_to_int(min_w, 1, 1, 32767) : 0;
    geom.min_height =
        min_h >= 0.0 ? safe_double_to_int(min_h, 1, 1, 32767) : 0;
    hints = static_cast<GdkWindowHints>(hints | GDK_HINT_MIN_SIZE);
  }
  if (max_w >= 0.0 || max_h >= 0.0) {
    geom.max_width =
        max_w >= 0.0 ? safe_double_to_int(max_w, 32767, 1, 32767) : G_MAXINT;
    geom.max_height =
        max_h >= 0.0 ? safe_double_to_int(max_h, 32767, 1, 32767) : G_MAXINT;
    hints = static_cast<GdkWindowHints>(hints | GDK_HINT_MAX_SIZE);
  }
  if (hints != 0) {
    gtk_window_set_geometry_hints(win, nullptr, &geom, hints);
  }
}

static void handle_create_sub_window(WindowBridgeState *bridge_state,
                                     FlMethodChannel *channel,
                                     FlMethodCall *method_call,
                                     FlValue *call_args) {
  if (bridge_state == nullptr || bridge_state->engine == nullptr) {
    fl_method_call_respond_error(method_call, "NO_ENGINE",
                                 "Flutter engine is unavailable.", nullptr,
                                 nullptr);
    return;
  }

  const gint width = safe_double_to_int(
      extract_finite_double(call_args, "width", 800.0), 800, 1, 16384);
  const gint height = safe_double_to_int(
      extract_finite_double(call_args, "height", 600.0), 600, 1, 16384);
  const gchar *title = extract_string(call_args, "title", "");
  const int64_t parent_view_id = extract_int64(call_args, "parentViewId", 0);
  const gchar *initial_pos =
      extract_string(call_args, "initialPosition", "centerOnParent");

  GtkWindow *sub_win = GTK_WINDOW(gtk_window_new(GTK_WINDOW_TOPLEVEL));
  gtk_window_set_title(sub_win, title);
  gtk_window_set_default_size(sub_win, width, height);
  apply_geometry_constraints(sub_win, call_args);
  apply_managed_window_csd(sub_win);
  libadwaitter::AttachWaylandWindowIcon(sub_win);

  if (g_windows_by_view_id == nullptr) {
    g_windows_by_view_id = g_hash_table_new(g_direct_hash, g_direct_equal);
  }
  GtkWindow *parent_win = GTK_WINDOW(g_hash_table_lookup(
      g_windows_by_view_id,
      GINT_TO_POINTER(static_cast<gint>(parent_view_id))));
  if (parent_win != nullptr && parent_win != sub_win) {
    gtk_window_set_transient_for(sub_win, parent_win);
  }

  if (strcmp(initial_pos, "centerOnScreen") == 0) {
    gtk_window_set_position(sub_win, GTK_WIN_POS_CENTER);
  } else if (strcmp(initial_pos, "systemDefault") == 0) {
    gtk_window_set_position(sub_win, GTK_WIN_POS_NONE);
  } else if (strcmp(initial_pos, "custom") == 0) {
    const double px = extract_finite_double(call_args, "positionX", NAN);
    const double py = extract_finite_double(call_args, "positionY", NAN);
    if (std::isfinite(px) && std::isfinite(py)) {
      gtk_window_move(sub_win, safe_double_to_int(px, 0, -32768, 32767),
                      safe_double_to_int(py, 0, -32768, 32767));
    }
  } else {
    gtk_window_set_position(sub_win, GTK_WIN_POS_CENTER_ON_PARENT);
  }

  gtk_widget_realize(GTK_WIDGET(sub_win));
  FlView *sub_view = fl_view_new_for_engine(bridge_state->engine);
  if (sub_view == nullptr) {
    gtk_widget_destroy(GTK_WIDGET(sub_win));
    fl_method_call_respond_error(method_call, "CREATE_VIEW_FAILED",
                                 "fl_view_new_for_engine returned null.",
                                 nullptr, nullptr);
    return;
  }

  const GdkRGBA transparent = {0.0, 0.0, 0.0, 0.0};
  fl_view_set_background_color(sub_view, &transparent);
  gtk_container_add(GTK_CONTAINER(sub_win), GTK_WIDGET(sub_view));
  gtk_widget_show(GTK_WIDGET(sub_view));

  const int64_t view_id = fl_view_get_id(sub_view);
  if (view_id <= 0) {
    gtk_widget_destroy(GTK_WIDGET(sub_win));
    fl_method_call_respond_error(method_call, "INVALID_VIEW_ID",
                                 "Secondary FlView returned invalid view ID.",
                                 nullptr, nullptr);
    return;
  }

  g_object_set_data(G_OBJECT(sub_win), "libadwaitter-view-id",
                    GINT_TO_POINTER(static_cast<gint>(view_id)));
  g_object_set_data(G_OBJECT(sub_win), "libadwaitter-fl-view", sub_view);
  g_hash_table_insert(g_windows_by_view_id,
                      GINT_TO_POINTER(static_cast<gint>(view_id)), sub_win);

  auto *draw_state = g_new0(SubWindowDrawState, 1);
  draw_state->view = GTK_WIDGET(sub_view);
  draw_state->full_draws_remaining = 3;
  g_object_set_data_full(G_OBJECT(sub_win), "libadwaitter-draw-state",
                         draw_state, destroy_sub_window_draw_state);

  g_signal_connect(sub_win, "destroy",
                   G_CALLBACK(on_sub_window_destroyed_cleanup), nullptr);
  g_signal_connect_object(sub_win, "destroy",
                          G_CALLBACK(on_sub_window_destroyed), channel,
                          static_cast<GConnectFlags>(0));
  g_signal_connect_object(sub_win, "delete-event",
                          G_CALLBACK(on_sub_window_delete_event), channel,
                          static_cast<GConnectFlags>(0));
  g_signal_connect(sub_win, "draw", G_CALLBACK(window_draw_cb), draw_state);
  g_signal_connect_after(sub_win, "draw", G_CALLBACK(on_sub_window_draw_after),
                         draw_state);
  g_signal_connect(sub_win, "size-allocate",
                   G_CALLBACK(on_sub_window_size_allocate), draw_state);
  g_signal_connect(sub_win, "window-state-event",
                   G_CALLBACK(on_sub_window_state_invalidate), draw_state);
  g_signal_connect(sub_win, "notify::is-active",
                   G_CALLBACK(on_sub_window_active_invalidate), draw_state);
  g_signal_connect(sub_win, "style-updated",
                   G_CALLBACK(on_sub_window_style_invalidate), draw_state);
  g_signal_connect_object(sub_win, "notify::is-active",
                          G_CALLBACK(on_window_active_changed), channel,
                          static_cast<GConnectFlags>(0));
  g_signal_connect_object(sub_win, "window-state-event",
                          G_CALLBACK(on_window_state_changed), channel,
                          static_cast<GConnectFlags>(0));
  gtk_widget_add_events(GTK_WIDGET(sub_win),
                        GDK_ENTER_NOTIFY_MASK | GDK_BUTTON_RELEASE_MASK);
  g_signal_connect(sub_view, "button-press-event",
                   G_CALLBACK(on_capture_pointer_event), sub_win);
  g_signal_connect(sub_view, "motion-notify-event",
                   G_CALLBACK(on_capture_pointer_event), sub_win);
  attach_touchpad_pinch(sub_win, GTK_WIDGET(sub_view), channel);
  g_signal_connect_object(sub_win, "enter-notify-event",
                          G_CALLBACK(on_window_post_drag_event), channel,
                          static_cast<GConnectFlags>(0));
  g_signal_connect_object(sub_win, "button-release-event",
                          G_CALLBACK(on_window_post_drag_event), channel,
                          static_cast<GConnectFlags>(0));
  // Wait for FlView's first rendered frame before presenting the window on
  // Wayland/X11 so the compositor never waits on an empty 0x0 subsurface.
  if (g_signal_lookup("first-frame", fl_view_get_type()) != 0) {
    g_signal_connect_object(sub_view, "first-frame",
                            G_CALLBACK(on_sub_window_first_frame), sub_win,
                            static_cast<GConnectFlags>(0));
  } else {
    g_object_set_data(G_OBJECT(sub_win), "libadwaitter-sub-shown",
                      GINT_TO_POINTER(1));
    gtk_widget_grab_focus(GTK_WIDGET(sub_view));
    gtk_window_present_with_time(sub_win, gtk_get_current_event_time());
    on_window_active_changed(G_OBJECT(sub_win), nullptr, channel);
  }

  g_autoptr(FlValue) result = fl_value_new_map();
  fl_value_set_string_take(result, "viewId", fl_value_new_int(view_id));
  fl_method_call_respond_success(method_call, result, nullptr);
}

static void handle_create_popup_window(WindowBridgeState *bridge_state,
                                       FlMethodChannel *channel,
                                       FlMethodCall *method_call,
                                       FlValue *call_args) {
  if (bridge_state == nullptr || bridge_state->engine == nullptr) {
    fl_method_call_respond_error(method_call, "NO_ENGINE",
                                 "Flutter engine is unavailable.", nullptr,
                                 nullptr);
    return;
  }
  const int64_t parent_view_id = extract_int64(call_args, "parentViewId", 0);
  GtkWindow *parent_win =
      g_windows_by_view_id != nullptr
          ? GTK_WINDOW(g_hash_table_lookup(
                g_windows_by_view_id,
                GINT_TO_POINTER(static_cast<gint>(parent_view_id))))
          : nullptr;
  if (parent_win == nullptr || !GTK_IS_WINDOW(parent_win)) {
    fl_method_call_respond_error(method_call, "NO_PARENT",
                                 "Parent window not found for popup.", nullptr,
                                 nullptr);
    return;
  }

  GdkWindow *parent_gdk = gtk_widget_get_window(GTK_WIDGET(parent_win));
  if (parent_gdk == nullptr) {
    fl_method_call_respond_error(method_call, "PARENT_UNREALIZED",
                                 "Parent GdkWindow is not realized.", nullptr,
                                 nullptr);
    return;
  }

  GtkWindow *popup_win = GTK_WINDOW(gtk_window_new(GTK_WINDOW_POPUP));
  gtk_window_set_type_hint(popup_win, GDK_WINDOW_TYPE_HINT_POPUP_MENU);
  gtk_window_set_decorated(popup_win, FALSE);
  gtk_window_set_transient_for(popup_win, parent_win);
  apply_managed_window_rgba_visual(popup_win);
  apply_geometry_constraints(popup_win, call_args);

  const gboolean accept_focus = extract_bool(call_args, "acceptFocus", TRUE);
  if (!accept_focus) {
    gtk_window_set_accept_focus(popup_win, FALSE);
    gtk_window_set_focus_on_map(popup_win, FALSE);
    gtk_widget_set_can_focus(GTK_WIDGET(popup_win), FALSE);
  }

  gtk_widget_realize(GTK_WIDGET(popup_win));
  if (!accept_focus) {
    GdkWindow *popup_gdk = gtk_widget_get_window(GTK_WIDGET(popup_win));
    if (popup_gdk != nullptr) {
      gdk_window_set_pass_through(popup_gdk, TRUE);
    }
  }

  FlView *popup_view = fl_view_new_sized_to_content(bridge_state->engine);
  if (popup_view == nullptr) {
    gtk_widget_destroy(GTK_WIDGET(popup_win));
    fl_method_call_respond_error(method_call, "CREATE_VIEW_FAILED",
                                 "fl_view_new_sized_to_content returned null.",
                                 nullptr, nullptr);
    return;
  }

  const GdkRGBA transparent = {0.0, 0.0, 0.0, 0.0};
  fl_view_set_background_color(popup_view, &transparent);
  gtk_container_add(GTK_CONTAINER(popup_win), GTK_WIDGET(popup_view));
  gtk_widget_show(GTK_WIDGET(popup_view));

  const int64_t view_id = fl_view_get_id(popup_view);
  if (view_id <= 0) {
    gtk_widget_destroy(GTK_WIDGET(popup_win));
    fl_method_call_respond_error(method_call, "INVALID_VIEW_ID",
                                 "Popup FlView returned invalid view ID.",
                                 nullptr, nullptr);
    return;
  }

  if (g_popups_by_view_id == nullptr) {
    g_popups_by_view_id = g_hash_table_new(g_direct_hash, g_direct_equal);
  }
  g_object_set_data(G_OBJECT(popup_win), "libadwaitter-view-id",
                    GINT_TO_POINTER(static_cast<gint>(view_id)));
  g_object_set_data(G_OBJECT(popup_win), "libadwaitter-fl-view", popup_view);
  g_hash_table_insert(g_popups_by_view_id,
                      GINT_TO_POINTER(static_cast<gint>(view_id)), popup_win);

  FlView *parent_view =
      FL_VIEW(g_object_get_data(G_OBJECT(parent_win), "libadwaitter-fl-view"));
  gint parent_ox = 0;
  gint parent_oy = 0;
  if (parent_view != nullptr) {
    gtk_widget_translate_coordinates(GTK_WIDGET(parent_view),
                                     GTK_WIDGET(parent_win), 0, 0, &parent_ox,
                                     &parent_oy);
  }
  g_object_set_data(G_OBJECT(popup_win), "libadwaitter-parent-origin-x",
                    GINT_TO_POINTER(parent_ox));
  g_object_set_data(G_OBJECT(popup_win), "libadwaitter-parent-origin-y",
                    GINT_TO_POINTER(parent_oy));

  GdkRectangle anchor_rect{};
  anchor_rect.x = parent_ox + safe_double_to_int(
      extract_finite_double(call_args, "anchorLeft", 0.0), 0, -16384, 16384);
  anchor_rect.y = parent_oy + safe_double_to_int(
      extract_finite_double(call_args, "anchorTop", 0.0), 0, -16384, 16384);
  anchor_rect.width = safe_double_to_int(
      extract_finite_double(call_args, "anchorWidth", 1.0), 1, 1, 16384);
  anchor_rect.height = safe_double_to_int(
      extract_finite_double(call_args, "anchorHeight", 1.0), 1, 1, 16384);

  const GdkGravity rect_anchor = anchor_string_to_gravity(
      extract_string(call_args, "parentAnchor", "bottom"), GDK_GRAVITY_SOUTH);
  const GdkGravity window_anchor = anchor_string_to_gravity(
      extract_string(call_args, "childAnchor", "top"), GDK_GRAVITY_NORTH);
  const gint offset_x = safe_double_to_int(
      extract_finite_double(call_args, "offsetX", 0.0), 0, -16384, 16384);
  const gint offset_y = safe_double_to_int(
      extract_finite_double(call_args, "offsetY", 0.0), 0, -16384, 16384);
  const GdkAnchorHints hints = static_cast<GdkAnchorHints>(
      GDK_ANCHOR_FLIP_X | GDK_ANCHOR_FLIP_Y | GDK_ANCHOR_SLIDE_X |
      GDK_ANCHOR_SLIDE_Y);

  g_signal_connect(popup_win, "draw", G_CALLBACK(window_draw_cb), nullptr);
  g_signal_connect(popup_win, "destroy",
                   G_CALLBACK(on_popup_window_destroyed_cleanup), nullptr);
  g_signal_connect_object(popup_win, "destroy",
                          G_CALLBACK(on_popup_window_destroyed), channel,
                          static_cast<GConnectFlags>(0));
  if (g_signal_lookup("first-frame", fl_view_get_type()) != 0) {
    g_signal_connect_object(popup_view, "first-frame",
                            G_CALLBACK(on_popup_first_frame), popup_win,
                            static_cast<GConnectFlags>(0));
  } else {
    g_object_set_data(G_OBJECT(popup_win), "libadwaitter-popup-shown",
                      GINT_TO_POINTER(1));
    gtk_widget_show(GTK_WIDGET(popup_win));
  }

  GdkWindow *popup_gdk = gtk_widget_get_window(GTK_WIDGET(popup_win));
  if (popup_gdk != nullptr) {
    g_signal_connect_object(popup_gdk, "moved-to-rect",
                            G_CALLBACK(on_popup_moved_to_rect), channel,
                            static_cast<GConnectFlags>(0));
    gdk_window_move_to_rect(popup_gdk, &anchor_rect, rect_anchor, window_anchor,
                            hints, offset_x, offset_y);
  }

  g_autoptr(FlValue) result = fl_value_new_map();
  fl_value_set_string_take(result, "viewId", fl_value_new_int(view_id));
  fl_method_call_respond_success(method_call, result, nullptr);
}

static void window_method_call_handler(FlMethodChannel *channel,
                                       FlMethodCall *method_call,
                                       gpointer user_data) {
  auto *bridge_state = static_cast<WindowBridgeState *>(user_data);
  g_autoptr(GtkWindow) default_window =
      bridge_state != nullptr
          ? GTK_WINDOW(g_weak_ref_get(&bridge_state->window_ref))
          : nullptr;
  FlValue *call_args = fl_method_call_get_args(method_call);
  const gchar *method = fl_method_call_get_name(method_call);

  if (strcmp(method, "createSubWindow") == 0) {
    handle_create_sub_window(bridge_state, channel, method_call, call_args);
    return;
  }
  if (strcmp(method, "destroySubWindow") == 0) {
    const int64_t view_id = extract_int64(call_args, "viewId", 0);
    GtkWindow *sub_win = lookup_sub_window(view_id);
    if (sub_win != nullptr && sub_win != default_window) {
      gtk_widget_destroy(GTK_WIDGET(sub_win));
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }
  if (strcmp(method, "setSubWindowTitle") == 0) {
    const int64_t view_id = extract_int64(call_args, "viewId", 0);
    GtkWindow *sub_win = lookup_sub_window(view_id);
    if (sub_win != nullptr) {
      gtk_window_set_title(sub_win, extract_string(call_args, "title", ""));
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }
  if (strcmp(method, "activateSubWindow") == 0) {
    const int64_t view_id = extract_int64(call_args, "viewId", 0);
    GtkWindow *sub_win = lookup_sub_window(view_id);
    if (sub_win != nullptr) {
      gtk_window_present_with_time(sub_win, gtk_get_current_event_time());
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }
  if (strcmp(method, "createPopupWindow") == 0) {
    handle_create_popup_window(bridge_state, channel, method_call, call_args);
    return;
  }
  if (strcmp(method, "destroyPopupWindow") == 0) {
    const int64_t view_id = extract_int64(call_args, "viewId", 0);
    if (view_id > 0 && g_popups_by_view_id != nullptr) {
      gpointer found = g_hash_table_lookup(
          g_popups_by_view_id, GINT_TO_POINTER(static_cast<gint>(view_id)));
      if (found != nullptr && GTK_IS_WINDOW(found)) {
        gtk_widget_destroy(GTK_WIDGET(found));
      }
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  GtkWindow *window = resolve_target_window(default_window, call_args);
  if (window == nullptr) {
    fl_method_call_respond_error(method_call, "NO_WINDOW",
                                 "Target window is no longer available.",
                                 nullptr, nullptr);
    return;
  }

  if (strcmp(method, "startDragging") == 0) {
    g_object_set_data(G_OBJECT(window), "libadwaitter-interactive-drag",
                      GINT_TO_POINTER(1));
    LastPointerState *state = static_cast<LastPointerState *>(
        g_object_get_data(G_OBJECT(window), "libadwaitter-last-pointer"));
    release_fl_view_pointer_state(window, state);
    if (state != nullptr && state->timestamp != GDK_CURRENT_TIME) {
      gtk_window_begin_move_drag(window, state->button > 0 ? state->button : 1,
                                 static_cast<gint>(state->root_x),
                                 static_cast<gint>(state->root_y),
                                 state->timestamp);
    } else {
      GdkDisplay *display = gdk_display_get_default();
      GdkSeat *seat =
          display != nullptr ? gdk_display_get_default_seat(display) : nullptr;
      GdkDevice *pointer =
          seat != nullptr ? gdk_seat_get_pointer(seat) : nullptr;
      gint x = 0, y = 0;
      if (pointer != nullptr) {
        gdk_device_get_position(pointer, nullptr, &x, &y);
      }
      guint32 timestamp = gtk_get_current_event_time();
      gtk_window_begin_move_drag(window, 1, x, y, timestamp);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  } else if (strcmp(method, "beginResizeDrag") == 0) {
    g_object_set_data(G_OBJECT(window), "libadwaitter-interactive-drag",
                      GINT_TO_POINTER(1));
    const gchar *edge_str = "bottomRight";
    if (call_args != nullptr &&
        fl_value_get_type(call_args) == FL_VALUE_TYPE_MAP) {
      FlValue *val = fl_value_lookup_string(call_args, "edge");
      if (val != nullptr && fl_value_get_type(val) == FL_VALUE_TYPE_STRING) {
        edge_str = fl_value_get_string(val);
      }
    } else if (call_args != nullptr &&
               fl_value_get_type(call_args) == FL_VALUE_TYPE_STRING) {
      edge_str = fl_value_get_string(call_args);
    }

    GdkWindowEdge edge = GDK_WINDOW_EDGE_SOUTH_EAST;
    if (strcmp(edge_str, "top") == 0) {
      edge = GDK_WINDOW_EDGE_NORTH;
    } else if (strcmp(edge_str, "bottom") == 0) {
      edge = GDK_WINDOW_EDGE_SOUTH;
    } else if (strcmp(edge_str, "left") == 0) {
      edge = GDK_WINDOW_EDGE_WEST;
    } else if (strcmp(edge_str, "right") == 0) {
      edge = GDK_WINDOW_EDGE_EAST;
    } else if (strcmp(edge_str, "topLeft") == 0) {
      edge = GDK_WINDOW_EDGE_NORTH_WEST;
    } else if (strcmp(edge_str, "topRight") == 0) {
      edge = GDK_WINDOW_EDGE_NORTH_EAST;
    } else if (strcmp(edge_str, "bottomLeft") == 0) {
      edge = GDK_WINDOW_EDGE_SOUTH_WEST;
    } else if (strcmp(edge_str, "bottomRight") == 0) {
      edge = GDK_WINDOW_EDGE_SOUTH_EAST;
    }

    LastPointerState *state = static_cast<LastPointerState *>(
        g_object_get_data(G_OBJECT(window), "libadwaitter-last-pointer"));
    release_fl_view_pointer_state(window, state);
    if (state != nullptr && state->timestamp != GDK_CURRENT_TIME) {
      gtk_window_begin_resize_drag(
          window, edge, state->button > 0 ? state->button : 1,
          static_cast<gint>(state->root_x), static_cast<gint>(state->root_y),
          state->timestamp);
    } else {
      GdkDisplay *display = gdk_display_get_default();
      GdkSeat *seat =
          display != nullptr ? gdk_display_get_default_seat(display) : nullptr;
      GdkDevice *pointer =
          seat != nullptr ? gdk_seat_get_pointer(seat) : nullptr;
      gint x = 0, y = 0;
      if (pointer != nullptr) {
        gdk_device_get_position(pointer, nullptr, &x, &y);
      }
      guint32 timestamp = gtk_get_current_event_time();
      gtk_window_begin_resize_drag(window, edge, 1, x, y, timestamp);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  } else if (strcmp(method, "close") == 0) {
    if (!libadwaitter::HandleTrayCloseIfEnabled(window)) {
      gtk_window_close(window);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  } else if (strcmp(method, "minimize") == 0) {
    gtk_window_iconify(window);
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  } else if (strcmp(method, "maximize") == 0) {
    if (gtk_window_is_maximized(window)) {
      gtk_window_unmaximize(window);
    } else {
      gtk_window_maximize(window);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  } else if (strcmp(method, "isMaximized") == 0) {
    gboolean is_max = gtk_window_is_maximized(window);
    g_autoptr(FlValue) result = fl_value_new_bool(is_max);
    fl_method_call_respond_success(method_call, result, nullptr);
  } else if (strcmp(method, "setFullscreen") == 0) {
    gboolean fullscreen = extract_bool(call_args, "fullscreen", FALSE);
    if (fullscreen) {
      gtk_window_fullscreen(window);
    } else {
      gtk_window_unfullscreen(window);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  } else if (strcmp(method, "isFullscreen") == 0) {
    GdkWindow *gdk_win = gtk_widget_get_window(GTK_WIDGET(window));
    gboolean is_full = gdk_win != nullptr && (gdk_window_get_state(gdk_win) &
                                              GDK_WINDOW_STATE_FULLSCREEN) != 0;
    g_autoptr(FlValue) result = fl_value_new_bool(is_full);
    fl_method_call_respond_success(method_call, result, nullptr);
  } else if (strcmp(method, "setShadowMargin") == 0) {
    gint margin = static_cast<gint>(extract_int64(call_args, "margin", 0));
    apply_window_shadow_margin(window, margin);
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  } else if (strcmp(method, "isTiled") == 0) {
    gboolean is_tiled = is_gdk_window_tiled(window);
    g_autoptr(FlValue) result = fl_value_new_bool(is_tiled);
    fl_method_call_respond_success(method_call, result, nullptr);
  } else if (strcmp(method, "isActive") == 0) {
    gboolean is_act = gtk_window_is_active(window);
    g_autoptr(FlValue) result = fl_value_new_bool(is_act);
    fl_method_call_respond_success(method_call, result, nullptr);
  } else if (strcmp(method, "getViewOrigin") == 0) {
    FlView *view_widget =
        FL_VIEW(g_object_get_data(G_OBJECT(window), "libadwaitter-fl-view"));
    gint vx = 0;
    gint vy = 0;
    if (view_widget != nullptr && window != nullptr) {
      gtk_widget_translate_coordinates(GTK_WIDGET(view_widget),
                                       GTK_WIDGET(window), 0, 0, &vx, &vy);
    }
    g_autoptr(FlValue) map = fl_value_new_map();
    fl_value_set_string_take(map, "x", fl_value_new_int(vx));
    fl_value_set_string_take(map, "y", fl_value_new_int(vy));
    fl_method_call_respond_success(method_call, map, nullptr);
  } else {
    fl_method_call_respond_not_implemented(method_call, nullptr);
  }
}

static void apply_window_shadow_margin(GtkWindow *window, gint margin) {
  if (window == nullptr) return;
  GtkStyleContext *ctx = gtk_widget_get_style_context(GTK_WIDGET(window));
  if (ctx != nullptr && gtk_style_context_has_class(ctx, "libadwaitter-csd")) {
    return;
  }
  g_object_set_data(G_OBJECT(window), "libadwaitter-shadow-margin",
                    GINT_TO_POINTER(margin));
  GdkWindow *gdk_win = gtk_widget_get_window(GTK_WIDGET(window));
  if (gdk_win != nullptr) {
    gdk_window_set_shadow_width(gdk_win, margin, margin, margin, margin);
  }
}

static void invalidate_sub_window_decoration(SubWindowDrawState *state) {
  if (state != nullptr) {
    state->full_draws_remaining = 3;
  }
}

static gboolean on_sub_window_state_invalidate(GtkWidget *widget,
                                               GdkEventWindowState *event,
                                               gpointer user_data) {
  invalidate_sub_window_decoration(
      static_cast<SubWindowDrawState *>(user_data));
  return FALSE;
}

static void on_sub_window_active_invalidate(GObject *object, GParamSpec *pspec,
                                            gpointer user_data) {
  invalidate_sub_window_decoration(
      static_cast<SubWindowDrawState *>(user_data));
}

static void on_sub_window_style_invalidate(GtkWidget *widget,
                                           gpointer user_data) {
  invalidate_sub_window_decoration(
      static_cast<SubWindowDrawState *>(user_data));
}

static void on_sub_window_size_allocate(GtkWidget *widget,
                                        GtkAllocation *allocation,
                                        gpointer user_data) {
  auto *state = static_cast<SubWindowDrawState *>(user_data);
  if (state != nullptr && (allocation->width != state->last_width ||
                           allocation->height != state->last_height)) {
    state->last_width = allocation->width;
    state->last_height = allocation->height;
    state->full_draws_remaining = 3;
  }
}

static gboolean is_window_square_corners(GtkWidget *toplevel) {
  if (toplevel == nullptr) {
    return FALSE;
  }
  GdkWindow *gdk_win = gtk_widget_get_window(toplevel);
  if (gdk_win == nullptr) {
    return FALSE;
  }
  GdkWindowState state = gdk_window_get_state(gdk_win);
  return (state & (GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN |
                   GDK_WINDOW_STATE_TILED | GDK_WINDOW_STATE_TOP_TILED |
                   GDK_WINDOW_STATE_RIGHT_TILED | GDK_WINDOW_STATE_BOTTOM_TILED |
                   GDK_WINDOW_STATE_LEFT_TILED)) != 0;
}

static void ensure_sub_window_corner_shadow_atlas(SubWindowDrawState *state,
                                                  GtkWidget *window) {
  gint scale = gtk_widget_get_scale_factor(window);
  if (scale < 1) {
    scale = 1;
  }
  gboolean active = gtk_window_is_active(GTK_WINDOW(window));
  if (state->corner_shadow_atlas != nullptr &&
      state->corner_shadow_scale == scale &&
      state->corner_shadow_active == active) {
    return;
  }
  if (state->corner_shadow_atlas != nullptr) {
    cairo_surface_destroy(state->corner_shadow_atlas);
    state->corner_shadow_atlas = nullptr;
  }
  const gint atlas_size = 96;
  cairo_surface_t *surface = cairo_image_surface_create(
      CAIRO_FORMAT_ARGB32, atlas_size * scale, atlas_size * scale);
  cairo_surface_set_device_scale(surface, scale, scale);
  cairo_t *cr = cairo_create(surface);
  cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
  cairo_paint(cr);
  cairo_set_operator(cr, CAIRO_OPERATOR_OVER);

  GtkStyleContext *ctx = gtk_style_context_new();
  GtkWidgetPath *path = gtk_widget_path_new();
  gtk_widget_path_append_type(path, GTK_TYPE_WIDGET);
  gtk_style_context_set_path(ctx, path);
  gtk_widget_path_unref(path);

  GtkCssProvider *provider = gtk_css_provider_new();
  const gchar *css =
      active
          ? "* { border-radius: 15px; background-color: transparent; "
            "border: none; box-shadow: 0 1px 4px 0 rgba(0, 0, 0, 0.34); }"
          : "* { border-radius: 15px; background-color: transparent; "
            "border: none; box-shadow: 0 1px 4px 0 rgba(0, 0, 0, 0.18); }";
  gtk_css_provider_load_from_data(provider, css, -1, nullptr);
  gtk_style_context_add_provider(ctx, GTK_STYLE_PROVIDER(provider),
                                 GTK_STYLE_PROVIDER_PRIORITY_USER);
  gtk_render_background(ctx, cr, 16.0, 16.0, 64.0, 64.0);
  g_object_unref(provider);
  g_object_unref(ctx);
  cairo_destroy(cr);

  state->corner_shadow_atlas = surface;
  state->corner_shadow_scale = scale;
  state->corner_shadow_active = active;
}

static void draw_sub_window_corner_shadows(GtkWidget *widget, cairo_t *cr,
                                           SubWindowDrawState *state) {
  if (state == nullptr || state->view == nullptr ||
      !gtk_widget_get_mapped(state->view) ||
      is_window_square_corners(widget)) {
    return;
  }
  gint vx = 0, vy = 0;
  if (!gtk_widget_translate_coordinates(state->view, widget, 0, 0, &vx, &vy)) {
    return;
  }
  GtkAllocation view_alloc;
  gtk_widget_get_allocation(state->view, &view_alloc);
  const double r = 15.0;
  if (view_alloc.width <= r * 2.0 || view_alloc.height <= r * 2.0) {
    return;
  }
  ensure_sub_window_corner_shadow_atlas(state, widget);
  if (state->corner_shadow_atlas == nullptr) {
    return;
  }

  double cx1 = 0, cy1 = 0, cx2 = 0, cy2 = 0;
  cairo_clip_extents(cr, &cx1, &cy1, &cx2, &cy2);

  const double vw = static_cast<double>(view_alloc.width);
  const double vh = static_cast<double>(view_alloc.height);
  const double vx_d = static_cast<double>(vx);
  const double vy_d = static_cast<double>(vy);

  struct CornerSpec {
    double wx;
    double wy;
    double sx;
    double sy;
    double arc_cx;
    double arc_cy;
    double a1;
    double a2;
  };
  const CornerSpec corners[4] = {
      {vx_d, vy_d, 16.0, 16.0, vx_d + r, vy_d + r, G_PI, -G_PI_2},
      {vx_d + vw - r, vy_d, 65.0, 16.0, vx_d + vw - r, vy_d + r, -G_PI_2, 0.0},
      {vx_d, vy_d + vh - r, 16.0, 65.0, vx_d + r, vy_d + vh - r, G_PI_2, G_PI},
      {vx_d + vw - r, vy_d + vh - r, 65.0, 65.0, vx_d + vw - r, vy_d + vh - r,
       0.0, G_PI_2},
  };

  for (int i = 0; i < 4; i++) {
    const CornerSpec &c = corners[i];
    if (cx2 <= c.wx || cx1 >= c.wx + r || cy2 <= c.wy || cy1 >= c.wy + r) {
      continue;
    }
    cairo_save(cr);
    cairo_new_path(cr);
    cairo_rectangle(cr, c.wx, c.wy, r, r);
    cairo_new_sub_path(cr);
    cairo_move_to(cr, c.arc_cx, c.arc_cy);
    cairo_arc(cr, c.arc_cx, c.arc_cy, r, c.a1, c.a2);
    cairo_close_path(cr);
    cairo_set_fill_rule(cr, CAIRO_FILL_RULE_EVEN_ODD);
    cairo_clip(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_SOURCE);
    cairo_set_source_surface(cr, state->corner_shadow_atlas, c.wx - c.sx,
                             c.wy - c.sy);
    cairo_paint(cr);
    cairo_restore(cr);
  }
}

static gboolean on_sub_window_draw_after(GtkWidget *widget, cairo_t *cr,
                                         gpointer user_data) {
  draw_sub_window_corner_shadows(
      widget, cr, static_cast<SubWindowDrawState *>(user_data));
  return FALSE;
}

static gboolean window_draw_cb(GtkWidget *widget, cairo_t *cr,
                               gpointer user_data) {
  auto *state = static_cast<SubWindowDrawState *>(user_data);
  if (state != nullptr && state->full_draws_remaining <= 0 &&
      state->view != nullptr && gtk_widget_get_mapped(state->view)) {
    gint vx = 0, vy = 0;
    if (gtk_widget_translate_coordinates(state->view, widget, 0, 0, &vx, &vy)) {
      GtkAllocation view_alloc;
      gtk_widget_get_allocation(state->view, &view_alloc);
      double x1 = 0, y1 = 0, x2 = 0, y2 = 0;
      cairo_clip_extents(cr, &x1, &y1, &x2, &y2);
      if (x1 >= vx && y1 >= vy && x2 <= vx + view_alloc.width &&
          y2 <= vy + view_alloc.height) {
        GtkWidget *child = gtk_bin_get_child(GTK_BIN(widget));
        if (child != nullptr) {
          gtk_container_propagate_draw(GTK_CONTAINER(widget), child, cr);
        }
        draw_sub_window_corner_shadows(widget, cr, state);
        return TRUE;
      }
    }
  }

  if (state != nullptr && state->full_draws_remaining > 0) {
    state->full_draws_remaining--;
  }

  cairo_save(cr);
  cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
  cairo_paint(cr);
  cairo_restore(cr);
  return FALSE;
}

}  // namespace

namespace libadwaitter {

void ApplyWindowShadowMargin(GtkWindow* window, gint margin) {
  apply_window_shadow_margin(window, margin);
}

void RegisterWindowBridge(FlPluginRegistrar* registrar, FlView* view,
                          GtkWindow* window) {
  FlBinaryMessenger* messenger = fl_plugin_registrar_get_messenger(registrar);
  libadwaitter::AttachWaylandWindowIcon(window);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* window_channel = fl_method_channel_new(
      messenger, kWindowChannelName, FL_METHOD_CODEC(codec));
  gint main_view_id = static_cast<gint>(fl_view_get_id(view));
  auto* bridge_state = g_new0(WindowBridgeState, 1);
  bridge_state->channel = window_channel;
  FlEngine* engine = view != nullptr ? fl_view_get_engine(view) : nullptr;
  bridge_state->engine = engine != nullptr ? FL_ENGINE(g_object_ref(engine))
                                           : nullptr;
  bridge_state->main_view_id = main_view_id;
  g_weak_ref_init(&bridge_state->window_ref, window);
  g_object_set_data_full(G_OBJECT(window), "libadwaitter-window-bridge",
                         bridge_state, window_bridge_state_free);
  fl_method_channel_set_method_call_handler(
      window_channel, window_method_call_handler, bridge_state, nullptr);
  g_signal_connect_object(window, "notify::is-active",
                          G_CALLBACK(on_window_active_changed), window_channel,
                          static_cast<GConnectFlags>(0));
  g_signal_connect_object(window, "window-state-event",
                          G_CALLBACK(on_window_state_changed), window_channel,
                          static_cast<GConnectFlags>(0));
  if (g_windows_by_view_id == nullptr) {
    g_windows_by_view_id = g_hash_table_new(g_direct_hash, g_direct_equal);
  }
  g_hash_table_insert(g_windows_by_view_id, GINT_TO_POINTER(0), window);
  g_hash_table_insert(g_windows_by_view_id, GINT_TO_POINTER(main_view_id),
                      window);
  g_object_set_data(G_OBJECT(window), "libadwaitter-view-id",
                    GINT_TO_POINTER(0));
  g_object_set_data(G_OBJECT(window), "libadwaitter-fl-view", view);
  gtk_widget_add_events(GTK_WIDGET(window),
                        GDK_ENTER_NOTIFY_MASK | GDK_BUTTON_RELEASE_MASK);
  g_signal_connect(view, "button-press-event",
                   G_CALLBACK(on_capture_pointer_event), window);
  g_signal_connect(view, "motion-notify-event",
                   G_CALLBACK(on_capture_pointer_event), window);
  attach_touchpad_pinch(window, GTK_WIDGET(view), window_channel);
  g_signal_connect_object(window, "enter-notify-event",
                          G_CALLBACK(on_window_post_drag_event), window_channel,
                          static_cast<GConnectFlags>(0));
  g_signal_connect_object(window, "button-release-event",
                          G_CALLBACK(on_window_post_drag_event), window_channel,
                          static_cast<GConnectFlags>(0));
}

}  // namespace libadwaitter
