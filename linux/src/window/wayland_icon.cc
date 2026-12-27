#include "window/wayland_icon.h"

#include <gdk/gdk.h>

#if defined(HAVE_WAYLAND_CLIENT) && defined(GDK_WINDOWING_WAYLAND)

#include <dlfcn.h>
#include <fcntl.h>
#include <gdk/gdkwayland.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>

#include <algorithm>
#include <cstdint>
#include <cstring>
#include <vector>

namespace libadwaitter {
namespace {

constexpr char kHookedDataKey[] = "libadwaitter-wayland-icon-hooked";
constexpr char kAppIconPathDataKey[] = "libadwaitter-app-icon-path";

// Minimal wl_interface definitions for xdg_toplevel_icon_v1 (version 1) so
// building does not require wayland-protocols >= 1.38 or wayland-scanner.
const struct wl_interface kXdgToplevelInterface = {
    "xdg_toplevel", 1, 0, nullptr, 0, nullptr,
};

extern const struct wl_interface kXdgToplevelIconV1Interface;

const struct wl_interface* kXdgToplevelIconV1Types[] = {
    nullptr,
    &kXdgToplevelIconV1Interface,
    &kXdgToplevelInterface,
    &kXdgToplevelIconV1Interface,
    &wl_buffer_interface,
    nullptr,
};

const struct wl_message kXdgToplevelIconManagerV1Requests[] = {
    {"destroy", "", kXdgToplevelIconV1Types + 0},
    {"create_icon", "n", kXdgToplevelIconV1Types + 1},
    {"set_icon", "o?o", kXdgToplevelIconV1Types + 2},
};

const struct wl_message kXdgToplevelIconManagerV1Events[] = {
    {"icon_size", "i", kXdgToplevelIconV1Types + 0},
    {"done", "", kXdgToplevelIconV1Types + 0},
};

const struct wl_interface kXdgToplevelIconManagerV1Interface = {
    "xdg_toplevel_icon_manager_v1",
    1,
    3,
    kXdgToplevelIconManagerV1Requests,
    2,
    kXdgToplevelIconManagerV1Events,
};

const struct wl_message kXdgToplevelIconV1Requests[] = {
    {"destroy", "", kXdgToplevelIconV1Types + 0},
    {"set_name", "s", kXdgToplevelIconV1Types + 0},
    {"add_buffer", "oi", kXdgToplevelIconV1Types + 4},
};

const struct wl_interface kXdgToplevelIconV1Interface = {
    "xdg_toplevel_icon_v1",
    1,
    3,
    kXdgToplevelIconV1Requests,
    0,
    nullptr,
};

struct xdg_toplevel_icon_manager_v1;
struct xdg_toplevel_icon_v1;
struct xdg_toplevel;

using GetXdgToplevelFn = struct xdg_toplevel* (*)(GdkWindow*);

GetXdgToplevelFn ResolveGetXdgToplevel() {
  static GetXdgToplevelFn fn = reinterpret_cast<GetXdgToplevelFn>(
      dlsym(RTLD_DEFAULT, "gdk_wayland_window_get_xdg_toplevel"));
  return fn;
}

struct RegistryState {
  struct wl_shm* shm = nullptr;
  struct xdg_toplevel_icon_manager_v1* icon_manager = nullptr;
  std::vector<int32_t> preferred_sizes;
};

void OnRegistryGlobal(void* data, struct wl_registry* registry, uint32_t name,
                      const char* interface, uint32_t version) {
  auto* state = static_cast<RegistryState*>(data);
  if (std::strcmp(interface, wl_shm_interface.name) == 0) {
    if (state->shm == nullptr) {
      state->shm = static_cast<struct wl_shm*>(
          wl_registry_bind(registry, name, &wl_shm_interface, 1));
    }
  } else if (std::strcmp(interface, kXdgToplevelIconManagerV1Interface.name) ==
             0) {
    if (state->icon_manager == nullptr) {
      state->icon_manager = static_cast<struct xdg_toplevel_icon_manager_v1*>(
          wl_registry_bind(registry, name, &kXdgToplevelIconManagerV1Interface,
                           1));
    }
  }
}

void OnRegistryGlobalRemove(void* data, struct wl_registry* registry,
                            uint32_t name) {}

const struct wl_registry_listener kRegistryListener = {
    OnRegistryGlobal,
    OnRegistryGlobalRemove,
};

void OnIconManagerSize(void* data, struct xdg_toplevel_icon_manager_v1* manager,
                       int32_t size) {
  auto* state = static_cast<RegistryState*>(data);
  if (size >= 16 && size <= 512) {
    if (std::find(state->preferred_sizes.begin(), state->preferred_sizes.end(),
                  size) == state->preferred_sizes.end()) {
      state->preferred_sizes.push_back(size);
    }
  }
}

void OnIconManagerDone(void* data,
                       struct xdg_toplevel_icon_manager_v1* manager) {}

struct IconManagerListener {
  void (*icon_size)(void* data, struct xdg_toplevel_icon_manager_v1* manager,
                    int32_t size);
  void (*done)(void* data, struct xdg_toplevel_icon_manager_v1* manager);
};

const IconManagerListener kIconManagerListener = {
    OnIconManagerSize,
    OnIconManagerDone,
};

GdkPixbuf* PickLargestPixbuf(GList* list) {
  GdkPixbuf* best = nullptr;
  int64_t best_area = -1;
  for (GList* l = list; l != nullptr; l = l->next) {
    if (GDK_IS_PIXBUF(l->data)) {
      auto* pb = GDK_PIXBUF(l->data);
      const int64_t area = static_cast<int64_t>(gdk_pixbuf_get_width(pb)) *
                           static_cast<int64_t>(gdk_pixbuf_get_height(pb));
      if (area > best_area) {
        best_area = area;
        best = pb;
      }
    }
  }
  return best != nullptr ? GDK_PIXBUF(g_object_ref(best)) : nullptr;
}

GdkPixbuf* ResolveWindowPixbuf(GtkWindow* window) {
  GdkPixbuf* icon = gtk_window_get_icon(window);
  if (icon != nullptr) {
    return GDK_PIXBUF(g_object_ref(icon));
  }
  GList* win_list = gtk_window_get_icon_list(window);
  if (win_list != nullptr) {
    GdkPixbuf* best = PickLargestPixbuf(win_list);
    g_list_free(win_list);
    if (best != nullptr) {
      return best;
    }
  }
  GList* default_list = gtk_window_get_default_icon_list();
  if (default_list != nullptr) {
    GdkPixbuf* best = PickLargestPixbuf(default_list);
    g_list_free(default_list);
    if (best != nullptr) {
      return best;
    }
  }
  const auto* path = static_cast<const gchar*>(
      g_object_get_data(G_OBJECT(window), kAppIconPathDataKey));
  if (path != nullptr && g_file_test(path, G_FILE_TEST_EXISTS)) {
    return gdk_pixbuf_new_from_file(path, nullptr);
  }
  return nullptr;
}

const gchar* ResolveWindowIconName(GtkWindow* window) {
  const gchar* name = gtk_window_get_icon_name(window);
  if (name != nullptr && name[0] != '\0') {
    return name;
  }
  const gchar* default_name = gtk_window_get_default_icon_name();
  if (default_name != nullptr && default_name[0] != '\0') {
    return default_name;
  }
  return nullptr;
}

int CreateAnonymousShmFile(size_t size) {
  int fd = -1;
#if defined(__linux__)
  fd = memfd_create("libadwaitter-icon", MFD_CLOEXEC);
#endif
  if (fd < 0) {
    const gchar* runtime_dir = g_get_user_runtime_dir();
    g_autofree gchar* tmpl =
        g_build_filename(runtime_dir, "libadwaitter-icon-XXXXXX", nullptr);
    fd = g_mkstemp_full(tmpl, O_RDWR | O_CLOEXEC, 0600);
    if (fd >= 0) {
      unlink(tmpl);
    }
  }
  if (fd < 0) {
    return -1;
  }
  if (ftruncate(fd, static_cast<off_t>(size)) < 0) {
    close(fd);
    return -1;
  }
  return fd;
}

GdkPixbuf* ScaleToSquare(GdkPixbuf* src, int size) {
  int w = gdk_pixbuf_get_width(src);
  int h = gdk_pixbuf_get_height(src);
  if (w <= 0 || h <= 0) {
    return nullptr;
  }
  if (w == h) {
    return gdk_pixbuf_scale_simple(src, size, size, GDK_INTERP_BILINEAR);
  }
  double scale = static_cast<double>(size) / static_cast<double>(std::max(w, h));
  int scaled_w = std::max(1, static_cast<int>(w * scale + 0.5));
  int scaled_h = std::max(1, static_cast<int>(h * scale + 0.5));
  GdkPixbuf* scaled =
      gdk_pixbuf_scale_simple(src, scaled_w, scaled_h, GDK_INTERP_BILINEAR);
  if (scaled == nullptr) {
    return nullptr;
  }
  GdkPixbuf* canvas = gdk_pixbuf_new(GDK_COLORSPACE_RGB, TRUE, 8, size, size);
  if (canvas == nullptr) {
    g_object_unref(scaled);
    return nullptr;
  }
  gdk_pixbuf_fill(canvas, 0x00000000);
  int offset_x = (size - scaled_w) / 2;
  int offset_y = (size - scaled_h) / 2;
  gdk_pixbuf_composite(scaled, canvas, offset_x, offset_y, scaled_w, scaled_h,
                       offset_x, offset_y, 1.0, 1.0, GDK_INTERP_NEAREST, 255);
  g_object_unref(scaled);
  return canvas;
}

struct wl_buffer* CreateShmBufferFromPixbuf(struct wl_shm* shm,
                                            GdkPixbuf* pixbuf, int size) {
  GdkPixbuf* square = ScaleToSquare(pixbuf, size);
  if (square == nullptr) {
    return nullptr;
  }

  const size_t stride = static_cast<size_t>(size) * 4;
  const size_t byte_size = stride * static_cast<size_t>(size);
  int fd = CreateAnonymousShmFile(byte_size);
  if (fd < 0) {
    g_object_unref(square);
    return nullptr;
  }

  void* map =
      mmap(nullptr, byte_size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
  if (map == MAP_FAILED) {
    close(fd);
    g_object_unref(square);
    return nullptr;
  }

  const guchar* src_pixels = gdk_pixbuf_get_pixels(square);
  const int src_stride = gdk_pixbuf_get_rowstride(square);
  const int n_channels = gdk_pixbuf_get_n_channels(square);
  const gboolean has_alpha = gdk_pixbuf_get_has_alpha(square);
  auto* dst = static_cast<uint32_t*>(map);

  for (int y = 0; y < size; y++) {
    const guchar* row = src_pixels + y * src_stride;
    uint32_t* dst_row = dst + y * size;
    for (int x = 0; x < size; x++) {
      const guchar* p = row + x * n_channels;
      uint32_t r = p[0];
      uint32_t g = p[1];
      uint32_t b = p[2];
      uint32_t a = has_alpha ? p[3] : 255U;
      uint32_t pr = (r * a + 127U) / 255U;
      uint32_t pg = (g * a + 127U) / 255U;
      uint32_t pb = (b * a + 127U) / 255U;
      dst_row[x] = (a << 24) | (pr << 16) | (pg << 8) | pb;
    }
  }

  munmap(map, byte_size);
  g_object_unref(square);

  struct wl_shm_pool* pool =
      wl_shm_create_pool(shm, fd, static_cast<int32_t>(byte_size));
  close(fd);
  if (pool == nullptr) {
    return nullptr;
  }

  struct wl_buffer* buffer = wl_shm_pool_create_buffer(
      pool, 0, size, size, static_cast<int32_t>(stride),
      WL_SHM_FORMAT_ARGB8888);
  wl_shm_pool_destroy(pool);
  return buffer;
}

void OnWindowMapAfter(GtkWidget* widget, gpointer user_data) {
  if (GTK_IS_WINDOW(widget)) {
    ApplyWaylandWindowIcon(GTK_WINDOW(widget));
  }
}

void OnWindowIconNotify(GObject* object, GParamSpec* pspec,
                        gpointer user_data) {
  if (GTK_IS_WINDOW(object)) {
    ApplyWaylandWindowIcon(GTK_WINDOW(object));
  }
}

}  // namespace

void AttachWaylandWindowIcon(GtkWindow* window) {
  if (window == nullptr) {
    return;
  }
  if (g_object_get_data(G_OBJECT(window), kHookedDataKey) != nullptr) {
    if (gtk_widget_get_mapped(GTK_WIDGET(window))) {
      ApplyWaylandWindowIcon(window);
    }
    return;
  }
  g_object_set_data(G_OBJECT(window), kHookedDataKey, GINT_TO_POINTER(1));
  g_signal_connect_after(window, "map", G_CALLBACK(OnWindowMapAfter), nullptr);
  g_signal_connect(window, "notify::icon", G_CALLBACK(OnWindowIconNotify),
                   nullptr);
  g_signal_connect(window, "notify::icon-name", G_CALLBACK(OnWindowIconNotify),
                   nullptr);

  if (gtk_widget_get_mapped(GTK_WIDGET(window))) {
    ApplyWaylandWindowIcon(window);
  }
}

void ApplyWaylandWindowIcon(GtkWindow* window) {
  if (window == nullptr || !gtk_widget_get_mapped(GTK_WIDGET(window))) {
    return;
  }
  GdkWindow* gdk_win = gtk_widget_get_window(GTK_WIDGET(window));
  if (gdk_win == nullptr || !GDK_IS_WAYLAND_WINDOW(gdk_win)) {
    return;
  }
  GdkDisplay* gdk_display = gtk_widget_get_display(GTK_WIDGET(window));
  if (gdk_display == nullptr || !GDK_IS_WAYLAND_DISPLAY(gdk_display)) {
    return;
  }

  GetXdgToplevelFn get_xdg_toplevel = ResolveGetXdgToplevel();
  if (get_xdg_toplevel == nullptr) {
    return;
  }
  struct xdg_toplevel* toplevel = get_xdg_toplevel(gdk_win);
  struct wl_surface* wl_surface = gdk_wayland_window_get_wl_surface(gdk_win);
  struct wl_display* wl_display =
      gdk_wayland_display_get_wl_display(gdk_display);
  if (toplevel == nullptr || wl_surface == nullptr || wl_display == nullptr) {
    return;
  }

  GdkPixbuf* pixbuf = ResolveWindowPixbuf(window);
  const gchar* icon_name = ResolveWindowIconName(window);
  if (pixbuf == nullptr && icon_name == nullptr) {
    return;
  }

  struct wl_event_queue* queue = wl_display_create_queue(wl_display);
  if (queue == nullptr) {
    if (pixbuf != nullptr) {
      g_object_unref(pixbuf);
    }
    return;
  }

  auto* display_wrapper =
      static_cast<struct wl_display*>(wl_proxy_create_wrapper(wl_display));
  if (display_wrapper == nullptr) {
    wl_event_queue_destroy(queue);
    if (pixbuf != nullptr) {
      g_object_unref(pixbuf);
    }
    return;
  }
  wl_proxy_set_queue(reinterpret_cast<struct wl_proxy*>(display_wrapper),
                     queue);

  RegistryState state;
  struct wl_registry* registry = wl_display_get_registry(display_wrapper);
  if (registry != nullptr) {
    wl_registry_add_listener(registry, &kRegistryListener, &state);
    wl_display_roundtrip_queue(wl_display, queue);
  }

  std::vector<struct wl_buffer*> buffers;
  struct xdg_toplevel_icon_v1* icon = nullptr;

  if (state.shm != nullptr && state.icon_manager != nullptr) {
    wl_proxy_add_listener(reinterpret_cast<struct wl_proxy*>(state.icon_manager),
                          reinterpret_cast<void (**)(void)>(
                              const_cast<IconManagerListener*>(
                                  &kIconManagerListener)),
                          &state);
    wl_display_roundtrip_queue(wl_display, queue);

    if (state.preferred_sizes.empty()) {
      state.preferred_sizes = {32, 64, 128};
    }

    icon = reinterpret_cast<struct xdg_toplevel_icon_v1*>(
        wl_proxy_marshal_constructor(
            reinterpret_cast<struct wl_proxy*>(state.icon_manager),
            1 /* create_icon */, &kXdgToplevelIconV1Interface, nullptr));

    if (icon != nullptr) {
      if (icon_name != nullptr) {
        wl_proxy_marshal(reinterpret_cast<struct wl_proxy*>(icon),
                         1 /* set_name */, icon_name);
      }
      if (pixbuf != nullptr) {
        for (int32_t size : state.preferred_sizes) {
          struct wl_buffer* buffer =
              CreateShmBufferFromPixbuf(state.shm, pixbuf, size);
          if (buffer != nullptr) {
            wl_proxy_marshal(reinterpret_cast<struct wl_proxy*>(icon),
                             2 /* add_buffer */, buffer, 1);
            buffers.push_back(buffer);
          }
        }
      }

      if (icon_name != nullptr || !buffers.empty()) {
        wl_proxy_marshal(reinterpret_cast<struct wl_proxy*>(state.icon_manager),
                         2 /* set_icon */, toplevel, icon);
      }

      // Per xdg_toplevel_icon_v1 spec, destroy the icon before its wl_buffers.
      wl_proxy_marshal(reinterpret_cast<struct wl_proxy*>(icon),
                       0 /* destroy */);
      wl_proxy_destroy(reinterpret_cast<struct wl_proxy*>(icon));
    }
  }

  for (struct wl_buffer* buffer : buffers) {
    wl_buffer_destroy(buffer);
  }
  if (state.icon_manager != nullptr) {
    wl_proxy_marshal(reinterpret_cast<struct wl_proxy*>(state.icon_manager),
                     0 /* destroy */);
    wl_proxy_destroy(reinterpret_cast<struct wl_proxy*>(state.icon_manager));
  }
  if (state.shm != nullptr) {
    wl_shm_destroy(state.shm);
  }
  if (registry != nullptr) {
    wl_registry_destroy(registry);
  }
  wl_proxy_wrapper_destroy(display_wrapper);
  wl_display_flush(wl_display);
  wl_event_queue_destroy(queue);

  if (pixbuf != nullptr) {
    g_object_unref(pixbuf);
  }
}

}  // namespace libadwaitter

#else

namespace libadwaitter {

void AttachWaylandWindowIcon(GtkWindow* window) {}
void ApplyWaylandWindowIcon(GtkWindow* window) {}

}  // namespace libadwaitter

#endif
