#ifndef LIBADWAITTER_PORTAL_SHARE_SERVICE_H_
#define LIBADWAITTER_PORTAL_SHARE_SERVICE_H_

#include <windows.h>

#pragma warning(push)
#pragma warning(disable : 4265 4458)
#include <shobjidl.h>
#include <windows.applicationmodel.datatransfer.h>
#include <wrl.h>
#pragma warning(pop)

#include <optional>
#include <string>
#include <vector>

namespace libadwaitter {

struct ShareRequest {
  std::string title;
  std::string subject;
  std::string text;
  std::vector<std::string> file_paths;
};

/// Native Windows Share Sheet integration (`IDataTransferManagerInterop`) with
/// Win32 clipboard / `ShellExecuteW` fallback.
class ShareService {
 public:
  ShareService();
  ~ShareService();

  ShareService(const ShareService&) = delete;
  ShareService& operator=(const ShareService&) = delete;

  /// Presents the Windows Share UI for [hwnd] with [request] payload.
  bool Share(HWND hwnd, const ShareRequest& request, std::string* error_out);

  /// Detaches any `DataRequested` handler bound to the current window.
  void ResetWindowBinding();

 private:
  void EnsureRoInitialized();
  bool EnsureManagerForWindow(HWND hwnd, HRESULT* hr_out);
  HRESULT HandleDataRequested(
      ABI::Windows::ApplicationModel::DataTransfer::IDataTransferManager*
          sender,
      ABI::Windows::ApplicationModel::DataTransfer::IDataRequestedEventArgs*
          args);

  bool ro_attempt_done_ = false;
  bool ro_initialized_ = false;
  HWND bound_hwnd_ = nullptr;
  Microsoft::WRL::ComPtr<IDataTransferManagerInterop> interop_;
  Microsoft::WRL::ComPtr<
      ABI::Windows::ApplicationModel::DataTransfer::IDataTransferManager>
      dtm_;
  EventRegistrationToken data_requested_token_{};
  bool has_token_ = false;
  std::optional<ShareRequest> pending_request_;
};

}  // namespace libadwaitter

#endif  // LIBADWAITTER_PORTAL_SHARE_SERVICE_H_
