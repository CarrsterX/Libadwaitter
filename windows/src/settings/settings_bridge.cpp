#include "settings/settings_bridge.h"

#include <flutter/standard_method_codec.h>

#include "common/win32_utils.h"

namespace libadwaitter {

namespace {

constexpr char kSettingsChannelName[] = "libadwaitter/settings";
constexpr wchar_t kAccessibilitySubkey[] = L"Control Panel\\Accessibility";
constexpr UINT kMsgSettingsRegistryChanged = WM_APP + 0x42;

bool ReadAccessibilityDword(const wchar_t* value_name, DWORD* out) {
  if (out == nullptr) {
    return false;
  }
  DWORD value = 0;
  DWORD size = sizeof(value);
  const LSTATUS status = ::RegGetValueW(
      HKEY_CURRENT_USER, kAccessibilitySubkey, value_name, RRF_RT_REG_DWORD,
      nullptr, &value, &size);
  if (status != ERROR_SUCCESS) {
    return false;
  }
  *out = value;
  return true;
}

}  // namespace

SettingsBridge::SettingsBridge(flutter::PluginRegistrarWindows* registrar)
    : registrar_(registrar) {
  if (registrar_ == nullptr) {
    return;
  }

  if (registrar_->GetView() != nullptr) {
    target_hwnd_.store(
        GetTopLevelWindowForView(registrar_->GetView()->GetNativeWindow()));
  }

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      registrar_->messenger(), kSettingsChannelName,
      &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });

  window_proc_id_ = registrar_->RegisterTopLevelWindowProcDelegate(
      [this](HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
        return HandleWindowProc(hwnd, message, wparam, lparam);
      });

  StartRegistryWatcher(L"Control Panel\\Accessibility", false);
  StartRegistryWatcher(L"Control Panel\\Desktop", true);
}

SettingsBridge::~SettingsBridge() {
  StopRegistryWatchers();
  if (registrar_ != nullptr && window_proc_id_ != -1) {
    registrar_->UnregisterTopLevelWindowProcDelegate(window_proc_id_);
    window_proc_id_ = -1;
  }
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }
}

void SettingsBridge::StartRegistryWatcher(const wchar_t* subkey,
                                          bool watch_subtree) {
  HKEY hkey = nullptr;
  if (::RegOpenKeyExW(HKEY_CURRENT_USER, subkey, 0, KEY_NOTIFY, &hkey) !=
      ERROR_SUCCESS) {
    return;
  }

  HANDLE event_handle = ::CreateEventW(nullptr, FALSE, FALSE, nullptr);
  if (event_handle == nullptr) {
    ::RegCloseKey(hkey);
    return;
  }

  auto watcher = std::make_unique<RegistryWatcher>();
  watcher->hkey = hkey;
  watcher->event_handle = event_handle;
  watcher->watch_subtree = watch_subtree;
  watcher->owner = this;

  if (::RegNotifyChangeKeyValue(hkey, watch_subtree ? TRUE : FALSE,
                                REG_NOTIFY_CHANGE_LAST_SET, event_handle,
                                TRUE) != ERROR_SUCCESS) {
    ::CloseHandle(event_handle);
    ::RegCloseKey(hkey);
    return;
  }

  HANDLE wait_handle = nullptr;
  if (!::RegisterWaitForSingleObject(
          &wait_handle, event_handle, &SettingsBridge::OnRegistryChangedCallback,
          watcher.get(), INFINITE, WT_EXECUTEDEFAULT)) {
    ::CloseHandle(event_handle);
    ::RegCloseKey(hkey);
    return;
  }

  watcher->wait_handle = wait_handle;
  watchers_.push_back(std::move(watcher));
}

bool SettingsBridge::RearmDirtyRegistryWatchers() {
  bool any_rearmed = false;
  for (const auto& watcher : watchers_) {
    if (watcher->hkey != nullptr && watcher->event_handle != nullptr &&
        watcher->dirty.exchange(false, std::memory_order_acq_rel)) {
      any_rearmed = true;
      ::RegNotifyChangeKeyValue(watcher->hkey,
                                watcher->watch_subtree ? TRUE : FALSE,
                                REG_NOTIFY_CHANGE_LAST_SET,
                                watcher->event_handle, TRUE);
    }
  }
  return any_rearmed;
}

void SettingsBridge::StopRegistryWatchers() {
  for (const auto& watcher : watchers_) {
    if (watcher->wait_handle != nullptr) {
      ::UnregisterWaitEx(watcher->wait_handle, INVALID_HANDLE_VALUE);
      watcher->wait_handle = nullptr;
    }
    if (watcher->event_handle != nullptr) {
      ::CloseHandle(watcher->event_handle);
      watcher->event_handle = nullptr;
    }
    if (watcher->hkey != nullptr) {
      ::RegCloseKey(watcher->hkey);
      watcher->hkey = nullptr;
    }
  }
  watchers_.clear();
}

