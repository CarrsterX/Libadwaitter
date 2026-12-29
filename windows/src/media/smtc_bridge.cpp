#include "media/smtc_bridge.h"

#pragma warning(push)
#pragma warning(disable : 4265 4458)
#include <roapi.h>
#include <systemmediatransportcontrolsinterop.h>
#include <windows.foundation.h>
#include <windows.storage.h>
#include <windows.storage.streams.h>
#include <wrl/wrappers/corewrappers.h>
#pragma warning(pop)

#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <limits>
#include <string>
#include <vector>

#include "common/portal_result.h"
#include "common/win32_utils.h"

namespace libadwaitter {

namespace {

constexpr char kMediaChannelName[] = "libadwaitter/media";

namespace WRL = Microsoft::WRL;
using WRL::Callback;
using WRL::ComPtr;
using WRL::Wrappers::HStringReference;

namespace WinMedia = ABI::Windows::Media;
namespace WinFound = ABI::Windows::Foundation;
namespace WinStorage = ABI::Windows::Storage;
namespace WinStreams = ABI::Windows::Storage::Streams;

using StorageFileAsyncOp =
    WinFound::IAsyncOperation<WinStorage::StorageFile*>;
using StorageFileCompletedHandler =
    WinFound::IAsyncOperationCompletedHandler<WinStorage::StorageFile*>;

int SmtcHexDigit(char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return 10 + (c - 'a');
  if (c >= 'A' && c <= 'F') return 10 + (c - 'A');
  return -1;
}

bool PercentDecodeSmtcUtf8(const std::string& input, std::string* out) {
  out->clear();
  out->reserve(input.size());
  for (size_t i = 0; i < input.size(); ++i) {
    if (input[i] == '\0') {
      return false;
    }
    if (input[i] == '%' && i + 2 < input.size()) {
      const int hi = SmtcHexDigit(input[i + 1]);
      const int lo = SmtcHexDigit(input[i + 2]);
      if (hi >= 0 && lo >= 0) {
        const char decoded = static_cast<char>((hi << 4) | lo);
        if (decoded == '\0') {
          return false;
        }
        out->push_back(decoded);
        i += 2;
        continue;
      }
    }
    out->push_back(input[i]);
  }
  return true;
}

bool TryResolveLocalArtPath(const std::string& art_url,
                            std::wstring* path_out) {
  path_out->clear();
  std::string raw_path;
  if (art_url.size() >= 8 && _strnicmp(art_url.c_str(), "file:///", 8) == 0) {
    if (!PercentDecodeSmtcUtf8(art_url.substr(8), &raw_path)) {
      return false;
    }
  } else if (art_url.size() >= 3 &&
             ((art_url[0] >= 'A' && art_url[0] <= 'Z') ||
              (art_url[0] >= 'a' && art_url[0] <= 'z')) &&
             art_url[1] == ':' && (art_url[2] == '\\' || art_url[2] == '/')) {
    raw_path = art_url;
  } else {
    return false;
  }
  std::wstring wide = Utf8ToWide(raw_path);
  if (wide.empty()) {
    return false;
  }
  std::replace(wide.begin(), wide.end(), L'/', L'\\');
  // Reject UNC paths for artwork loads.
  if (wide.size() >= 2 && wide[0] == L'\\' && wide[1] == L'\\') {
    return false;
  }
  const DWORD attrs = ::GetFileAttributesW(wide.c_str());
  if (attrs == INVALID_FILE_ATTRIBUTES ||
      (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    return false;
  }
  *path_out = std::move(wide);
  return true;
}

using ButtonPressedHandler =
    __FITypedEventHandler_2_Windows__CMedia__CSystemMediaTransportControls_Windows__CMedia__CSystemMediaTransportControlsButtonPressedEventArgs;
using PositionRequestedHandler =
    __FITypedEventHandler_2_Windows__CMedia__CSystemMediaTransportControls_Windows__CMedia__CPlaybackPositionChangeRequestedEventArgs;
using ShuffleRequestedHandler =
    __FITypedEventHandler_2_Windows__CMedia__CSystemMediaTransportControls_Windows__CMedia__CShuffleEnabledChangeRequestedEventArgs;
using RepeatRequestedHandler =
    __FITypedEventHandler_2_Windows__CMedia__CSystemMediaTransportControls_Windows__CMedia__CAutoRepeatModeChangeRequestedEventArgs;

void PushCommandEvent(
    const std::shared_ptr<SmtcBridge::CommandSharedState>& state,
    SmtcBridge::MediaCommandEvent event) {
  if (!state || !state->alive.load()) {
    return;
  }
  {
    std::lock_guard<std::mutex> lock(state->mutex);
    state->events.push_back(std::move(event));
  }
  HWND hwnd = state->notify_hwnd.load();
  if (hwnd != nullptr && ::IsWindow(hwnd)) {
    ::PostMessageW(hwnd, SmtcBridge::kMediaCommandMessage, 0, 0);
  }
}

WinMedia::MediaPlaybackStatus ParsePlaybackStatus(const std::string& status) {
  if (status == "playing") return WinMedia::MediaPlaybackStatus_Playing;
  if (status == "paused") return WinMedia::MediaPlaybackStatus_Paused;
  return WinMedia::MediaPlaybackStatus_Stopped;
}

WinMedia::MediaPlaybackAutoRepeatMode ParseRepeatMode(const std::string& mode) {
  if (mode == "track") return WinMedia::MediaPlaybackAutoRepeatMode_Track;
  if (mode == "playlist") return WinMedia::MediaPlaybackAutoRepeatMode_List;
  return WinMedia::MediaPlaybackAutoRepeatMode_None;
}

}  // namespace

SmtcBridge::SmtcBridge(flutter::PluginRegistrarWindows* registrar)
    : registrar_(registrar),
      shared_state_(std::make_shared<CommandSharedState>()) {
  if (registrar_ == nullptr) {
    return;
  }

  if (registrar_->GetView() != nullptr) {
    view_hwnd_ = registrar_->GetView()->GetNativeWindow();
  }

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      registrar_->messenger(), kMediaChannelName,
      &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });

