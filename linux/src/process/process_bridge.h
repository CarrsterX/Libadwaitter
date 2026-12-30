#ifndef LIBADWAITTER_PROCESS_PROCESS_BRIDGE_H_
#define LIBADWAITTER_PROCESS_PROCESS_BRIDGE_H_

#include <flutter_linux/flutter_linux.h>

#include <string>
#include <vector>

namespace libadwaitter {

void HandleStartCommand(FlMethodCall* method_call, FlValue* args);
void HandleCancelProcess(FlMethodCall* method_call, FlValue* args);
void StartStreamingProcess(FlMethodCall* method_call,
                           const std::vector<std::string>& argv,
                           const gchar* working_dir,
                           bool detached,
                           bool is_pkexec);
void ShutdownProcessRunner();

}  // namespace libadwaitter

#endif  // LIBADWAITTER_PROCESS_PROCESS_BRIDGE_H_
