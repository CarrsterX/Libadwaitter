#ifndef LIBADWAITTER_LINUX_SRC_PTY_PTY_BRIDGE_H_
#define LIBADWAITTER_LINUX_SRC_PTY_PTY_BRIDGE_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

namespace libadwaitter {

void RegisterPtyBridge(FlPluginRegistrar* registrar, GtkWindow* window);
void UnregisterPtyBridge();

}  // namespace libadwaitter

#endif  // LIBADWAITTER_LINUX_SRC_PTY_PTY_BRIDGE_H_