  window_proc_id_ = registrar_->RegisterTopLevelWindowProcDelegate(
      [this](HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
        return HandleWindowProc(hwnd, message, wparam, lparam);
      });

  ResolveTopLevelWindow();
}

SmtcBridge::~SmtcBridge() {
  if (shared_state_) {
    shared_state_->alive.store(false);
    shared_state_->notify_hwnd.store(nullptr);
  }
  ReleaseSmtc();
  if (registrar_ != nullptr && window_proc_id_ != -1) {
    registrar_->UnregisterTopLevelWindowProcDelegate(window_proc_id_);
    window_proc_id_ = -1;
  }
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }
  if (ro_initialized_) {
    ::RoUninitialize();
    ro_initialized_ = false;
  }
}

HWND SmtcBridge::ResolveTopLevelWindow() {
  if (top_level_hwnd_ != nullptr && ::IsWindow(top_level_hwnd_)) {
    if (shared_state_) {
      shared_state_->notify_hwnd.store(top_level_hwnd_);
    }
    return top_level_hwnd_;
  }
  top_level_hwnd_ = GetTopLevelWindowForView(view_hwnd_);
  if (top_level_hwnd_ != nullptr && ::IsWindow(top_level_hwnd_) &&
      shared_state_) {
    shared_state_->notify_hwnd.store(top_level_hwnd_);
  }
  return top_level_hwnd_;
}

void SmtcBridge::EnsureRoInitialized() {
  if (ro_attempt_done_) {
    return;
  }
  ro_attempt_done_ = true;
  const HRESULT hr = ::RoInitialize(RO_INIT_SINGLETHREADED);
  ro_initialized_ = (hr == S_OK || hr == S_FALSE);
}

