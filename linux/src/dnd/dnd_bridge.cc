#include "dnd/dnd_bridge.h"

#include <cairo.h>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

namespace {

const char* kDndChannelName = "libadwaitter/dnd";

static FlMethodChannel *g_dnd_channel = nullptr;
static FlView *g_dnd_view = nullptr;
static FlView *g_last_press_view = nullptr;
static GdkEvent *g_last_press_event = nullptr;
static gboolean g_dnd_active = FALSE;
static std::vector<std::string> g_outgoing_files;
static std::string g_outgoing_text;
static GWeakRef g_dnd_app_ref;
static gboolean g_dnd_app_ref_inited = FALSE;
static gulong g_dnd_app_window_added_id = 0;

static void ClearLastPressEvent() {
  if (g_last_press_event != nullptr) {
    gdk_event_free(g_last_press_event);
    g_last_press_event = nullptr;
  }
  g_last_press_view = nullptr;
}

static gboolean on_view_button_press(GtkWidget *widget, GdkEventButton *event,
                                     gpointer user_data) {
  if (FL_IS_VIEW(widget) && event != nullptr) {
    ClearLastPressEvent();
    g_last_press_view = FL_VIEW(widget);
    g_last_press_event = gdk_event_copy(reinterpret_cast<GdkEvent *>(event));
  }
  return FALSE;
}

static void on_view_destroy(GtkWidget *widget, gpointer user_data) {
  if (GTK_WIDGET(g_last_press_view) == widget) {
    ClearLastPressEvent();
  }
  if (GTK_WIDGET(g_dnd_view) == widget) {
    g_dnd_view = nullptr;
  }
}

static const GtkTargetEntry kDropTargets[] = {
    {const_cast<gchar *>("text/uri-list"), 0, 1},
    {const_cast<gchar *>("text/plain;charset=utf-8"), 0, 2},
    {const_cast<gchar *>("UTF8_STRING"), 0, 2},
    {const_cast<gchar *>("text/plain"), 0, 2},
};

static gboolean on_view_drag_motion(GtkWidget *widget, GdkDragContext *context,
                                    gint x, gint y, guint time,
                                    gpointer user_data) {
  if (g_dnd_channel != nullptr) {
    const char *event_type = g_dnd_active ? "update" : "enter";
    g_dnd_active = TRUE;
    g_autoptr(FlValue) map = fl_value_new_map();
    fl_value_set_string_take(map, "type", fl_value_new_string(event_type));
    fl_value_set_string_take(map, "x", fl_value_new_float(static_cast<double>(x)));
    fl_value_set_string_take(map, "y", fl_value_new_float(static_cast<double>(y)));
    fl_method_channel_invoke_method(g_dnd_channel, "onDropEvent", map, nullptr,
                                    nullptr, nullptr);
  }
  gdk_drag_status(context, GDK_ACTION_MOVE, time);
  return TRUE;
}

static void on_view_drag_leave(GtkWidget *widget, GdkDragContext *context,
                               guint time, gpointer user_data) {
  g_dnd_active = FALSE;
  if (g_dnd_channel == nullptr)
    return;
  g_autoptr(FlValue) map = fl_value_new_map();
  fl_value_set_string_take(map, "type", fl_value_new_string("leave"));
  fl_method_channel_invoke_method(g_dnd_channel, "onDropEvent", map, nullptr,
                                  nullptr, nullptr);
}

static void on_view_drag_data_received(GtkWidget *widget,
                                       GdkDragContext *context, gint x, gint y,
                                       GtkSelectionData *selection_data,
                                       guint info, guint time,
                                       gpointer user_data) {
  g_dnd_active = FALSE;
  gboolean success = FALSE;
  if (g_dnd_channel != nullptr && selection_data != nullptr &&
      gtk_selection_data_get_length(selection_data) > 0) {
    g_autoptr(FlValue) map = fl_value_new_map();
    fl_value_set_string_take(map, "type", fl_value_new_string("drop"));
    fl_value_set_string_take(map, "x", fl_value_new_float(static_cast<double>(x)));
    fl_value_set_string_take(map, "y", fl_value_new_float(static_cast<double>(y)));

    gchar **uris = gtk_selection_data_get_uris(selection_data);
    if (uris != nullptr) {
      FlValue *files = fl_value_new_list();
      for (gchar **u = uris; *u != nullptr; ++u) {
        g_autofree gchar *path = g_filename_from_uri(*u, nullptr, nullptr);
        if (path != nullptr) {
          fl_value_append_take(files, fl_value_new_string(path));
        } else {
          fl_value_append_take(files, fl_value_new_string(*u));
        }
      }
      fl_value_set_string_take(map, "files", files);
      g_strfreev(uris);
      success = TRUE;
    } else {
      g_autofree guchar *raw_text = gtk_selection_data_get_text(selection_data);
      if (raw_text != nullptr && raw_text[0] != '\0') {
        fl_value_set_string_take(
            map, "text",
            fl_value_new_string(reinterpret_cast<const gchar *>(raw_text)));
        success = TRUE;
      }
    }

    if (success) {
      fl_method_channel_invoke_method(g_dnd_channel, "onDropEvent", map,
                                      nullptr, nullptr, nullptr);
    }
  }
  gtk_drag_finish(context, success, FALSE, time);
}

static void on_view_drag_data_get(GtkWidget *widget, GdkDragContext *context,
                                  GtkSelectionData *selection_data, guint info,
                                  guint time, gpointer user_data) {
  if (info == 1 && !g_outgoing_files.empty()) {
    std::vector<gchar *> uri_ptrs;
    uri_ptrs.reserve(g_outgoing_files.size() + 1);
    for (const auto &path : g_outgoing_files) {
      gchar *uri = nullptr;
      if (g_str_has_prefix(path.c_str(), "file://")) {
        uri = g_strdup(path.c_str());
      } else {
        uri = g_filename_to_uri(path.c_str(), nullptr, nullptr);
      }
      if (uri != nullptr) {
        uri_ptrs.push_back(uri);
      }
    }
    uri_ptrs.push_back(nullptr);
    if (uri_ptrs.size() > 1) {
      gtk_selection_data_set_uris(selection_data, uri_ptrs.data());
    }
    for (gchar *u : uri_ptrs) {
      g_free(u);
    }
  } else if (info == 2 && !g_outgoing_text.empty()) {
    gtk_selection_data_set_text(selection_data, g_outgoing_text.c_str(),
                                static_cast<gint>(g_outgoing_text.size()));
  }
}

static void SetDndDragFlagOnToplevels(bool active, bool notify_after_clear) {
  GList *toplevels = gtk_window_list_toplevels();
  for (GList *l = toplevels; l != nullptr; l = l->next) {
    GtkWidget *w = GTK_WIDGET(l->data);
    if (w == nullptr) continue;
    g_object_set_data(G_OBJECT(w), "libadwaitter-dnd-drag",
                      GINT_TO_POINTER(active ? 1 : 0));
    if (!active && notify_after_clear) {
      g_object_notify(G_OBJECT(w), "is-active");
    }
  }
  g_list_free(toplevels);
}

static void on_view_drag_end(GtkWidget *widget, GdkDragContext *context,
                             gpointer user_data) {
  g_dnd_active = FALSE;
  g_outgoing_files.clear();
  g_outgoing_text.clear();
  ClearLastPressEvent();
  SetDndDragFlagOnToplevels(false, true);
}

static FlView *FindFlViewInWidget(GtkWidget *widget) {
  if (widget == nullptr) return nullptr;
  if (FL_IS_VIEW(widget)) return FL_VIEW(widget);
  if (GTK_IS_CONTAINER(widget)) {
    FlView *found = nullptr;
    GList *children = gtk_container_get_children(GTK_CONTAINER(widget));
    for (GList *l = children; l != nullptr && found == nullptr; l = l->next) {
      found = FindFlViewInWidget(GTK_WIDGET(l->data));
    }
    g_list_free(children);
    return found;
  }
  return nullptr;
}

static void AttachDndToView(FlView *view) {
  if (view == nullptr) return;
  if (GPOINTER_TO_INT(
          g_object_get_data(G_OBJECT(view), "libadwaitter-dnd-attached")) !=
      0) {
    return;
  }
  g_object_set_data(G_OBJECT(view), "libadwaitter-dnd-attached",
                    GINT_TO_POINTER(1));
  gtk_drag_dest_set(
      GTK_WIDGET(view), GTK_DEST_DEFAULT_ALL, kDropTargets,
      G_N_ELEMENTS(kDropTargets),
      static_cast<GdkDragAction>(GDK_ACTION_MOVE | GDK_ACTION_COPY));
  g_signal_connect(view, "drag-motion", G_CALLBACK(on_view_drag_motion),
                   nullptr);
  g_signal_connect(view, "drag-leave", G_CALLBACK(on_view_drag_leave), nullptr);
  g_signal_connect(view, "drag-data-received",
                   G_CALLBACK(on_view_drag_data_received), nullptr);
  g_signal_connect(view, "drag-data-get", G_CALLBACK(on_view_drag_data_get),
                   nullptr);
  g_signal_connect(view, "drag-end", G_CALLBACK(on_view_drag_end), nullptr);
  g_signal_connect(view, "button-press-event",
                   G_CALLBACK(on_view_button_press), nullptr);
  g_signal_connect(view, "destroy", G_CALLBACK(on_view_destroy), nullptr);
}

static void EnsureDndAttachedToToplevels() {
  GList *toplevels = gtk_window_list_toplevels();
  for (GList *l = toplevels; l != nullptr; l = l->next) {
    FlView *view = FindFlViewInWidget(GTK_WIDGET(l->data));
    if (view != nullptr) {
      AttachDndToView(view);
    }
  }
  g_list_free(toplevels);
}

static FlView *ResolveActiveDragSourceView() {
  EnsureDndAttachedToToplevels();
  if (g_last_press_view != nullptr) {
    return g_last_press_view;
  }
  GList *toplevels = gtk_window_list_toplevels();
  FlView *active_view = nullptr;
  for (GList *l = toplevels; l != nullptr; l = l->next) {
    GtkWidget *w = GTK_WIDGET(l->data);
    if (GTK_IS_WINDOW(w) && gtk_window_is_active(GTK_WINDOW(w))) {
      active_view = FindFlViewInWidget(w);
      if (active_view != nullptr) break;
    }
  }
  g_list_free(toplevels);
  return active_view != nullptr ? active_view : g_dnd_view;
}

static void on_app_window_added(GtkApplication *app, GtkWindow *window,
                                gpointer user_data) {
  FlView *view = FindFlViewInWidget(GTK_WIDGET(window));
  if (view != nullptr) {
    AttachDndToView(view);
  }
}

static cairo_surface_t *CreateDragIconSurface(
    const std::vector<std::string> &files, const std::string &text) {
  GtkIconTheme *theme = gtk_icon_theme_get_default();
  if (theme == nullptr) {
    return nullptr;
  }

  const int icon_size = 48;
  GdkPixbuf *pixbuf = nullptr;

  if (!files.empty()) {
    g_autoptr(GFile) file = g_file_new_for_path(files[0].c_str());
    if (file != nullptr) {
      g_autoptr(GFileInfo) info = g_file_query_info(
          file, G_FILE_ATTRIBUTE_STANDARD_ICON, G_FILE_QUERY_INFO_NONE, nullptr,
          nullptr);
      if (info != nullptr) {
        GIcon *gicon = g_file_info_get_icon(info);
        if (gicon != nullptr) {
          g_autoptr(GtkIconInfo) icon_info = gtk_icon_theme_lookup_by_gicon(
              theme, gicon, icon_size, GTK_ICON_LOOKUP_FORCE_SIZE);
          if (icon_info != nullptr) {
            pixbuf = gtk_icon_info_load_icon(icon_info, nullptr);
          }
        }
      }
    }
  }

  if (pixbuf == nullptr) {
    const char *fallback_name = "edit-copy";
    if (!files.empty()) {
      fallback_name = g_file_test(files[0].c_str(), G_FILE_TEST_IS_DIR)
                          ? "folder"
                          : "text-x-generic";
    }
    pixbuf = gtk_icon_theme_load_icon(theme, fallback_name, icon_size,
                                      GTK_ICON_LOOKUP_FORCE_SIZE, nullptr);
  }

  if (pixbuf == nullptr) {
    return nullptr;
  }

  const int canvas_size = 64;
  cairo_surface_t *surface = cairo_image_surface_create(
      CAIRO_FORMAT_ARGB32, canvas_size, canvas_size);
  cairo_t *cr = cairo_create(surface);

  if (files.size() > 1) {
    gdk_cairo_set_source_pixbuf(cr, pixbuf, 10, 10);
    cairo_paint_with_alpha(cr, 0.45);
    gdk_cairo_set_source_pixbuf(cr, pixbuf, 4, 4);
    cairo_paint(cr);

    char count_buf[16];
    if (files.size() > 99) {
      std::snprintf(count_buf, sizeof(count_buf), "99+");
    } else {
      std::snprintf(count_buf, sizeof(count_buf), "%zu", files.size());
    }

    cairo_select_font_face(cr, "Sans", CAIRO_FONT_SLANT_NORMAL,
                           CAIRO_FONT_WEIGHT_BOLD);
    cairo_set_font_size(cr, 12.0);
    cairo_text_extents_t ext;
    cairo_text_extents(cr, count_buf, &ext);

    const double badge_h = 20.0;
    const double badge_w = std::fmax(badge_h, ext.width + 12.0);
    const double bx = canvas_size - badge_w - 2.0;
    const double by = canvas_size - badge_h - 2.0;
    const double r = badge_h / 2.0;

    cairo_new_sub_path(cr);
    cairo_arc(cr, bx + badge_w - r, by + r, r, -M_PI / 2.0, M_PI / 2.0);
    cairo_arc(cr, bx + r, by + r, r, M_PI / 2.0, 3.0 * M_PI / 2.0);
    cairo_close_path(cr);

    cairo_set_source_rgb(cr, 0.208, 0.518, 0.894);  // Adwaita #3584E4
    cairo_fill_preserve(cr);
    cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, 0.9);
    cairo_set_line_width(cr, 1.5);
    cairo_stroke(cr);

    cairo_set_source_rgb(cr, 1.0, 1.0, 1.0);
    cairo_move_to(cr, bx + (badge_w - ext.width) / 2.0 - ext.x_bearing,
                  by + (badge_h - ext.height) / 2.0 - ext.y_bearing);
    cairo_show_text(cr, count_buf);
  } else {
    gdk_cairo_set_source_pixbuf(cr, pixbuf, 8, 8);
    cairo_paint(cr);
  }

