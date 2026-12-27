#ifndef LIBADWAITTER_DND_DND_BRIDGE_H_
#define LIBADWAITTER_DND_DND_BRIDGE_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <ole2.h>
#include <windows.h>

#pragma warning(push)
#pragma warning(disable : 4265 4458)
#include <wrl/client.h>
#pragma warning(pop)

#include <atomic>
#include <memory>
#include <optional>
#include <string>
#include <vector>

namespace libadwaitter {

/// Native Windows implementation of the `libadwaitter/dnd` method channel.
///
/// Supports both external Drag In (`IDropTarget` accepting `CF_HDROP`,
/// `CF_UNICODETEXT`, and `CF_TEXT` with logical coordinate mapping) and
/// outgoing Drag Out (`DoDragDrop` with `CF_HDROP`, `CF_UNICODETEXT`,
/// `CF_TEXT`, and native shell drag preview via `IDragSourceHelper`).
class DndBridge {
 public:
  static constexpr UINT kStartDragMessage = WM_APP + 0x4121;
  static constexpr UINT kInitDndMessage = WM_APP + 0x4122;

  struct PendingDragPayload {
    std::vector<std::wstring> files;
    std::string text;
  };

  struct DropCallbackState {
    DndBridge* owner = nullptr;
    HWND target_hwnd = nullptr;
  };

  explicit DndBridge(flutter::PluginRegistrarWindows* registrar);
  ~DndBridge();

  DndBridge(const DndBridge&) = delete;
  DndBridge& operator=(const DndBridge&) = delete;

  /// Dispatches an incoming drag-and-drop lifecycle event to Flutter.
  void NotifyDropEvent(const char* type,
                       POINTL screen_pt,
                       const std::vector<std::string>* files,
                       const std::string* text,
                       HWND target_hwnd = nullptr);

 private:
  struct RegisteredDropTarget {
    HWND hwnd = nullptr;
    std::shared_ptr<DropCallbackState> state;
    Microsoft::WRL::ComPtr<IDropTarget> target;
    bool subclass_attached = false;
  };

  static LRESULT CALLBACK DropTargetSubclassProc(HWND hwnd,
                                                 UINT message,
                                                 WPARAM wparam,
                                                 LPARAM lparam,
                                                 UINT_PTR uIdSubclass,
                                                 DWORD_PTR dwRefData);

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::optional<LRESULT> HandleWindowProc(HWND hwnd,
                                          UINT message,
                                          WPARAM wparam,
                                          LPARAM lparam);

  void ResolveWindows();
  void InitializeOleAndDropTarget();
  void EnsureDropTargetRegistered();
  bool RegisterDropTargetForWindow(HWND target);
  void RevokeDropTargetForWindow(HWND target);
  HWND ResolveActiveSourceView() const;
  void RevokeDropTarget();
  void ExecutePendingDrag();

  flutter::PluginRegistrarWindows* registrar_ = nullptr;
  HWND view_hwnd_ = nullptr;
  HWND top_level_hwnd_ = nullptr;
  int window_proc_id_ = -1;
  bool dnd_init_posted_ = false;
  bool dnd_initialized_ = false;
  bool ole_initialized_ = false;
  bool drag_in_progress_ = false;
  std::shared_ptr<std::atomic<bool>> alive_ =
      std::make_shared<std::atomic<bool>>(true);
  std::optional<PendingDragPayload> pending_drag_;
  std::vector<RegisteredDropTarget> drop_targets_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_DND_DND_BRIDGE_H_
