#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char **dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

struct WindowDrawState {
  GtkWidget *view;
  GtkWidget *root_overlay;
  gint last_width;
  gint last_height;
  gint full_draws_remaining;
};

static void invalidate_window_decoration(WindowDrawState *state) {
  if (state != nullptr) {
    state->full_draws_remaining = 3;
  }
}

static gboolean on_window_state_event(GtkWidget *widget,
                                      GdkEventWindowState *event,
                                      gpointer user_data) {
  invalidate_window_decoration(static_cast<WindowDrawState *>(user_data));
  return FALSE;
}

static void on_window_active_changed(GObject *object, GParamSpec *pspec,
                                     gpointer user_data) {
  invalidate_window_decoration(static_cast<WindowDrawState *>(user_data));
}

static void on_window_style_updated(GtkWidget *widget, gpointer user_data) {
  invalidate_window_decoration(static_cast<WindowDrawState *>(user_data));
}

static void on_window_size_allocate(GtkWidget *widget,
                                    GtkAllocation *allocation,
                                    gpointer user_data) {
  auto *state = static_cast<WindowDrawState *>(user_data);
  if (state != nullptr && (allocation->width != state->last_width ||
                           allocation->height != state->last_height)) {
    state->last_width = allocation->width;
    state->last_height = allocation->height;
    state->full_draws_remaining = 3;
  }
}