  cairo_surface_set_device_offset(surface, -16, -16);
  cairo_destroy(cr);
  g_object_unref(pixbuf);
  return surface;
}

struct ClipboardFilesPayload {
  std::vector<std::string> files;
  bool is_cut = false;
};

static gchar *PathToFileUri(const std::string &path) {
  if (g_str_has_prefix(path.c_str(), "file://")) {
    return g_strdup(path.c_str());
  }
  return g_filename_to_uri(path.c_str(), nullptr, nullptr);
}

static void on_clipboard_get(GtkClipboard *clipboard,
                             GtkSelectionData *selection_data, guint info,
                             gpointer user_data) {
  auto *payload = static_cast<ClipboardFilesPayload *>(user_data);
  if (payload == nullptr || payload->files.empty()) return;
  if (info == 0) {
    // x-special/gnome-copied-files
    std::string body = payload->is_cut ? "cut" : "copy";
    for (const auto &path : payload->files) {
      g_autofree gchar *uri = PathToFileUri(path);
      if (uri != nullptr) {
        body += "\n";
        body += uri;
      }
    }
    gtk_selection_data_set(
        selection_data,
        gdk_atom_intern("x-special/gnome-copied-files", FALSE), 8,
        reinterpret_cast<const guchar *>(body.data()),
        static_cast<gint>(body.size()));
  } else if (info == 1) {
    // text/uri-list
    std::string body;
    for (const auto &path : payload->files) {
      g_autofree gchar *uri = PathToFileUri(path);
      if (uri != nullptr) {
        body += uri;
        body += "\r\n";
      }
    }
    gtk_selection_data_set(selection_data,
                           gdk_atom_intern("text/uri-list", FALSE), 8,
                           reinterpret_cast<const guchar *>(body.data()),
                           static_cast<gint>(body.size()));
  } else {
    std::string body;
    for (size_t i = 0; i < payload->files.size(); ++i) {
      if (i > 0) body += "\n";
      body += payload->files[i];
    }
    gtk_selection_data_set_text(selection_data, body.c_str(),
                                static_cast<gint>(body.size()));
  }
}