bool SmtcBridge::EnsureSmtc() {
  EnsureRoInitialized();
  if (smtc_ && updater_) {
    return true;
  }

  HWND hwnd = ResolveTopLevelWindow();
  if (hwnd == nullptr || !::IsWindow(hwnd)) {
    return false;
  }

  ComPtr<ISystemMediaTransportControlsInterop> interop;
  HRESULT hr = WinFound::GetActivationFactory(
      HStringReference(RuntimeClass_Windows_Media_SystemMediaTransportControls)
          .Get(),
      &interop);
  if (FAILED(hr) || !interop) {
    return false;
  }

  hr = interop->GetForWindow(hwnd, IID_PPV_ARGS(&smtc_));
  if (FAILED(hr) || !smtc_) {
    smtc_.Reset();
    return false;
  }

  smtc_.As(&smtc2_);
  hr = smtc_->get_DisplayUpdater(&updater_);
  if (FAILED(hr) || !updater_) {
    ReleaseSmtc();
    return false;
  }

  smtc_->put_IsEnabled(TRUE);

  auto state = shared_state_;
  auto button_cb = Callback<ButtonPressedHandler>(
      [state](WinMedia::ISystemMediaTransportControls*,
              WinMedia::ISystemMediaTransportControlsButtonPressedEventArgs*
                  args) -> HRESULT {
        if (!state || !state->alive.load() || args == nullptr) {
          return S_OK;
        }
        WinMedia::SystemMediaTransportControlsButton btn =
            WinMedia::SystemMediaTransportControlsButton_Play;
        if (FAILED(args->get_Button(&btn))) {
          return S_OK;
        }
        std::string cmd;
        switch (btn) {
          case WinMedia::SystemMediaTransportControlsButton_Play:
            cmd = "play";
            break;
          case WinMedia::SystemMediaTransportControlsButton_Pause:
            cmd = "pause";
            break;
          case WinMedia::SystemMediaTransportControlsButton_Stop:
            cmd = "stop";
            break;
          case WinMedia::SystemMediaTransportControlsButton_Next:
            cmd = "next";
            break;
          case WinMedia::SystemMediaTransportControlsButton_Previous:
            cmd = "previous";
            break;
          default:
            return S_OK;
        }
        MediaCommandEvent ev;
        ev.command = cmd;
        PushCommandEvent(state, std::move(ev));
        return S_OK;
      });
  if (button_cb &&
      SUCCEEDED(smtc_->add_ButtonPressed(button_cb.Get(), &button_token_))) {
    has_button_token_ = true;
  }

  if (smtc2_) {
    auto pos_cb = Callback<PositionRequestedHandler>(
        [state](WinMedia::ISystemMediaTransportControls*,
                WinMedia::IPlaybackPositionChangeRequestedEventArgs* args)
            -> HRESULT {
          if (!state || !state->alive.load() || args == nullptr) {
            return S_OK;
          }
          WinFound::TimeSpan ts{};
          if (SUCCEEDED(args->get_RequestedPlaybackPosition(&ts))) {
            MediaCommandEvent ev;
            ev.command = "setPosition";
            ev.has_position = true;
            ev.position_us = static_cast<int64_t>(ts.Duration / 10);
            PushCommandEvent(state, std::move(ev));
          }
          return S_OK;
        });
    if (pos_cb &&
        SUCCEEDED(smtc2_->add_PlaybackPositionChangeRequested(
            pos_cb.Get(), &position_token_))) {
      has_position_token_ = true;
    }

    auto shuffle_cb = Callback<ShuffleRequestedHandler>(
        [state](WinMedia::ISystemMediaTransportControls*,
                WinMedia::IShuffleEnabledChangeRequestedEventArgs* args)
            -> HRESULT {
          if (!state || !state->alive.load() || args == nullptr) {
            return S_OK;
          }
          boolean enabled = FALSE;
          if (SUCCEEDED(args->get_RequestedShuffleEnabled(&enabled))) {
            MediaCommandEvent ev;
            ev.command = "setShuffle";
            ev.has_shuffle = true;
            ev.shuffle = (enabled != FALSE);
            PushCommandEvent(state, std::move(ev));
          }
          return S_OK;
        });
    if (shuffle_cb &&
        SUCCEEDED(smtc2_->add_ShuffleEnabledChangeRequested(
            shuffle_cb.Get(), &shuffle_token_))) {
      has_shuffle_token_ = true;
    }

    auto repeat_cb = Callback<RepeatRequestedHandler>(
        [state](WinMedia::ISystemMediaTransportControls*,
                WinMedia::IAutoRepeatModeChangeRequestedEventArgs* args)
            -> HRESULT {
          if (!state || !state->alive.load() || args == nullptr) {
            return S_OK;
          }
          WinMedia::MediaPlaybackAutoRepeatMode mode =
              WinMedia::MediaPlaybackAutoRepeatMode_None;
          if (SUCCEEDED(args->get_RequestedAutoRepeatMode(&mode))) {
            MediaCommandEvent ev;
            ev.command = "setLoopMode";
            ev.has_loop = true;
            switch (mode) {
              case WinMedia::MediaPlaybackAutoRepeatMode_Track:
                ev.loop_mode = "track";
                break;
              case WinMedia::MediaPlaybackAutoRepeatMode_List:
                ev.loop_mode = "playlist";
                break;
              case WinMedia::MediaPlaybackAutoRepeatMode_None:
              default:
                ev.loop_mode = "none";
                break;
            }
            PushCommandEvent(state, std::move(ev));
          }
          return S_OK;
        });
    if (repeat_cb &&
        SUCCEEDED(smtc2_->add_AutoRepeatModeChangeRequested(repeat_cb.Get(),
                                                            &repeat_token_))) {
      has_repeat_token_ = true;
    }
  }

  return true;
}

