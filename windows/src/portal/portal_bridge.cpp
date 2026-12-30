#include "portal/portal_bridge.h"

#include <flutter/standard_method_codec.h>

#include <string>
#include <variant>

#include "common/portal_result.h"
#include "common/win32_utils.h"

namespace libadwaitter {

namespace {

constexpr char kPortalChannelName[] = "libadwaitter/portal";

void ExtractStringListArg(const flutter::EncodableValue* args,
                          const char* key,
                          std::vector<std::string>* out) {
  if (args == nullptr || key == nullptr || out == nullptr) {
    return;
  }
  const auto* map = std::get_if<flutter::EncodableMap>(args);
  if (map == nullptr) {
    return;
  }
  const auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) {
    return;
  }
  const auto* list = std::get_if<flutter::EncodableList>(&it->second);
  if (list == nullptr) {
    return;
  }
  for (const auto& item : *list) {
    if (const auto* value = std::get_if<std::string>(&item)) {
      if (!value->empty()) {
        out->push_back(*value);
      }
    }
  }
}

static HWND ResolveActiveOwnerHwnd(HWND fallback) {
  HWND active = ::GetActiveWindow();
  if (active != nullptr && ::IsWindow(active) && ::IsWindowVisible(active)) {
    HWND root = ::GetAncestor(active, GA_ROOT);
    return root != nullptr ? root : active;
  }
  return fallback;
}

}  // namespace

PortalBridge::PortalBridge(flutter::PluginRegistrarWindows* registrar)
    : registrar_(registrar),
      notifications_(std::make_unique<NotificationService>()),
      share_(std::make_unique<ShareService>()),
      emoji_(std::make_unique<EmojiBridge>()),
      elevation_(std::make_unique<ElevationService>()),
      system_portal_(std::make_shared<SystemPortalService>()) {
  if (registrar_ == nullptr) {
    return;
  }

  if (registrar_->GetView() != nullptr) {
    view_hwnd_ = registrar_->GetView()->GetNativeWindow();
  }

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      registrar_->messenger(), kPortalChannelName,
      &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });

  window_proc_id_ = registrar_->RegisterTopLevelWindowProcDelegate(
      [this](HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
        return HandleWindowProc(hwnd, message, wparam, lparam);
      });

  ResolveNotifyWindow();
}

PortalBridge::~PortalBridge() {
  if (alive_) {
    alive_->store(false);
  }
  if (registrar_ != nullptr && window_proc_id_ != -1) {
    registrar_->UnregisterTopLevelWindowProcDelegate(window_proc_id_);
    window_proc_id_ = -1;
  }
  if (emoji_) {
    emoji_->Cancel();
    emoji_.reset();
  }
  if (system_portal_) {
    system_portal_->ClearInhibits(top_level_hwnd_);
    system_portal_.reset();
  }
  elevation_.reset();
  share_.reset();
  notifications_.reset();
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }
}

void PortalBridge::ResolveNotifyWindow() {
  if (top_level_hwnd_ != nullptr && ::IsWindow(top_level_hwnd_)) {
    notifications_->SetNotifyWindow(top_level_hwnd_);
    if (elevation_) {
      elevation_->SetNotifyWindow(top_level_hwnd_);
    }
    return;
  }
  top_level_hwnd_ = GetTopLevelWindowForView(view_hwnd_);
  if (top_level_hwnd_ != nullptr && ::IsWindow(top_level_hwnd_)) {
    notifications_->SetNotifyWindow(top_level_hwnd_);
    if (elevation_) {
      elevation_->SetNotifyWindow(top_level_hwnd_);
    }
  }
}

void PortalBridge::DispatchPendingNotificationEvents(HWND hwnd) {
  if (!notifications_ || !channel_) {
    return;
  }
  const auto events = notifications_->TakePendingEvents();
  if (events.empty()) {
    return;
  }
  if (hwnd != nullptr && ::IsWindow(hwnd)) {
    if (::IsIconic(hwnd)) {
      ::ShowWindow(hwnd, SW_RESTORE);
    }
    ::SetForegroundWindow(hwnd);
  }
  for (const auto& ev : events) {
    flutter::EncodableMap args;
    args[flutter::EncodableValue("id")] =
        flutter::EncodableValue(ev.id.empty() ? "default" : ev.id);
    args[flutter::EncodableValue("actionId")] =
        flutter::EncodableValue(ev.action_id);
    args[flutter::EncodableValue("payload")] =
        flutter::EncodableValue(ev.payload);
    channel_->InvokeMethod("onNotificationAction",
                           std::make_unique<flutter::EncodableValue>(args));
  }
}