static void on_clipboard_clear(GtkClipboard *clipboard, gpointer user_data) {
  delete static_cast<ClipboardFilesPayload *>(user_data);
}

static void RespondClipboardFiles(FlMethodCall *method_call,
                                  FlValue *files_list, gboolean is_cut) {
  g_autoptr(FlValue) result = fl_value_new_map();
  fl_value_set_string(result, "files", files_list);
  fl_value_set_string_take(result, "isCut", fl_value_new_bool(is_cut));
  fl_method_call_respond_success(method_call, result, nullptr);
}

static void on_clipboard_uris_received(GtkClipboard *clipboard, gchar **uris,
                                       gpointer user_data) {
  FlMethodCall *method_call = FL_METHOD_CALL(user_data);
  g_autoptr(FlValue) files_list = fl_value_new_list();
  if (uris != nullptr) {
    for (gint i = 0; uris[i] != nullptr; ++i) {
      g_autofree gchar *local = g_filename_from_uri(uris[i], nullptr, nullptr);
      if (local != nullptr) {
        fl_value_append_take(files_list, fl_value_new_string(local));
      }
    }
  }
  RespondClipboardFiles(method_call, files_list, FALSE);
  g_object_unref(method_call);
}

static void on_clipboard_gnome_received(GtkClipboard *clipboard,
                                        GtkSelectionData *sel,
                                        gpointer user_data) {
  FlMethodCall *method_call = FL_METHOD_CALL(user_data);
  if (sel != nullptr && gtk_selection_data_get_length(sel) > 0) {
    const guchar *data = gtk_selection_data_get_data(sel);
    const gint len = gtk_selection_data_get_length(sel);
    if (data != nullptr && len > 0) {
      g_autoptr(FlValue) files_list = fl_value_new_list();
      gboolean is_cut = FALSE;
      std::string raw(reinterpret_cast<const char *>(data),
                      static_cast<size_t>(len));
      gchar **lines = g_strsplit(raw.c_str(), "\n", -1);
      if (lines != nullptr) {
        if (lines[0] != nullptr) {
          g_strstrip(lines[0]);
          is_cut = (strcmp(lines[0], "cut") == 0);
        }
        for (gint i = 1; lines[i] != nullptr; ++i) {
          g_strstrip(lines[i]);
          if (lines[i][0] == '\0') continue;
          g_autofree gchar *local =
              g_filename_from_uri(lines[i], nullptr, nullptr);
          if (local != nullptr) {
            fl_value_append_take(files_list, fl_value_new_string(local));
          }
        }
        g_strfreev(lines);
      }
      RespondClipboardFiles(method_call, files_list, is_cut);
      g_object_unref(method_call);
      return;
    }
  }
  gtk_clipboard_request_uris(clipboard, on_clipboard_uris_received,
                             method_call);
}