static gboolean window_draw_cb(GtkWidget *widget, cairo_t *cr,
                               gpointer user_data) {
  auto *state = static_cast<WindowDrawState *>(user_data);

  // Fast path for 60 FPS Flutter frame commits: when the dirty region lies
  // strictly inside FlView's bounds and the CSD decoration shadow has already
  // been rendered, skip re-clearing the Cairo backing store and skip GTK3's
  // per-frame CPU Gaussian blur of `decoration { box-shadow }`.
  if (state != nullptr && state->full_draws_remaining <= 0 &&
      state->view != nullptr && gtk_widget_get_mapped(state->view)) {
    gboolean has_extra_overlays = FALSE;
    if (state->root_overlay != nullptr) {
      GList *children =
          gtk_container_get_children(GTK_CONTAINER(state->root_overlay));
      has_extra_overlays = (children != nullptr && children->next != nullptr);
      g_list_free(children);
    }
    if (!has_extra_overlays) {
      gint vx = 0, vy = 0;
      if (gtk_widget_translate_coordinates(state->view, widget, 0, 0, &vx,
                                           &vy)) {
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
          return TRUE;
        }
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

static void first_frame_cb(MyApplication *self, FlView *view) {
  GtkWidget *toplevel = gtk_widget_get_toplevel(GTK_WIDGET(view));
  gtk_widget_show(toplevel);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication *application) {
  g_setenv("GTK_USE_PORTAL", "1", FALSE);
  g_setenv("GTK_CSD", "1", FALSE);
  MyApplication *self = MY_APPLICATION(application);

  // Set Wayland xdg_toplevel app_id / prgname so compositors match .desktop &
  // icon
  g_set_prgname(APPLICATION_ID);
  g_set_application_name("Adwaitter Demo");

  GtkWindow *window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  // Match adwaita-1-demo default-width/default-height (1000x720) and Libadwaita
  // minimum window dimensions (360x294). GTK3's native CSD decoration margin
  // automatically handles the outer shadow extents on Wayland and X11.
  gtk_window_set_default_size(window, 1000, 720);

  GdkGeometry min_geometry = {};
  min_geometry.min_width = 360;
  min_geometry.min_height = 294;
  gtk_window_set_geometry_hints(window, nullptr, &min_geometry,
                                GDK_HINT_MIN_SIZE);

  // Configure RGBA visual for alpha transparency and rounded corners
  GdkScreen *screen = gtk_window_get_screen(window);
  GdkVisual *visual = gdk_screen_get_rgba_visual(screen);
  if (visual != nullptr && gdk_screen_is_composited(screen)) {
    gtk_widget_set_app_paintable(GTK_WIDGET(window), TRUE);
    gtk_widget_set_visual(GTK_WIDGET(window), visual);
  }

  // Track CSD decoration draw state so 60 FPS Flutter frame commits don't
  // re-run Cairo clearing + CPU box-shadow Gaussian blur on every frame.
  auto *draw_state = g_new0(WindowDrawState, 1);
  draw_state->full_draws_remaining = 3;
  g_object_set_data_full(G_OBJECT(window), "libadwaitter-draw-state",
                         draw_state, g_free);
  g_signal_connect(window, "draw", G_CALLBACK(window_draw_cb), draw_state);
  g_signal_connect(window, "size-allocate", G_CALLBACK(on_window_size_allocate),
                   draw_state);
  g_signal_connect(window, "window-state-event",
                   G_CALLBACK(on_window_state_event), draw_state);
  g_signal_connect(window, "notify::is-active",
                   G_CALLBACK(on_window_active_changed), draw_state);
  g_signal_connect(window, "style-updated", G_CALLBACK(on_window_style_updated),
                   draw_state);

  GtkStyleContext *win_ctx = gtk_widget_get_style_context(GTK_WIDGET(window));
  gtk_style_context_add_class(win_ctx, "libadwaitter-csd");

  GtkCssProvider *css_provider = gtk_css_provider_new();
  gtk_css_provider_load_from_data(
      css_provider,
      "window.libadwaitter-csd,"
      "window.libadwaitter-csd.background,"
      "window.libadwaitter-csd.background:backdrop,"
      "window.libadwaitter-csd.csd,"
      "window.libadwaitter-csd.csd:backdrop {"
      "  background-color: transparent;"
      "  background-image: none;"
      "  background: none;"
      "  border: none;"
      "  outline: none;"
      "  box-shadow: none;"
      "  border-radius: 15px;"
      "}"
      "window.libadwaitter-csd .libadwaitter-empty-titlebar,"
      "window.libadwaitter-csd .titlebar.libadwaitter-empty-titlebar,"
      "window.libadwaitter-csd .titlebar.libadwaitter-empty-titlebar:backdrop {"
      "  min-height: 0;"
      "  min-width: 0;"
      "  padding: 0;"
      "  margin: 0;"
      "  border: none;"
      "  background: none;"
      "  background-color: transparent;"
      "  background-image: none;"
      "  box-shadow: none;"
      "}"
      "window.libadwaitter-csd decoration,"
      "window.libadwaitter-csd.csd decoration {"
      "  border-radius: 15px;"
      "  background-color: transparent;"
      "  border: none;"
      "  outline: none;"
      "  box-shadow: 0 2px 8px 1px rgba(0, 0, 0, 0.34);"
      "  margin: 24px;"
      "}"
      "window.libadwaitter-csd:backdrop decoration,"
      "window.libadwaitter-csd.csd:backdrop decoration {"
      "  box-shadow: 0 1px 5px 0 rgba(0, 0, 0, 0.18);"
      "}"
      "window.libadwaitter-csd.maximized,"
      "window.libadwaitter-csd.tiled,"
      "window.libadwaitter-csd.fullscreen {"
      "  border-radius: 0;"
      "}"
      "window.libadwaitter-csd.maximized decoration,"
      "window.libadwaitter-csd.tiled decoration,"
      "window.libadwaitter-csd.fullscreen decoration,"
      "window.libadwaitter-csd.csd.maximized decoration,"
      "window.libadwaitter-csd.csd.tiled decoration,"
      "window.libadwaitter-csd.csd.fullscreen decoration {"
      "  border-radius: 0;"
      "  box-shadow: none;"
      "  margin: 0;"
      "}",
      -1, nullptr);
  gtk_style_context_add_provider_for_screen(screen,
                                            GTK_STYLE_PROVIDER(css_provider),
                                            GTK_STYLE_PROVIDER_PRIORITY_USER);
  g_object_unref(css_provider);

  // Enable native GTK3 CSD with a 0px titlebar so Flutter draws AdwHeaderBar
  // while GTK3 manages native shadow extents and Wayland/KWin CSD negotiation.
  GtkWidget *empty_titlebar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
  gtk_widget_set_size_request(empty_titlebar, 0, 0);
  gtk_style_context_add_class(
      gtk_widget_get_style_context(empty_titlebar),
      "libadwaitter-empty-titlebar");
  gtk_window_set_titlebar(window, empty_titlebar);
  gtk_window_set_decorated(window, TRUE);

  gtk_window_set_title(window, "Adwaitter Demo");

  g_autofree gchar *exe_path = g_file_read_link("/proc/self/exe", nullptr);
  if (exe_path != nullptr) {
    g_autofree gchar *exe_dir = g_path_get_dirname(exe_path);
    g_autofree gchar *icon_path =
        g_build_filename(exe_dir, "data", "adwaitter_demo.png", nullptr);
    if (g_file_test(icon_path, G_FILE_TEST_EXISTS)) {
      gtk_window_set_icon_from_file(window, icon_path, nullptr);
      g_object_set_data_full(G_OBJECT(window), "libadwaitter-app-icon-path",
                             g_strdup(icon_path), g_free);
    }
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView *view = fl_view_new(project);
  // Configure FlView background as fully transparent (alpha = 0.0)
  GdkRGBA background_color = {0.0, 0.0, 0.0, 0.0};
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  GtkWidget *root_overlay = gtk_overlay_new();
  gtk_container_add(GTK_CONTAINER(root_overlay), GTK_WIDGET(view));
  gtk_widget_show(root_overlay);
  gtk_container_add(GTK_CONTAINER(window), root_overlay);
  g_object_set_data(G_OBJECT(window), "libadwaitter-root-overlay",
                    root_overlay);
  draw_state->view = GTK_WIDGET(view);
  draw_state->root_overlay = root_overlay;

  // Show the window when Flutter renders.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  // Registers LibadwaitterPlugin and all native Linux bridges automatically.
  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication *application,
                                                  gchar ***arguments,
                                                  int *exit_status) {
  MyApplication *self = MY_APPLICATION(application);
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication *application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication *application) {
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject *object) {
  MyApplication *self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_init(MyApplication *self) {}

static void my_application_class_init(MyApplicationClass *klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

MyApplication *my_application_new() {
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
