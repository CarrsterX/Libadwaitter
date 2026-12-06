#ifndef LIBADWAITTER_LINUX_WINDOW_WAYLAND_ICON_H_
#define LIBADWAITTER_LINUX_WINDOW_WAYLAND_ICON_H_

#include <gtk/gtk.h>

namespace libadwaitter {

// Connects map/icon-change signals on |window| (idempotently) so its Wayland
// xdg_toplevel icon is kept in sync with GTK's window/default icon.
void AttachWaylandWindowIcon(GtkWindow* window);

// Immediately applies the current window/default icon to |window|'s Wayland
// xdg_toplevel via the xdg_toplevel_icon_v1 protocol, if supported.
void ApplyWaylandWindowIcon(GtkWindow* window);

}  // namespace libadwaitter

#endif  // LIBADWAITTER_LINUX_WINDOW_WAYLAND_ICON_H_
