#include "window/window_bridge.h"
#include "tray/tray_bridge.h"
#include "window/wayland_icon.h"

#include <cstring>

namespace {

const char* kWindowChannelName = "libadwaitter/window";

static GHashTable *g_windows_by_view_id = nullptr;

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

static void draw_sub_window_corner_shadows(GtkWidget *widget, cairo_t *cr,
                                           SubWindowDrawState *state);

static void (*g_orig_gtk_window_realize)(GtkWidget *widget) = nullptr;

static void libadwaitter_gtk_window_realize(GtkWidget *widget) {
  if (GTK_IS_WINDOW(widget) && !GTK_IS_DIALOG(widget)) {
    GtkWindow *win = GTK_WINDOW(widget);
    if (gtk_window_get_window_type(win) == GTK_WINDOW_TOPLEVEL &&
        gtk_window_get_type_hint(win) == GDK_WINDOW_TYPE_HINT_NORMAL) {
      libadwaitter::AttachWaylandWindowIcon(win);
    }
    if (gtk_window_get_window_type(win) == GTK_WINDOW_TOPLEVEL &&
        gtk_window_get_type_hint(win) == GDK_WINDOW_TYPE_HINT_NORMAL &&
        !gtk_window_get_decorated(win) &&
        gtk_window_get_titlebar(win) == nullptr) {
      GdkScreen *screen = gtk_window_get_screen(win);
      if (screen != nullptr) {
        GdkVisual *visual = gdk_screen_get_rgba_visual(screen);
        if (visual != nullptr && gdk_screen_is_composited(screen)) {
          gtk_widget_set_app_paintable(widget, TRUE);
          gtk_widget_set_visual(widget, visual);
        }
      }
      GtkStyleContext *ctx = gtk_widget_get_style_context(widget);
      if (ctx != nullptr) {
        gtk_style_context_add_class(ctx, "libadwaitter-csd");
      }
      GtkWidget *empty_titlebar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
      gtk_widget_set_size_request(empty_titlebar, 0, 0);
      gtk_style_context_add_class(
          gtk_widget_get_style_context(empty_titlebar),
          "libadwaitter-empty-titlebar");
      gtk_window_set_titlebar(win, empty_titlebar);
      gtk_window_set_decorated(win, TRUE);
    }
  }
  if (g_orig_gtk_window_realize != nullptr) {
    g_orig_gtk_window_realize(widget);
  }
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

static void on_sub_window_destroyed(GtkWidget *widget, gpointer user_data) {
  if (g_windows_by_view_id != nullptr) {
    g_hash_table_remove(g_windows_by_view_id, user_data);
  }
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

static gboolean is_gdk_window_tiled(GtkWindow *window) {
  GdkWindow *gdk_win = gtk_widget_get_window(GTK_WIDGET(window));
  if (gdk_win == nullptr)
    return FALSE;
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
  if (channel == nullptr || event == nullptr)
    return FALSE;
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
    // Compositor grabs (Wayland/X11 move, resize, or DnD) transiently unset
    // is-active; keep the window visually focused just like native
    // GTK4/Libadwaita windows.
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
  g_signal_connect(view, "event", G_CALLBACK(on_touchpad_pinch_event),
                   channel);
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
  if (window == nullptr || event == nullptr)
    return FALSE;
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
  if (view_widget == nullptr)
    return;
  GdkWindow *view_gdk_win = gtk_widget_get_window(view_widget);
  if (view_gdk_win == nullptr)
    return;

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

static GtkWindow *resolve_verified_toplevel_window(int64_t handle) {
  if (handle == 0) {
    return nullptr;
  }
  gpointer target = reinterpret_cast<gpointer>(static_cast<intptr_t>(handle));
  GtkWindow *found = nullptr;
  GList *toplevels = gtk_window_list_toplevels();
  for (GList *l = toplevels; l != nullptr; l = l->next) {
    if (l->data == target && GTK_IS_WINDOW(l->data)) {
      found = GTK_WINDOW(l->data);
      break;
    }
  }
  g_list_free(toplevels);
  return found;
}

static FlView *find_verified_fl_view(GtkWidget *root, int64_t handle) {
  if (root == nullptr || handle == 0) {
    return nullptr;
  }
  gpointer target = reinterpret_cast<gpointer>(static_cast<intptr_t>(handle));
  if (static_cast<gpointer>(root) == target && FL_IS_VIEW(root)) {
    return FL_VIEW(root);
  }
  if (!GTK_IS_CONTAINER(root)) {
    return nullptr;
  }
  FlView *found = nullptr;
  GList *children = gtk_container_get_children(GTK_CONTAINER(root));
  for (GList *l = children; l != nullptr && found == nullptr; l = l->next) {
    found = find_verified_fl_view(GTK_WIDGET(l->data), handle);
  }
  g_list_free(children);
  return found;
}

struct WindowBridgeState {
  FlMethodChannel *channel = nullptr;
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
  g_clear_object(&state->channel);
  g_free(state);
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
  GtkWindow *window = resolve_target_window(default_window, call_args);
  const gchar *method = fl_method_call_get_name(method_call);

  if (window == nullptr && strcmp(method, "attachSubWindow") != 0 &&
      strcmp(method, "attachPopupWindow") != 0) {
    fl_method_call_respond_error(method_call, "NO_WINDOW",
                                 "Target window is no longer available.",
                                 nullptr, nullptr);
    return;
  }

  if (strcmp(method, "attachSubWindow") == 0) {
    if (call_args != nullptr &&
        fl_value_get_type(call_args) == FL_VALUE_TYPE_MAP) {
      FlValue *win_val = fl_value_lookup_string(call_args, "windowHandle");
      FlValue *view_val = fl_value_lookup_string(call_args, "viewHandle");
      FlValue *id_val = fl_value_lookup_string(call_args, "viewId");
      if (win_val != nullptr &&
          fl_value_get_type(win_val) == FL_VALUE_TYPE_INT &&
          view_val != nullptr &&
          fl_value_get_type(view_val) == FL_VALUE_TYPE_INT &&
          id_val != nullptr &&
          fl_value_get_type(id_val) == FL_VALUE_TYPE_INT) {
        GtkWindow *sub_win =
            resolve_verified_toplevel_window(fl_value_get_int(win_val));
        FlView *sub_view =
            find_verified_fl_view(GTK_WIDGET(sub_win), fl_value_get_int(view_val));
        gint view_id = static_cast<gint>(fl_value_get_int(id_val));
        if (sub_win == nullptr || sub_view == nullptr) {
          fl_method_call_respond_error(method_call, "INVALID_HANDLE",
                                       "Unverified sub-window or view handle.",
                                       nullptr, nullptr);
          return;
        }
        if (g_windows_by_view_id == nullptr) {
          g_windows_by_view_id =
              g_hash_table_new(g_direct_hash, g_direct_equal);
        }
        g_hash_table_insert(g_windows_by_view_id, GINT_TO_POINTER(view_id),
                            sub_win);
        FlValue *parent_val = fl_value_lookup_string(call_args, "parentViewId");
        if (parent_val != nullptr &&
            fl_value_get_type(parent_val) == FL_VALUE_TYPE_INT) {
          gint parent_view_id = static_cast<gint>(fl_value_get_int(parent_val));
          GtkWindow *parent_win = GTK_WINDOW(g_hash_table_lookup(
              g_windows_by_view_id, GINT_TO_POINTER(parent_view_id)));
          if (parent_win != nullptr && parent_win != sub_win) {
            gtk_window_set_transient_for(sub_win, parent_win);
          }
        }
        const gchar *initial_pos = "centerOnParent";
        FlValue *pos_mode_val =
            fl_value_lookup_string(call_args, "initialPosition");
        if (pos_mode_val != nullptr &&
            fl_value_get_type(pos_mode_val) == FL_VALUE_TYPE_STRING) {
          initial_pos = fl_value_get_string(pos_mode_val);
        }
        if (strcmp(initial_pos, "centerOnScreen") == 0) {
          gtk_window_set_position(sub_win, GTK_WIN_POS_CENTER);
        } else if (strcmp(initial_pos, "systemDefault") == 0) {
          gtk_window_set_position(sub_win, GTK_WIN_POS_NONE);
        } else if (strcmp(initial_pos, "custom") == 0) {
          FlValue *x_val = fl_value_lookup_string(call_args, "positionX");
          FlValue *y_val = fl_value_lookup_string(call_args, "positionY");
          if (x_val != nullptr && y_val != nullptr) {
            auto to_int = [](FlValue *v) -> gint {
              if (fl_value_get_type(v) == FL_VALUE_TYPE_FLOAT) {
                return static_cast<gint>(fl_value_get_float(v));
              }
              if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) {
                return static_cast<gint>(fl_value_get_int(v));
              }
              return 0;
            };
            gtk_window_move(sub_win, to_int(x_val), to_int(y_val));
          }
        } else {
          gtk_window_set_position(sub_win, GTK_WIN_POS_CENTER_ON_PARENT);
        }
        g_object_set_data(G_OBJECT(sub_win), "libadwaitter-view-id",
                          GINT_TO_POINTER(view_id));
        g_object_set_data(G_OBJECT(sub_win), "libadwaitter-fl-view", sub_view);
        GtkStyleContext *sub_ctx =
            gtk_widget_get_style_context(GTK_WIDGET(sub_win));
        if (sub_ctx != nullptr) {
          gtk_style_context_add_class(sub_ctx, "libadwaitter-csd");
        }
        const gboolean already_attached =
            GPOINTER_TO_INT(g_object_get_data(
                G_OBJECT(sub_win), "libadwaitter-subwindow-attached")) != 0;
        if (!already_attached) {
          g_object_set_data(G_OBJECT(sub_win),
                            "libadwaitter-subwindow-attached",
                            GINT_TO_POINTER(1));
          g_signal_connect(sub_win, "destroy",
                           G_CALLBACK(on_sub_window_destroyed),
                           GINT_TO_POINTER(view_id));
          auto *draw_state = g_new0(SubWindowDrawState, 1);
          draw_state->view = GTK_WIDGET(sub_view);
          draw_state->full_draws_remaining = 3;
          g_object_set_data_full(G_OBJECT(sub_win), "libadwaitter-draw-state",
                                 draw_state, destroy_sub_window_draw_state);
          g_signal_connect(sub_win, "draw", G_CALLBACK(window_draw_cb),
                           draw_state);
          g_signal_connect_after(sub_win, "draw",
                                 G_CALLBACK(on_sub_window_draw_after),
                                 draw_state);
          g_signal_connect(sub_win, "size-allocate",
                           G_CALLBACK(on_sub_window_size_allocate), draw_state);
          g_signal_connect(sub_win, "window-state-event",
                           G_CALLBACK(on_sub_window_state_invalidate),
                           draw_state);
          g_signal_connect(sub_win, "notify::is-active",
                           G_CALLBACK(on_sub_window_active_invalidate),
                           draw_state);
          g_signal_connect(sub_win, "style-updated",
                           G_CALLBACK(on_sub_window_style_invalidate),
                           draw_state);
          g_signal_connect(sub_win, "notify::is-active",
                           G_CALLBACK(on_window_active_changed), channel);
          g_signal_connect(sub_win, "window-state-event",
                           G_CALLBACK(on_window_state_changed), channel);
          gtk_widget_add_events(
              GTK_WIDGET(sub_win),
              GDK_ENTER_NOTIFY_MASK | GDK_BUTTON_RELEASE_MASK);
          g_signal_connect(sub_view, "button-press-event",
                           G_CALLBACK(on_capture_pointer_event), sub_win);
          g_signal_connect(sub_view, "motion-notify-event",
                           G_CALLBACK(on_capture_pointer_event), sub_win);
          attach_touchpad_pinch(sub_win, GTK_WIDGET(sub_view), channel);
          g_signal_connect(sub_win, "enter-notify-event",
                           G_CALLBACK(on_window_post_drag_event), channel);
          g_signal_connect(sub_win, "button-release-event",
                           G_CALLBACK(on_window_post_drag_event), channel);
        }
        gtk_widget_grab_focus(GTK_WIDGET(sub_view));
        gtk_window_present_with_time(sub_win, gtk_get_current_event_time());
        on_window_active_changed(G_OBJECT(sub_win), nullptr, channel);
      }
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  } else if (strcmp(method, "startDragging") == 0) {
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
    FlValue *args = fl_method_call_get_args(method_call);
    const gchar *edge_str = "bottomRight";
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue *val = fl_value_lookup_string(args, "edge");
      if (val != nullptr && fl_value_get_type(val) == FL_VALUE_TYPE_STRING) {
        edge_str = fl_value_get_string(val);
      }
    } else if (args != nullptr &&
               fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
      edge_str = fl_value_get_string(args);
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
    gboolean fullscreen = FALSE;
    FlValue *args = fl_method_call_get_args(method_call);
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue *val = fl_value_lookup_string(args, "fullscreen");
      if (val != nullptr && fl_value_get_type(val) == FL_VALUE_TYPE_BOOL) {
        fullscreen = fl_value_get_bool(val);
      }
    }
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
    gint margin = 0;
    FlValue *args = fl_method_call_get_args(method_call);
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue *val = fl_value_lookup_string(args, "margin");
      if (val != nullptr && fl_value_get_type(val) == FL_VALUE_TYPE_INT) {
        margin = static_cast<gint>(fl_value_get_int(val));
      }
    }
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
  } else if (strcmp(method, "getWindowHandles") == 0) {
    FlView *view_widget =
        FL_VIEW(g_object_get_data(G_OBJECT(window), "libadwaitter-fl-view"));
    gint view_id = GPOINTER_TO_INT(
        g_object_get_data(G_OBJECT(window), "libadwaitter-view-id"));
    g_autoptr(FlValue) map = fl_value_new_map();
    fl_value_set_string_take(
        map, "windowHandle",
        fl_value_new_int(reinterpret_cast<int64_t>(window)));
    fl_value_set_string_take(
        map, "viewHandle",
        fl_value_new_int(reinterpret_cast<int64_t>(view_widget)));
    fl_value_set_string_take(map, "viewId", fl_value_new_int(view_id));
    fl_method_call_respond_success(method_call, map, nullptr);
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
  } else if (strcmp(method, "attachPopupWindow") == 0) {
    if (call_args != nullptr &&
        fl_value_get_type(call_args) == FL_VALUE_TYPE_MAP) {
      FlValue *win_val = fl_value_lookup_string(call_args, "windowHandle");
      if (win_val != nullptr &&
          fl_value_get_type(win_val) == FL_VALUE_TYPE_INT) {
        GtkWindow *popup_win =
            resolve_verified_toplevel_window(fl_value_get_int(win_val));
        if (popup_win != nullptr) {
          FlValue *accept_focus_val =
              fl_value_lookup_string(call_args, "acceptFocus");
          if (accept_focus_val != nullptr &&
              fl_value_get_type(accept_focus_val) == FL_VALUE_TYPE_BOOL &&
              !fl_value_get_bool(accept_focus_val)) {
            gtk_window_set_accept_focus(popup_win, FALSE);
            gtk_window_set_focus_on_map(popup_win, FALSE);
            gtk_widget_set_can_focus(GTK_WIDGET(popup_win), FALSE);
            GdkWindow *gdk_win = gtk_widget_get_window(GTK_WIDGET(popup_win));
            if (gdk_win != nullptr) {
              gdk_window_set_pass_through(gdk_win, TRUE);
            }
          }
          if (GPOINTER_TO_INT(g_object_get_data(
                  G_OBJECT(popup_win), "libadwaitter-popup-attached")) == 0) {
            g_object_set_data(G_OBJECT(popup_win), "libadwaitter-popup-attached",
                              GINT_TO_POINTER(1));
            g_signal_connect(popup_win, "draw", G_CALLBACK(window_draw_cb),
                             nullptr);
          }
        }
      }
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  } else {
    fl_method_call_respond_not_implemented(method_call, nullptr);
  }
}


static void apply_window_shadow_margin(GtkWindow *window, gint margin) {
  if (window == nullptr)
    return;
  // Windows styled with `libadwaitter-csd` let GTK3 manage native decoration
  // shadow extents automatically (avoiding 60 Hz Wayland geometry loops).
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

// Cairo draw callback ensuring true alpha transparency (preventing opaque
// corner artifacts) while skipping per-frame CPU CSD box-shadow re-blurring on
// 60 FPS Flutter frame commits.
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
  if (g_orig_gtk_window_realize == nullptr) {
    GtkWidgetClass *win_widget_class =
        GTK_WIDGET_CLASS(g_type_class_ref(GTK_TYPE_WINDOW));
    if (win_widget_class != nullptr &&
        win_widget_class->realize != libadwaitter_gtk_window_realize) {
      g_orig_gtk_window_realize = win_widget_class->realize;
      win_widget_class->realize = libadwaitter_gtk_window_realize;
    }
  }
  FlBinaryMessenger* messenger = fl_plugin_registrar_get_messenger(registrar);
  libadwaitter::AttachWaylandWindowIcon(window);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* window_channel = fl_method_channel_new(
      messenger, kWindowChannelName, FL_METHOD_CODEC(codec));
  gint main_view_id = static_cast<gint>(fl_view_get_id(view));
  auto* bridge_state = g_new0(WindowBridgeState, 1);
  bridge_state->channel = window_channel;
  bridge_state->main_view_id = main_view_id;
  g_weak_ref_init(&bridge_state->window_ref, window);
  g_object_set_data_full(G_OBJECT(window), "libadwaitter-window-bridge",
                         bridge_state, window_bridge_state_free);
  fl_method_channel_set_method_call_handler(
      window_channel, window_method_call_handler, bridge_state, nullptr);
  g_signal_connect(window, "notify::is-active",
                   G_CALLBACK(on_window_active_changed), window_channel);
  g_signal_connect(window, "window-state-event",
                   G_CALLBACK(on_window_state_changed), window_channel);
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
  g_signal_connect(window, "enter-notify-event",
                   G_CALLBACK(on_window_post_drag_event), window_channel);
  g_signal_connect(window, "button-release-event",
                   G_CALLBACK(on_window_post_drag_event), window_channel);
}

}  // namespace libadwaitter