static void RespondBool(FlMethodCall *method_call, gboolean value) {
  g_autoptr(FlValue) res = fl_value_new_bool(value);
  fl_method_call_respond_success(method_call, res, nullptr);
}

static void on_dnd_method_call(FlMethodChannel *channel,
                               FlMethodCall *method_call, gpointer user_data) {
  const gchar *method = fl_method_call_get_name(method_call);
  if (strcmp(method, "startDrag") == 0) {
    FlValue *args = fl_method_call_get_args(method_call);
    if (args == nullptr ||
        fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
      RespondBool(method_call, FALSE);
      return;
    }

    g_outgoing_files.clear();
    g_outgoing_text.clear();

    FlValue *files_val = fl_value_lookup_string(args, "files");
    if (files_val != nullptr &&
        fl_value_get_type(files_val) == FL_VALUE_TYPE_LIST) {
      size_t len = fl_value_get_length(files_val);
      for (size_t i = 0; i < len; ++i) {
        FlValue *item = fl_value_get_list_value(files_val, i);
        if (item != nullptr &&
            fl_value_get_type(item) == FL_VALUE_TYPE_STRING) {
          const gchar *s = fl_value_get_string(item);
          if (s != nullptr && s[0] != '\0') {
            g_outgoing_files.emplace_back(s);
          }
        }
      }
    }

    FlValue *text_val = fl_value_lookup_string(args, "text");
    if (text_val != nullptr &&
        fl_value_get_type(text_val) == FL_VALUE_TYPE_STRING) {
      const gchar *s = fl_value_get_string(text_val);
      if (s != nullptr && s[0] != '\0') {
        g_outgoing_text = s;
      }
    }

    if (g_outgoing_files.empty() && g_outgoing_text.empty()) {
      RespondBool(method_call, FALSE);
      return;
    }

    gint x = -1;
    gint y = -1;
    FlValue *x_val = fl_value_lookup_string(args, "x");
    FlValue *y_val = fl_value_lookup_string(args, "y");
    if (x_val != nullptr && fl_value_get_type(x_val) == FL_VALUE_TYPE_FLOAT) {
      x = static_cast<gint>(fl_value_get_float(x_val));
    }
    if (y_val != nullptr && fl_value_get_type(y_val) == FL_VALUE_TYPE_FLOAT) {
      y = static_cast<gint>(fl_value_get_float(y_val));
    }

    GtkTargetList *target_list = gtk_target_list_new(nullptr, 0);
    if (!g_outgoing_files.empty()) {
      gtk_target_list_add(target_list,
                          gdk_atom_intern_static_string("text/uri-list"), 0, 1);
    }
    if (!g_outgoing_text.empty()) {
      gtk_target_list_add(
          target_list,
          gdk_atom_intern_static_string("text/plain;charset=utf-8"), 0, 2);
      gtk_target_list_add(target_list,
                          gdk_atom_intern_static_string("UTF8_STRING"), 0, 2);
      gtk_target_list_add(target_list,
                          gdk_atom_intern_static_string("text/plain"), 0, 2);
    }

    FlView *source_view = ResolveActiveDragSourceView();
    if (source_view == nullptr) {
      gtk_target_list_unref(target_list);
      RespondBool(method_call, FALSE);
      return;
    }
    GdkEvent *drag_event =
        (g_last_press_view == source_view) ? g_last_press_event : nullptr;

    SetDndDragFlagOnToplevels(true, false);
    GdkDragContext *ctx = gtk_drag_begin_with_coordinates(
        GTK_WIDGET(source_view), target_list,
        static_cast<GdkDragAction>(GDK_ACTION_MOVE | GDK_ACTION_COPY), 1,
        drag_event, x, y);
    gtk_target_list_unref(target_list);

    if (ctx != nullptr) {
      cairo_surface_t *surface =
          CreateDragIconSurface(g_outgoing_files, g_outgoing_text);
      if (surface != nullptr) {
        gtk_drag_set_icon_surface(ctx, surface);
        cairo_surface_destroy(surface);
      } else {
        const char *icon_name = "edit-copy";
        if (g_outgoing_files.size() == 1 &&
            g_file_test(g_outgoing_files[0].c_str(), G_FILE_TEST_IS_DIR)) {
          icon_name = "folder";
        } else if (!g_outgoing_files.empty()) {
          icon_name = "text-x-generic";
        }
        gtk_drag_set_icon_name(ctx, icon_name, 0, 0);
      }
      RespondBool(method_call, TRUE);
    } else {
      SetDndDragFlagOnToplevels(false, true);
      g_outgoing_files.clear();
      g_outgoing_text.clear();
      RespondBool(method_call, FALSE);
    }
    return;
  }

  if (strcmp(method, "setClipboardFiles") == 0) {
    FlValue *args = fl_method_call_get_args(method_call);
    auto *payload = new ClipboardFilesPayload();
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue *files_val = fl_value_lookup_string(args, "files");
      if (files_val != nullptr &&
          fl_value_get_type(files_val) == FL_VALUE_TYPE_LIST) {
        size_t len = fl_value_get_length(files_val);
        for (size_t i = 0; i < len; ++i) {
          FlValue *item = fl_value_get_list_value(files_val, i);
          if (item != nullptr &&
              fl_value_get_type(item) == FL_VALUE_TYPE_STRING) {
            const gchar *s = fl_value_get_string(item);
            if (s != nullptr && s[0] != '\0') {
              payload->files.emplace_back(s);
            }
          }
        }
      }
      FlValue *cut_val = fl_value_lookup_string(args, "isCut");
      if (cut_val != nullptr &&
          fl_value_get_type(cut_val) == FL_VALUE_TYPE_BOOL) {
        payload->is_cut = fl_value_get_bool(cut_val);
      }
    }
    GtkClipboard *cb = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
    if (cb != nullptr && !payload->files.empty()) {
      static const GtkTargetEntry kClipboardTargets[] = {
          {const_cast<gchar *>("x-special/gnome-copied-files"), 0, 0},
          {const_cast<gchar *>("text/uri-list"), 0, 1},
          {const_cast<gchar *>("UTF8_STRING"), 0, 2},
      };
      if (gtk_clipboard_set_with_data(cb, kClipboardTargets,
                                      G_N_ELEMENTS(kClipboardTargets),
                                      on_clipboard_get, on_clipboard_clear,
                                      payload)) {
        RespondBool(method_call, TRUE);
      } else {
        delete payload;
        RespondBool(method_call, FALSE);
      }
    } else {
      delete payload;
      RespondBool(method_call, FALSE);
    }
    return;
  }

  if (strcmp(method, "getClipboardFiles") == 0) {
    GtkClipboard *cb = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
    if (cb == nullptr) {
      g_autoptr(FlValue) empty_list = fl_value_new_list();
      RespondClipboardFiles(method_call, empty_list, FALSE);
      return;
    }
    gtk_clipboard_request_contents(
        cb, gdk_atom_intern("x-special/gnome-copied-files", FALSE),
        on_clipboard_gnome_received, g_object_ref(method_call));
    return;
  }

  fl_method_call_respond_not_implemented(method_call, nullptr);
}

}  // namespace