void SmtcBridge::ReleaseSmtc() {
  ++thumbnail_generation_;
  if (shared_state_) {
    std::lock_guard<std::mutex> lock(shared_state_->mutex);
    shared_state_->pending_thumb.Reset();
    shared_state_->pending_thumb_generation = 0;
  }
  if (smtc_) {
    if (has_button_token_) {
      smtc_->remove_ButtonPressed(button_token_);
      has_button_token_ = false;
    }
    if (smtc2_) {
      if (has_position_token_) {
        smtc2_->remove_PlaybackPositionChangeRequested(position_token_);
        has_position_token_ = false;
      }
      if (has_shuffle_token_) {
        smtc2_->remove_ShuffleEnabledChangeRequested(shuffle_token_);
        has_shuffle_token_ = false;
      }
      if (has_repeat_token_) {
        smtc2_->remove_AutoRepeatModeChangeRequested(repeat_token_);
        has_repeat_token_ = false;
      }
    }
    if (updater_) {
      updater_->ClearAll();
      updater_->Update();
    }
    smtc_->put_PlaybackStatus(WinMedia::MediaPlaybackStatus_Closed);
    smtc_->put_IsEnabled(FALSE);
  }
  updater_.Reset();
  smtc2_.Reset();
  smtc_.Reset();
}