// static
VOID CALLBACK SettingsBridge::OnRegistryChangedCallback(PVOID context,
                                                        BOOLEAN timed_out) {
  (void)timed_out;
  auto* watcher = static_cast<RegistryWatcher*>(context);
  if (watcher == nullptr || watcher->owner == nullptr) {
    return;
  }
  watcher->dirty.store(true, std::memory_order_release);
  HWND hwnd = watcher->owner->target_hwnd_.load(std::memory_order_acquire);
  if (hwnd != nullptr && ::IsWindow(hwnd)) {
    ::PostMessageW(hwnd, kMsgSettingsRegistryChanged, 0, 0);
  }
}

SettingsBridge::AnimationSnapshot SettingsBridge::ReadAnimationSnapshot()
    const {
  AnimationSnapshot snapshot;
  BOOL client_area_animation = TRUE;
  bool client_area_enabled = true;
  if (::SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION, 0,
                              &client_area_animation, 0) != FALSE) {
    client_area_enabled = (client_area_animation != FALSE);
  }

  ANIMATIONINFO anim_info{};
  anim_info.cbSize = sizeof(anim_info);
  bool min_animate_enabled = true;
  if (::SystemParametersInfoW(SPI_GETANIMATION, sizeof(anim_info), &anim_info,
                              0) != FALSE) {
    min_animate_enabled = (anim_info.iMinAnimate != 0);
  }

  snapshot.enable_animations = client_area_enabled && min_animate_enabled;
  snapshot.duration_factor = snapshot.enable_animations ? 1.0 : 0.0;
  snapshot.desktop = "Windows";
  return snapshot;
}

SettingsBridge::AccessibilitySnapshot
SettingsBridge::ReadAccessibilitySnapshot() const {
  AccessibilitySnapshot snapshot;
  DWORD dynamic_scrollbars = 1;
  if (ReadAccessibilityDword(L"DynamicScrollbars", &dynamic_scrollbars)) {
    snapshot.overlay_scrolling = (dynamic_scrollbars != 0);
  }
  return snapshot;
}

flutter::EncodableMap SettingsBridge::BuildAnimationMap(
    const AnimationSnapshot& snapshot) const {
  flutter::EncodableMap map;
  map[flutter::EncodableValue("enableAnimations")] =
      flutter::EncodableValue(snapshot.enable_animations);
  map[flutter::EncodableValue("durationFactor")] =
      flutter::EncodableValue(snapshot.duration_factor);
  map[flutter::EncodableValue("desktop")] =
      flutter::EncodableValue(snapshot.desktop);
  return map;
}

flutter::EncodableMap SettingsBridge::BuildAccessibilityMap(
    const AccessibilitySnapshot& snapshot) const {
  flutter::EncodableMap map;
  map[flutter::EncodableValue("overlayScrolling")] =
      flutter::EncodableValue(snapshot.overlay_scrolling);
  return map;
}

void SettingsBridge::EmitIfChanged() {
  if (!channel_) {
    return;
  }

  const AnimationSnapshot anim = ReadAnimationSnapshot();
  if (!has_emitted_animation_ || anim != last_animation_snapshot_) {
    has_emitted_animation_ = true;
    last_animation_snapshot_ = anim;
    channel_->InvokeMethod(
        "onAnimationSettingsChanged",
        std::make_unique<flutter::EncodableValue>(BuildAnimationMap(anim)));
  }

  const AccessibilitySnapshot a11y = ReadAccessibilitySnapshot();
  if (!has_emitted_a11y_ || a11y != last_a11y_snapshot_) {
    has_emitted_a11y_ = true;
    last_a11y_snapshot_ = a11y;
    channel_->InvokeMethod(
        "onAccessibilitySettingsChanged",
        std::make_unique<flutter::EncodableValue>(BuildAccessibilityMap(a11y)));
  }
}

std::optional<LRESULT> SettingsBridge::HandleWindowProc(HWND hwnd,
                                                         UINT message,
                                                         WPARAM wparam,
                                                         LPARAM lparam) {
  (void)lparam;
  if (hwnd != nullptr && target_hwnd_.load(std::memory_order_acquire) == nullptr) {
    target_hwnd_.store(hwnd, std::memory_order_release);
    if (RearmDirtyRegistryWatchers()) {
      EmitIfChanged();
    }
  }
  if (message == kMsgSettingsRegistryChanged) {
    RearmDirtyRegistryWatchers();
    EmitIfChanged();
    return 0;
  }
  if (message == WM_SETTINGCHANGE) {
    EmitIfChanged();
  } else if (message == WM_ACTIVATEAPP && wparam != 0) {
    EmitIfChanged();
  }
  return std::nullopt;
}

void SettingsBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "getAnimationSettings") {
    const AnimationSnapshot snapshot = ReadAnimationSnapshot();
    has_emitted_animation_ = true;
    last_animation_snapshot_ = snapshot;
    result->Success(flutter::EncodableValue(BuildAnimationMap(snapshot)));
  } else if (method == "getAccessibilitySettings") {
    const AccessibilitySnapshot snapshot = ReadAccessibilitySnapshot();
    has_emitted_a11y_ = true;
    last_a11y_snapshot_ = snapshot;
    result->Success(flutter::EncodableValue(BuildAccessibilityMap(snapshot)));
  } else {
    result->NotImplemented();
  }
}

}  // namespace libadwaitter
