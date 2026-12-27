#ifndef LIBADWAITTER_EMOJI_EMOJI_BRIDGE_H_
#define LIBADWAITTER_EMOJI_EMOJI_BRIDGE_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <cstdint>
#include <memory>
#include <string>

namespace libadwaitter {

/// Native Windows Emoji Panel bridge (`Win + .`) backed by a transient hidden
/// Unicode `EDIT` host control that captures multi-codepoint emoji sequences.
class EmojiBridge {
 public:
  EmojiBridge() = default;
  ~EmojiBridge();

  EmojiBridge(const EmojiBridge&) = delete;
  EmojiBridge& operator=(const EmojiBridge&) = delete;

  /// Opens the native Windows Emoji Panel near [logical_x], [logical_y] and
  /// completes [result] with a standardized `AdwPortalResult` payload.
  void PickEmoji(
      HWND top_level_hwnd,
      HWND view_hwnd,
      double logical_x,
      double logical_y,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  /// Cancels any active emoji picker session cleanly.
  void Cancel();

  /// Cancels a lingering empty emoji session when the user clicks back in
  /// the parent application window.
  void OnParentPointerDown();

 private:
  static LRESULT CALLBACK EditSubclassProc(HWND hwnd,
                                           UINT message,
                                           WPARAM wparam,
                                           LPARAM lparam,
                                           UINT_PTR subclass_id,
                                           DWORD_PTR ref_data);

  void Finish(const char* status,
              const std::string* emoji,
              bool restore_view_focus = true);

  HWND top_level_hwnd_ = nullptr;
  HWND view_hwnd_ = nullptr;
  HWND edit_hwnd_ = nullptr;
  bool panel_triggered_ = false;
  ULONGLONG started_tick_ = 0;
  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
      pending_result_;
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_EMOJI_EMOJI_BRIDGE_H_