void SmtcBridge::UpdateTimeline() {
  if (!smtc2_) {
    return;
  }

  ComPtr<IInspectable> timeline_insp;
  HRESULT hr = WinFound::ActivateInstance(
      HStringReference(
          RuntimeClass_Windows_Media_SystemMediaTransportControlsTimelineProperties)
          .Get(),
      &timeline_insp);
  if (FAILED(hr) || !timeline_insp) {
    return;
  }

  ComPtr<WinMedia::ISystemMediaTransportControlsTimelineProperties> timeline;
  if (FAILED(timeline_insp.As(&timeline)) || !timeline) {
    return;
  }

  constexpr int64_t kMaxTimeSpanUs =
      (std::numeric_limits<int64_t>::max)() / 10;
  const int64_t duration_us =
      std::clamp<int64_t>(duration_us_, 0, kMaxTimeSpanUs);
  int64_t pos_us = std::clamp<int64_t>(position_us_, 0, kMaxTimeSpanUs);
  if (duration_us > 0 && pos_us > duration_us) {
    pos_us = duration_us;
  }

  const WinFound::TimeSpan zero_ts{0};
  const WinFound::TimeSpan end_ts{duration_us * 10};
  const WinFound::TimeSpan pos_ts{pos_us * 10};

  timeline->put_StartTime(zero_ts);
  timeline->put_MinSeekTime(zero_ts);
  timeline->put_EndTime(end_ts);
  timeline->put_MaxSeekTime(can_seek_ ? end_ts : zero_ts);
  timeline->put_Position(pos_ts);

  smtc2_->UpdateTimelineProperties(timeline.Get());
}

void SmtcBridge::DispatchPendingCommands() {
  if (!shared_state_ || !channel_) {
    return;
  }
  std::vector<MediaCommandEvent> pending;
  {
    std::lock_guard<std::mutex> lock(shared_state_->mutex);
    pending.swap(shared_state_->events);
  }
  for (const auto& ev : pending) {
    flutter::EncodableMap args;
    args[flutter::EncodableValue("command")] =
        flutter::EncodableValue(ev.command);
    if (ev.has_position) {
      args[flutter::EncodableValue("positionUs")] =
          flutter::EncodableValue(ev.position_us);
    }
    if (ev.has_loop) {
      args[flutter::EncodableValue("loopMode")] =
          flutter::EncodableValue(ev.loop_mode);
    }
    if (ev.has_shuffle) {
      args[flutter::EncodableValue("shuffle")] =
          flutter::EncodableValue(ev.shuffle);
    }
    channel_->InvokeMethod("onMediaCommand",
                           std::make_unique<flutter::EncodableValue>(args));
  }
}

void SmtcBridge::ApplyPendingThumbnail() {
  if (!shared_state_ || !updater_) {
    return;
  }
  ComPtr<WinStreams::IRandomAccessStreamReference> thumb;
  uint64_t gen = 0;
  {
    std::lock_guard<std::mutex> lock(shared_state_->mutex);
    thumb = std::move(shared_state_->pending_thumb);
    gen = shared_state_->pending_thumb_generation;
    shared_state_->pending_thumb_generation = 0;
  }
  if (gen != thumbnail_generation_ || !thumb) {
    return;
  }
  updater_->put_Thumbnail(thumb.Get());
  updater_->Update();
}

std::optional<LRESULT> SmtcBridge::HandleWindowProc(HWND hwnd,
                                                    UINT message,
                                                    WPARAM wparam,
                                                    LPARAM lparam) {
  if (hwnd != nullptr && ::IsWindow(hwnd) && top_level_hwnd_ != hwnd) {
    top_level_hwnd_ = hwnd;
    if (shared_state_) {
      shared_state_->notify_hwnd.store(hwnd);
    }
  }

  if (message == kMediaCommandMessage) {
    DispatchPendingCommands();
    return 0;
  }

  if (message == kThumbnailReadyMessage) {
    ApplyPendingThumbnail();
    return 0;
  }

  if (message == WM_DESTROY && hwnd == top_level_hwnd_) {
    top_level_hwnd_ = nullptr;
    if (shared_state_) {
      shared_state_->notify_hwnd.store(nullptr);
    }
    ReleaseSmtc();
  }

  return std::nullopt;
}

void SmtcBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "setMetadata") {
    std::string title;
    std::string artist;
    std::string album;
    std::string art_url;
    int64_t duration_us = 0;

    TryGetStringArg(call.arguments(), "title", &title);
    TryGetStringArg(call.arguments(), "artist", &artist);
    TryGetStringArg(call.arguments(), "album", &album);
    TryGetStringArg(call.arguments(), "artUrl", &art_url);
    TryGetInt64Arg(call.arguments(), "durationUs", &duration_us);

    if (EnsureSmtc()) {
      smtc_->put_IsEnabled(TRUE);
      updater_->put_Type(WinMedia::MediaPlaybackType_Music);

      ComPtr<WinMedia::IMusicDisplayProperties> music;
      if (SUCCEEDED(updater_->get_MusicProperties(&music)) && music) {
        const std::wstring wtitle = Utf8ToWide(title);
        const std::wstring wartist = Utf8ToWide(artist);
        music->put_Title(HStringReference(wtitle.c_str()).Get());
        music->put_Artist(HStringReference(wartist.c_str()).Get());

        ComPtr<WinMedia::IMusicDisplayProperties2> music2;
        if (SUCCEEDED(music.As(&music2)) && music2) {
          const std::wstring walbum = Utf8ToWide(album);
          music2->put_AlbumTitle(HStringReference(walbum.c_str()).Get());
        }
      }

      // Always clear any stale thumbnail first so a missing or failing artwork
      // URL never leaves the previous track's cover art on screen.
      const uint64_t thumb_gen = ++thumbnail_generation_;
      updater_->put_Thumbnail(nullptr);

      if (!art_url.empty()) {
        std::wstring local_art_path;
        if (TryResolveLocalArtPath(art_url, &local_art_path)) {
          ComPtr<WinStorage::IStorageFileStatics> file_statics;
          if (SUCCEEDED(WinFound::GetActivationFactory(
                  HStringReference(RuntimeClass_Windows_Storage_StorageFile)
                      .Get(),
                  &file_statics)) &&
              file_statics) {
            ComPtr<StorageFileAsyncOp> async_op;
            if (SUCCEEDED(file_statics->GetFileFromPathAsync(
                    HStringReference(local_art_path.c_str()).Get(),
                    &async_op)) &&
                async_op) {
              auto state = shared_state_;
              auto completed = Callback<StorageFileCompletedHandler>(
                  [state, thumb_gen](StorageFileAsyncOp* op,
                                     WinFound::AsyncStatus status) -> HRESULT {
                    if (!state || !state->alive.load() ||
                        status != WinFound::AsyncStatus::Completed ||
                        op == nullptr) {
                      return S_OK;
                    }
                    ComPtr<WinStorage::IStorageFile> file;
                    if (FAILED(op->GetResults(&file)) || !file) {
                      return S_OK;
                    }
                    ComPtr<WinStreams::IRandomAccessStreamReferenceStatics>
                        stream_statics;
                    if (FAILED(WinFound::GetActivationFactory(
                            HStringReference(
                                RuntimeClass_Windows_Storage_Streams_RandomAccessStreamReference)
                                .Get(),
                            &stream_statics)) ||
                        !stream_statics) {
                      return S_OK;
                    }
                    ComPtr<WinStreams::IRandomAccessStreamReference> thumb;
                    if (SUCCEEDED(
                            stream_statics->CreateFromFile(file.Get(),
                                                           &thumb)) &&
                        thumb) {
                      {
                        std::lock_guard<std::mutex> lock(state->mutex);
                        if (thumb_gen >= state->pending_thumb_generation) {
                          state->pending_thumb_generation = thumb_gen;
                          state->pending_thumb = std::move(thumb);
                        }
                      }
                      HWND hwnd = state->notify_hwnd.load();
                      if (hwnd != nullptr && ::IsWindow(hwnd)) {
                        ::PostMessageW(hwnd, SmtcBridge::kThumbnailReadyMessage,
                                       0, 0);
                      }
                    }
                    return S_OK;
                  });
              if (completed) {
                async_op->put_Completed(completed.Get());
              }
            }
          }
        } else if ((art_url.size() >= 7 &&
                    _strnicmp(art_url.c_str(), "http://", 7) == 0) ||
                   (art_url.size() >= 8 &&
                    _strnicmp(art_url.c_str(), "https://", 8) == 0)) {
          ComPtr<WinFound::IUriRuntimeClassFactory> uri_factory;
          if (SUCCEEDED(WinFound::GetActivationFactory(
                  HStringReference(RuntimeClass_Windows_Foundation_Uri).Get(),
                  &uri_factory)) &&
              uri_factory) {
            const std::wstring wurl = Utf8ToWide(art_url);
            ComPtr<WinFound::IUriRuntimeClass> uri;
            if (SUCCEEDED(uri_factory->CreateUri(
                    HStringReference(wurl.c_str()).Get(), &uri)) &&
                uri) {
              ComPtr<WinStreams::IRandomAccessStreamReferenceStatics>
                  stream_statics;
              if (SUCCEEDED(WinFound::GetActivationFactory(
                      HStringReference(
                          RuntimeClass_Windows_Storage_Streams_RandomAccessStreamReference)
                          .Get(),
                      &stream_statics)) &&
                  stream_statics) {
                ComPtr<WinStreams::IRandomAccessStreamReference> thumb;
                if (SUCCEEDED(
                        stream_statics->CreateFromUri(uri.Get(), &thumb)) &&
                    thumb) {
                  updater_->put_Thumbnail(thumb.Get());
                }
              }
            }
          }
        }
      }

      updater_->Update();
      duration_us_ = duration_us > 0 ? duration_us : 0;
      UpdateTimeline();
    }
    result->Success();
  } else if (method == "setPlaybackState") {
    std::string status = "stopped";
    int64_t position_us = 0;
    double rate = 1.0;
    std::string loop_mode = "none";
    bool shuffle = false;
    bool can_go_next = true;
    bool can_go_previous = true;
    bool can_play = true;
    bool can_pause = true;
    bool can_seek = true;

    TryGetStringArg(call.arguments(), "status", &status);
    TryGetInt64Arg(call.arguments(), "positionUs", &position_us);
    TryGetDoubleArg(call.arguments(), "rate", &rate);
    TryGetStringArg(call.arguments(), "loopMode", &loop_mode);
    TryGetBoolArg(call.arguments(), "shuffle", &shuffle);
    TryGetBoolArg(call.arguments(), "canGoNext", &can_go_next);
    TryGetBoolArg(call.arguments(), "canGoPrevious", &can_go_previous);
    TryGetBoolArg(call.arguments(), "canPlay", &can_play);
    TryGetBoolArg(call.arguments(), "canPause", &can_pause);
    TryGetBoolArg(call.arguments(), "canSeek", &can_seek);

    if (EnsureSmtc()) {
      smtc_->put_IsEnabled(TRUE);
      smtc_->put_PlaybackStatus(ParsePlaybackStatus(status));
      smtc_->put_IsPlayEnabled(can_play ? TRUE : FALSE);
      smtc_->put_IsPauseEnabled(can_pause ? TRUE : FALSE);
      smtc_->put_IsStopEnabled(TRUE);
      smtc_->put_IsNextEnabled(can_go_next ? TRUE : FALSE);
      smtc_->put_IsPreviousEnabled(can_go_previous ? TRUE : FALSE);

      if (smtc2_) {
        smtc2_->put_PlaybackRate(rate > 0.0 ? rate : 1.0);
        smtc2_->put_ShuffleEnabled(shuffle ? TRUE : FALSE);
        smtc2_->put_AutoRepeatMode(ParseRepeatMode(loop_mode));
      }

      position_us_ = position_us > 0 ? position_us : 0;
      can_seek_ = can_seek;
      UpdateTimeline();
    }
    result->Success();
  } else if (method == "setPosition") {
    int64_t position_us = 0;
    TryGetInt64Arg(call.arguments(), "positionUs", &position_us);
    if (EnsureSmtc()) {
      position_us_ = position_us > 0 ? position_us : 0;
      UpdateTimeline();
    }
    result->Success();
  } else if (method == "dispose") {
    ReleaseSmtc();
    result->Success();
  } else {
    result->NotImplemented();
  }
}

}  // namespace libadwaitter
