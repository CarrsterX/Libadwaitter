#ifndef LIBADWAITTER_MEDIA_SMTC_BRIDGE_H_
#define LIBADWAITTER_MEDIA_SMTC_BRIDGE_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <windows.h>

#pragma warning(push)
#pragma warning(disable : 4265 4458)
#include <windows.media.h>
#include <windows.storage.streams.h>
#include <wrl.h>
#pragma warning(pop)

#include <atomic>
#include <cstdint>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

namespace libadwaitter {

/// Native Windows implementation of the `libadwaitter/media` method channel
/// using `SystemMediaTransportControls` (SMTC).
///
/// Publishes track metadata, artwork thumbnails, playback state, and seek
/// timeline properties to Windows 10/11 system media controls, and marshals
/// hardware media key / Quick Settings / lock-screen commands onto Flutter's
/// UI thread.
class SmtcBridge {
 public:
  static constexpr UINT kMediaCommandMessage = WM_APP + 0x414D;
  static constexpr UINT kThumbnailReadyMessage = WM_APP + 0x414F;

  struct MediaCommandEvent {
    std::string command;
    bool has_position = false;
    int64_t position_us = 0;
    bool has_loop = false;
    std::string loop_mode;
    bool has_shuffle = false;
    bool shuffle = false;
  };

  struct CommandSharedState {
    std::atomic<bool> alive{true};
    std::atomic<HWND> notify_hwnd{nullptr};
    std::mutex mutex;
    std::vector<MediaCommandEvent> events;
    uint64_t pending_thumb_generation = 0;
    Microsoft::WRL::ComPtr<
        ABI::Windows::Storage::Streams::IRandomAccessStreamReference>
        pending_thumb;
  };

  explicit SmtcBridge(flutter::PluginRegistrarWindows* registrar);
  ~SmtcBridge();

  SmtcBridge(const SmtcBridge&) = delete;
  SmtcBridge& operator=(const SmtcBridge&) = delete;

 private:

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::optional<LRESULT> HandleWindowProc(HWND hwnd,
                                          UINT message,
                                          WPARAM wparam,
                                          LPARAM lparam);

  void EnsureRoInitialized();
  HWND ResolveTopLevelWindow();
  bool EnsureSmtc();
  void ReleaseSmtc();
  void UpdateTimeline();
  void DispatchPendingCommands();
  void ApplyPendingThumbnail();

  flutter::PluginRegistrarWindows* registrar_ = nullptr;
  HWND view_hwnd_ = nullptr;
  HWND top_level_hwnd_ = nullptr;
  int window_proc_id_ = -1;
  bool ro_attempt_done_ = false;
  bool ro_initialized_ = false;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::shared_ptr<CommandSharedState> shared_state_;

  Microsoft::WRL::ComPtr<
      ABI::Windows::Media::ISystemMediaTransportControls>
      smtc_;
  Microsoft::WRL::ComPtr<
      ABI::Windows::Media::ISystemMediaTransportControls2>
      smtc2_;
  Microsoft::WRL::ComPtr<
      ABI::Windows::Media::ISystemMediaTransportControlsDisplayUpdater>
      updater_;

  bool has_button_token_ = false;
  EventRegistrationToken button_token_{};
  bool has_position_token_ = false;
  EventRegistrationToken position_token_{};
  bool has_shuffle_token_ = false;
  EventRegistrationToken shuffle_token_{};
  bool has_repeat_token_ = false;
  EventRegistrationToken repeat_token_{};

  int64_t duration_us_ = 0;
  int64_t position_us_ = 0;
  bool can_seek_ = true;
  uint64_t thumbnail_generation_ = 0;
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_MEDIA_SMTC_BRIDGE_H_
