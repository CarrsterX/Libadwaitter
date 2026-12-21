#ifndef LIBADWAITTER_ICONS_ICONS_BRIDGE_H_
#define LIBADWAITTER_ICONS_ICONS_BRIDGE_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

namespace libadwaitter {

/// Registers the `libadwaitter/icons` method channel for resolving native GTK
/// icon-theme icons and file MIME icons to PNG bytes.
void RegisterIconsBridge(FlPluginRegistrar* registrar, GtkWindow* window);

}  // namespace libadwaitter

#endif  // LIBADWAITTER_ICONS_ICONS_BRIDGE_H_