namespace libadwaitter {

void RegisterDndBridge(FlPluginRegistrar* registrar, FlView* view) {
  if (g_dnd_channel != nullptr) {
    fl_method_channel_set_method_call_handler(g_dnd_channel, nullptr, nullptr,
                                              nullptr);
    g_clear_object(&g_dnd_channel);
  }
  FlBinaryMessenger* messenger = fl_plugin_registrar_get_messenger(registrar);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* dnd_channel = fl_method_channel_new(
      messenger, kDndChannelName, FL_METHOD_CODEC(codec));
  g_dnd_channel = dnd_channel;
  g_dnd_view = view;
  fl_method_channel_set_method_call_handler(dnd_channel, on_dnd_method_call,
                                            nullptr, nullptr);
  AttachDndToView(view);
  EnsureDndAttachedToToplevels();
  GtkWidget *toplevel = gtk_widget_get_toplevel(GTK_WIDGET(view));
  if (toplevel != nullptr && GTK_IS_WINDOW(toplevel)) {
    GtkApplication *app = gtk_window_get_application(GTK_WINDOW(toplevel));
    if (app != nullptr && g_dnd_app_window_added_id == 0) {
      if (!g_dnd_app_ref_inited) {
        g_weak_ref_init(&g_dnd_app_ref, app);
        g_dnd_app_ref_inited = TRUE;
      } else {
        g_weak_ref_set(&g_dnd_app_ref, app);
      }
      g_dnd_app_window_added_id = g_signal_connect(
          app, "window-added", G_CALLBACK(on_app_window_added), nullptr);
    }
  }
}

void UnregisterDndBridge() {
  if (g_dnd_app_ref_inited) {
    g_autoptr(GtkApplication) app =
        GTK_APPLICATION(g_weak_ref_get(&g_dnd_app_ref));
    if (app != nullptr && g_dnd_app_window_added_id != 0) {
      g_signal_handler_disconnect(app, g_dnd_app_window_added_id);
    }
    g_dnd_app_window_added_id = 0;
    g_weak_ref_clear(&g_dnd_app_ref);
    g_dnd_app_ref_inited = FALSE;
  }
  if (g_dnd_channel != nullptr) {
    fl_method_channel_set_method_call_handler(g_dnd_channel, nullptr, nullptr,
                                              nullptr);
    g_clear_object(&g_dnd_channel);
  }
  ClearLastPressEvent();
  g_dnd_view = nullptr;
  g_dnd_active = FALSE;
  g_outgoing_files.clear();
  g_outgoing_text.clear();
}

}  // namespace libadwaitter
