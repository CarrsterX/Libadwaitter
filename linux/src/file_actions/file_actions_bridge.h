#ifndef LIBADWAITTER_FILE_ACTIONS_FILE_ACTIONS_BRIDGE_H_
#define LIBADWAITTER_FILE_ACTIONS_FILE_ACTIONS_BRIDGE_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

namespace libadwaitter {

void RegisterFileActionsBridge(FlPluginRegistrar* registrar, GtkWindow* window);

}  // namespace libadwaitter

#endif  // LIBADWAITTER_FILE_ACTIONS_FILE_ACTIONS_BRIDGE_H_