std::optional<LRESULT> PortalBridge::HandleWindowProc(HWND hwnd,
                                                      UINT message,
                                                      WPARAM wparam,
                                                      LPARAM lparam) {
  if (hwnd != nullptr && ::IsWindow(hwnd) && top_level_hwnd_ != hwnd) {
    top_level_hwnd_ = hwnd;
    if (notifications_) {
      notifications_->SetNotifyWindow(hwnd);
    }
    if (elevation_) {
      elevation_->SetNotifyWindow(hwnd);
    }
  }

  if (message == NotificationService::kNotificationActionMessage) {
    DispatchPendingNotificationEvents(hwnd);
    return 0;
  }

  if (message == ElevationService::kAdminTaskCompleteMessage && elevation_) {
    elevation_->DispatchCompletedTasks();
    return 0;
  }

  if (message == ElevationService::kProcessEventMessage && elevation_) {
    elevation_->DispatchProcessEvents(channel_.get());
    return 0;
  }

  if (message == WM_PARENTNOTIFY && emoji_) {
    const UINT child_event = LOWORD(wparam);
    if (child_event == WM_LBUTTONDOWN || child_event == WM_RBUTTONDOWN ||
        child_event == WM_MBUTTONDOWN) {
      emoji_->OnParentPointerDown();
    }
  }

  if (message == WM_DESTROY && hwnd == top_level_hwnd_) {
    if (system_portal_) {
      system_portal_->ClearInhibits(top_level_hwnd_);
    }
    top_level_hwnd_ = nullptr;
    if (notifications_) {
      notifications_->SetNotifyWindow(nullptr);
    }
    if (elevation_) {
      elevation_->SetNotifyWindow(nullptr);
    }
    if (share_) {
      share_->ResetWindowBinding();
    }
    if (emoji_) {
      emoji_->Cancel();
    }
  }

  return std::nullopt;
}

void PortalBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  ResolveNotifyWindow();
  const std::string& method = call.method_name();

  if (method == "requestNotificationPermission") {
    bool granted = false;
    std::string error;
    if (!notifications_->CheckNotificationPermission(&granted, &error)) {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &error)));
      return;
    }
    const flutter::EncodableValue val(granted);
    if (granted) {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("granted", &val)));
    } else {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("denied", &val, &error)));
    }
  } else if (method == "sendNotification") {
    NotificationRequest request;
    request.id = "default";
    TryGetStringArg(call.arguments(), "id", &request.id);
    if (request.id.empty()) {
      request.id = "default";
    }
    TryGetStringArg(call.arguments(), "title", &request.title);
    TryGetStringArg(call.arguments(), "body", &request.body);
    TryGetStringArg(call.arguments(), "iconName", &request.icon_name);
    TryGetStringArg(call.arguments(), "priority", &request.priority);
    TryGetStringArg(call.arguments(), "payload", &request.payload);

    if (const auto* map =
            std::get_if<flutter::EncodableMap>(call.arguments())) {
      const auto it = map->find(flutter::EncodableValue("actions"));
      if (it != map->end()) {
        if (const auto* list =
                std::get_if<flutter::EncodableList>(&it->second)) {
          for (const auto& item : *list) {
            std::string action_id;
            std::string label;
            if (TryGetStringArg(&item, "id", &action_id) &&
                TryGetStringArg(&item, "label", &label) &&
                !action_id.empty()) {
              request.actions.push_back(
                  NotificationActionSpec{action_id, label});
            }
          }
        }
      }
    }

    std::string error;
    if (notifications_->SendNotification(request, &error)) {
      result->Success(flutter::EncodableValue(BuildPortalResult("granted")));
    } else {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &error)));
    }
  } else if (method == "withdrawNotification") {
    std::string id = "default";
    TryGetStringArg(call.arguments(), "id", &id);
    if (id.empty()) {
      id = "default";
    }
    std::string error;
    if (notifications_->WithdrawNotification(id, &error)) {
      result->Success(flutter::EncodableValue(BuildPortalResult("granted")));
    } else {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &error)));
    }
  } else if (method == "share") {
    ShareRequest request;
    TryGetStringArg(call.arguments(), "title", &request.title);
    TryGetStringArg(call.arguments(), "subject", &request.subject);
    TryGetStringArg(call.arguments(), "text", &request.text);
    ExtractStringListArg(call.arguments(), "filePaths", &request.file_paths);

    std::string error;
    if (share_ && share_->Share(top_level_hwnd_, request, &error)) {
      result->Success(flutter::EncodableValue(BuildPortalResult("granted")));
    } else {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &error)));
    }
  } else if (method == "pickEmoji") {
    double x = 200.0;
    double y = 200.0;
    TryGetDoubleArg(call.arguments(), "x", &x);
    TryGetDoubleArg(call.arguments(), "y", &y);
    if (emoji_) {
      emoji_->PickEmoji(top_level_hwnd_, view_hwnd_, x, y, std::move(result));
    } else {
      const std::string err = "Emoji bridge unavailable.";
      result->Success(flutter::EncodableValue(
          BuildPortalResult("unsupported", nullptr, &err)));
    }
  } else if (method == "checkElevationSupport") {
    if (elevation_) {
      elevation_->CheckElevationSupport(std::move(result));
    } else {
      const std::string err = "Elevation service unavailable.";
      result->Success(flutter::EncodableValue(
          BuildPortalResult("unsupported", nullptr, &err)));
    }
  } else if (method == "requestAdminAuthorization") {
    bool allow_interaction = true;
    TryGetBoolArg(call.arguments(), "allowUserInteraction",
                  &allow_interaction);
    if (elevation_) {
      elevation_->RequestAdminAuthorization(top_level_hwnd_, allow_interaction,
                                            std::move(result));
    } else {
      const std::string err = "Elevation service unavailable.";
      result->Success(flutter::EncodableValue(
          BuildPortalResult("unsupported", nullptr, &err)));
    }
  } else if (method == "startElevated") {
    std::string executable;
    TryGetStringArg(call.arguments(), "executable", &executable);
    std::vector<std::string> arguments;
    ExtractStringListArg(call.arguments(), "arguments", &arguments);
    if (elevation_) {
      elevation_->StartElevated(top_level_hwnd_, executable, arguments,
                                std::move(result));
    } else {
      const std::string err = "Elevation service unavailable.";
      result->Success(flutter::EncodableValue(
          BuildPortalResult("unsupported", nullptr, &err)));
    }
  } else if (method == "startCommand") {
    std::string executable;
    std::string working_dir;
    bool detached = false;
    TryGetStringArg(call.arguments(), "executable", &executable);
    TryGetStringArg(call.arguments(), "workingDirectory", &working_dir);
    TryGetBoolArg(call.arguments(), "detached", &detached);
    std::vector<std::string> arguments;
    ExtractStringListArg(call.arguments(), "arguments", &arguments);
    if (elevation_) {
      elevation_->StartCommand(executable, arguments, working_dir, detached,
                               std::move(result));
    } else {
      const std::string err = "Elevation service unavailable.";
      result->Success(flutter::EncodableValue(
          BuildPortalResult("unsupported", nullptr, &err)));
    }
  } else if (method == "cancelProcess") {
    std::string id;
    TryGetStringArg(call.arguments(), "id", &id);
    const bool cancelled = elevation_ ? elevation_->CancelProcess(id) : false;
    result->Success(flutter::EncodableValue(cancelled));
  } else if (method == "openUri") {
    std::string uri;
    TryGetStringArg(call.arguments(), "uri", &uri);
    std::string error;
    if (system_portal_ &&
        system_portal_->OpenUri(top_level_hwnd_, uri, &error)) {
      result->Success(flutter::EncodableValue(BuildPortalResult("granted")));
    } else {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &error)));
    }
  } else if (method == "openFiles") {
    std::string title;
    bool multiple = false;
    bool directory = false;
    TryGetStringArg(call.arguments(), "title", &title);
    TryGetBoolArg(call.arguments(), "multiple", &multiple);
    TryGetBoolArg(call.arguments(), "directory", &directory);
    std::vector<std::string> paths;
    std::string error;
    auto alive = alive_;
    auto portal = system_portal_;
    const HWND owner = ResolveActiveOwnerHwnd(top_level_hwnd_);
    const PortalDialogStatus status =
        portal ? portal->OpenFiles(owner, title, multiple, directory, &paths,
                                   &error)
               : PortalDialogStatus::kError;
    if (!alive || !alive->load()) {
      result->Success(flutter::EncodableValue(BuildPortalResult("cancelled")));
      return;
    }
    if (status == PortalDialogStatus::kGranted) {
      flutter::EncodableList list;
      list.reserve(paths.size());
      for (const auto& p : paths) {
        list.emplace_back(p);
      }
      const flutter::EncodableValue val(std::move(list));
      result->Success(flutter::EncodableValue(
          BuildPortalResult("granted", &val)));
    } else if (status == PortalDialogStatus::kCancelled) {
      result->Success(flutter::EncodableValue(BuildPortalResult("cancelled")));
    } else {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &error)));
    }
  } else if (method == "saveFile") {
    std::string title;
    std::string current_name;
    TryGetStringArg(call.arguments(), "title", &title);
    TryGetStringArg(call.arguments(), "currentName", &current_name);
    std::string path;
    std::string error;
    auto alive = alive_;
    auto portal = system_portal_;
    const HWND owner = ResolveActiveOwnerHwnd(top_level_hwnd_);
    const PortalDialogStatus status =
        portal ? portal->SaveFile(owner, title, current_name, &path, &error)
               : PortalDialogStatus::kError;
    if (!alive || !alive->load()) {
      result->Success(flutter::EncodableValue(BuildPortalResult("cancelled")));
      return;
    }
    if (status == PortalDialogStatus::kGranted) {
      const flutter::EncodableValue val(path);
      result->Success(flutter::EncodableValue(
          BuildPortalResult("granted", &val)));
    } else if (status == PortalDialogStatus::kCancelled) {
      result->Success(flutter::EncodableValue(BuildPortalResult("cancelled")));
    } else {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &error)));
    }
  } else if (method == "requestBackground") {
    bool autostart = false;
    TryGetBoolArg(call.arguments(), "autostart", &autostart);
    std::string error;
    if (system_portal_ &&
        system_portal_->RequestBackground(autostart, &error)) {
      const flutter::EncodableValue val(true);
      result->Success(flutter::EncodableValue(
          BuildPortalResult("granted", &val)));
    } else {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &error)));
    }
  } else if (method == "requestCamera") {
    bool granted = false;
    std::string error;
    if (!system_portal_ ||
        !system_portal_->CheckCameraPermission(&granted, &error)) {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &error)));
    } else {
      const flutter::EncodableValue val(granted);
      if (granted) {
        result->Success(flutter::EncodableValue(
            BuildPortalResult("granted", &val)));
      } else {
        result->Success(flutter::EncodableValue(
            BuildPortalResult("denied", &val, &error)));
      }
    }
  } else if (method == "takeScreenshot") {
    bool interactive = true;
    TryGetBoolArg(call.arguments(), "interactive", &interactive);
    std::string uri;
    std::string error;
    auto alive = alive_;
    auto portal = system_portal_;
    const PortalDialogStatus status =
        portal ? portal->TakeScreenshot(top_level_hwnd_, interactive, &uri,
                                        &error)
               : PortalDialogStatus::kError;
    if (!alive || !alive->load()) {
      return;
    }
    if (status == PortalDialogStatus::kGranted) {
      const flutter::EncodableValue val(uri);
      result->Success(flutter::EncodableValue(
          BuildPortalResult("granted", &val)));
    } else if (status == PortalDialogStatus::kCancelled) {
      result->Success(flutter::EncodableValue(BuildPortalResult("cancelled")));
    } else {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &error)));
    }
  } else if (method == "inhibit") {
    std::string reason;
    bool idle = true;
    bool suspend = false;
    bool logout = false;
    TryGetStringArg(call.arguments(), "reason", &reason);
    TryGetBoolArg(call.arguments(), "idle", &idle);
    TryGetBoolArg(call.arguments(), "suspend", &suspend);
    TryGetBoolArg(call.arguments(), "logout", &logout);
    if (system_portal_) {
      const std::string handle =
          system_portal_->Inhibit(top_level_hwnd_, reason, idle, suspend,
                                  logout);
      const flutter::EncodableValue val(handle);
      result->Success(flutter::EncodableValue(
          BuildPortalResult("granted", &val)));
    } else {
      const std::string err = "System portal service unavailable.";
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &err)));
    }
  } else if (method == "uninhibit") {
    std::string handle;
    TryGetStringArg(call.arguments(), "handle", &handle);
    if (system_portal_ && system_portal_->Uninhibit(top_level_hwnd_, handle)) {
      result->Success(flutter::EncodableValue(BuildPortalResult("granted")));
    } else {
      const std::string err = "Unknown or already released inhibit handle.";
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &err)));
    }
  } else {
    result->NotImplemented();
  }
}

}  // namespace libadwaitter
