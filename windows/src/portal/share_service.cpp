#include "portal/share_service.h"

#pragma warning(push)
#pragma warning(disable : 4265 4458)
#include <roapi.h>
#include <shellapi.h>
#include <shlobj.h>
#include <windows.foundation.collections.h>
#include <windows.storage.h>
#include <wrl/implements.h>
#include <wrl/wrappers/corewrappers.h>
#pragma warning(pop)

#include <algorithm>
#include <cstdio>
#include <cstring>
#include <memory>
#include <mutex>
#include <utility>

#include "common/portal_result.h"

namespace libadwaitter {

namespace {

namespace WRL = Microsoft::WRL;
using WRL::Callback;
using WRL::ComPtr;
using WRL::Make;
using WRL::RuntimeClass;
using WRL::RuntimeClassFlags;
using WRL::WinRt;
using WRL::Wrappers::HStringReference;

namespace WinDT = ABI::Windows::ApplicationModel::DataTransfer;
namespace WinFound = ABI::Windows::Foundation;
namespace WinStorage = ABI::Windows::Storage;

using DataRequestedHandler =
    WinFound::ITypedEventHandler<WinDT::DataTransferManager*,
                                 WinDT::DataRequestedEventArgs*>;
using StorageFileAsyncOp =
    WinFound::IAsyncOperation<WinStorage::StorageFile*>;
using StorageFileCompletedHandler =
    WinFound::IAsyncOperationCompletedHandler<WinStorage::StorageFile*>;

std::string FormatShareHResult(const char* prefix, HRESULT hr) {
  char buf[128]{};
  std::snprintf(buf, sizeof(buf), "%s (HRESULT 0x%08lX).", prefix,
                static_cast<unsigned long>(hr));
  return std::string(buf);
}

int ShareHexDigit(char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return 10 + (c - 'a');
  if (c >= 'A' && c <= 'F') return 10 + (c - 'A');
  return -1;
}

bool PercentDecodeShareUtf8(const std::string& input, std::string* out) {
  out->clear();
  out->reserve(input.size());
  for (size_t i = 0; i < input.size(); ++i) {
    if (input[i] == '\0') {
      return false;
    }
    if (input[i] == '%' && i + 2 < input.size()) {
      const int hi = ShareHexDigit(input[i + 1]);
      const int lo = ShareHexDigit(input[i + 2]);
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

std::wstring NormalizeWinPath(const std::string& raw_utf8) {
  if (raw_utf8.empty()) {
    return std::wstring();
  }
  std::string normalized_utf8 = raw_utf8;
  bool is_unc_file_uri = false;
  if (normalized_utf8.size() >= 8 &&
      _strnicmp(normalized_utf8.c_str(), "file:///", 8) == 0) {
    std::string decoded;
    if (!PercentDecodeShareUtf8(normalized_utf8.substr(8), &decoded)) {
      return std::wstring();
    }
    normalized_utf8 = std::move(decoded);
  } else if (normalized_utf8.size() >= 7 &&
             _strnicmp(normalized_utf8.c_str(), "file://", 7) == 0) {
    std::string decoded;
    if (!PercentDecodeShareUtf8(normalized_utf8.substr(7), &decoded)) {
      return std::wstring();
    }
    normalized_utf8 = std::move(decoded);
    is_unc_file_uri = true;
  }
  std::wstring wide = Utf8ToWide(normalized_utf8);
  if (wide.empty()) {
    return std::wstring();
  }
  if (is_unc_file_uri) {
    wide = L"\\\\" + wide;
  }
  std::replace(wide.begin(), wide.end(), L'/', L'\\');
  const DWORD needed = ::GetFullPathNameW(wide.c_str(), 0, nullptr, nullptr);
  if (needed > 0) {
    std::wstring resolved(static_cast<size_t>(needed), L'\0');
    const DWORD written =
        ::GetFullPathNameW(wide.c_str(), needed, &resolved[0], nullptr);
    if (written > 0 && written < needed) {
      resolved.resize(written);
      return resolved;
    }
  }
  return wide;
}

class StorageItemIterator final
    : public RuntimeClass<RuntimeClassFlags<WinRt>,
                          __FIIterator_1_Windows__CStorage__CIStorageItem> {
 public:
  explicit StorageItemIterator(
      std::vector<ComPtr<WinStorage::IStorageItem>> items)
      : items_(std::move(items)) {}

  HRESULT STDMETHODCALLTYPE get_Current(
      WinStorage::IStorageItem** current) override {
    if (current == nullptr) {
      return E_POINTER;
    }
    if (index_ >= items_.size()) {
      *current = nullptr;
      return E_BOUNDS;
    }
    return items_[index_].CopyTo(current);
  }

  HRESULT STDMETHODCALLTYPE get_HasCurrent(boolean* has_current) override {
    if (has_current == nullptr) {
      return E_POINTER;
    }
    *has_current = (index_ < items_.size()) ? TRUE : FALSE;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE MoveNext(boolean* has_current) override {
    if (has_current == nullptr) {
      return E_POINTER;
    }
    if (index_ < items_.size()) {
      ++index_;
    }
    *has_current = (index_ < items_.size()) ? TRUE : FALSE;
    return S_OK;
  }

 private:
  std::vector<ComPtr<WinStorage::IStorageItem>> items_;
  size_t index_ = 0;
};

class StorageItemIterable final
    : public RuntimeClass<RuntimeClassFlags<WinRt>,
                          __FIIterable_1_Windows__CStorage__CIStorageItem> {
 public:
  explicit StorageItemIterable(
      std::vector<ComPtr<WinStorage::IStorageItem>> items)
      : items_(std::move(items)) {}

  HRESULT STDMETHODCALLTYPE First(
      __FIIterator_1_Windows__CStorage__CIStorageItem** first) override {
    if (first == nullptr) {
      return E_POINTER;
    }
    auto iter = Make<StorageItemIterator>(items_);
    return iter.CopyTo(first);
  }

 private:
  std::vector<ComPtr<WinStorage::IStorageItem>> items_;
};

struct FileResolveState {
  std::mutex mutex;
  size_t remaining = 0;
  std::vector<ComPtr<WinStorage::IStorageItem>> items;
  ComPtr<WinDT::IDataPackage> data_package;
  ComPtr<WinDT::IDataRequestDeferral> deferral;
};

bool CopyTextToClipboard(HWND owner, const std::string& utf8_text) {
  if (utf8_text.empty()) {
    return false;
  }
  const std::wstring wide = Utf8ToWide(utf8_text);
  const SIZE_T bytes = (wide.size() + 1) * sizeof(wchar_t);
  HGLOBAL mem = ::GlobalAlloc(GMEM_MOVEABLE, bytes);
  if (mem == nullptr) {
    return false;
  }
  auto* dst = static_cast<wchar_t*>(::GlobalLock(mem));
  if (dst == nullptr) {
    ::GlobalFree(mem);
    return false;
  }
  std::wmemcpy(dst, wide.c_str(), wide.size());
  dst[wide.size()] = L'\0';
  ::GlobalUnlock(mem);

  if (::OpenClipboard(owner) == FALSE) {
    ::GlobalFree(mem);
    return false;
  }
  ::EmptyClipboard();
  if (::SetClipboardData(CF_UNICODETEXT, mem) == nullptr) {
    ::CloseClipboard();
    ::GlobalFree(mem);
    return false;
  }
  ::CloseClipboard();
  return true;
}

bool RevealFileInExplorer(const std::wstring& path) {
  if (path.empty()) {
    return false;
  }
  PIDLIST_ABSOLUTE pidl = ::ILCreateFromPathW(path.c_str());
  if (pidl == nullptr) {
    return false;
  }
  const HRESULT hr = ::SHOpenFolderAndSelectItems(pidl, 0, nullptr, 0);
  ::ILFree(pidl);
  return SUCCEEDED(hr);
}

bool TryFallbackShare(HWND hwnd, const ShareRequest& request) {
  bool any_ok = false;
  if (!request.text.empty()) {
    any_ok = CopyTextToClipboard(hwnd, request.text) || any_ok;
  }
  if (!request.file_paths.empty()) {
    const std::wstring first_path = NormalizeWinPath(request.file_paths.front());
    // Safely reveal the file in File Explorer instead of executing it via
    // ShellExecuteW("open"), which could run executable payloads.
    if (!first_path.empty() && RevealFileInExplorer(first_path)) {
      any_ok = true;
    }
  }
  return any_ok;
}

}  // namespace

ShareService::ShareService() = default;

ShareService::~ShareService() {
  ResetWindowBinding();
  interop_.Reset();
  if (ro_initialized_) {
    ::RoUninitialize();
    ro_initialized_ = false;
  }
}

void ShareService::EnsureRoInitialized() {
  if (ro_attempt_done_) {
    return;
  }
  ro_attempt_done_ = true;
  const HRESULT hr = ::RoInitialize(RO_INIT_SINGLETHREADED);
  ro_initialized_ = (hr == S_OK || hr == S_FALSE);
}

void ShareService::ResetWindowBinding() {
  if (dtm_ && has_token_) {
    dtm_->remove_DataRequested(data_requested_token_);
  }
  has_token_ = false;
  data_requested_token_ = EventRegistrationToken{};
  dtm_.Reset();
  bound_hwnd_ = nullptr;
}

bool ShareService::EnsureManagerForWindow(HWND hwnd, HRESULT* hr_out) {
  EnsureRoInitialized();
  if (hwnd == nullptr || !::IsWindow(hwnd)) {
    if (hr_out != nullptr) *hr_out = E_INVALIDARG;
    return false;
  }

  if (!interop_) {
    const HRESULT hr = ::RoGetActivationFactory(
        HStringReference(
            RuntimeClass_Windows_ApplicationModel_DataTransfer_DataTransferManager)
            .Get(),
        IID_PPV_ARGS(&interop_));
    if (FAILED(hr) || !interop_) {
      if (hr_out != nullptr) *hr_out = hr;
      return false;
    }
  }

  if (bound_hwnd_ == hwnd && dtm_ && has_token_) {
    if (hr_out != nullptr) *hr_out = S_OK;
    return true;
  }

  ResetWindowBinding();

  ComPtr<WinDT::IDataTransferManager> manager;
  HRESULT hr = interop_->GetForWindow(hwnd, IID_PPV_ARGS(&manager));
  if (FAILED(hr) || !manager) {
    if (hr_out != nullptr) *hr_out = hr;
    return false;
  }

  EventRegistrationToken token{};
  auto handler = Callback<DataRequestedHandler>(
      [this](WinDT::IDataTransferManager* sender,
             WinDT::IDataRequestedEventArgs* args) {
        return HandleDataRequested(sender, args);
      });
  hr = manager->add_DataRequested(handler.Get(), &token);
  if (FAILED(hr)) {
    if (hr_out != nullptr) *hr_out = hr;
    return false;
  }

  dtm_ = std::move(manager);
  data_requested_token_ = token;
  has_token_ = true;
  bound_hwnd_ = hwnd;
  if (hr_out != nullptr) *hr_out = S_OK;
  return true;
}

HRESULT ShareService::HandleDataRequested(WinDT::IDataTransferManager* sender,
                                          WinDT::IDataRequestedEventArgs* args) {
  if (args == nullptr || !pending_request_.has_value()) {
    return S_OK;
  }

  const ShareRequest req = std::move(*pending_request_);
  pending_request_.reset();

  ComPtr<WinDT::IDataRequest> request;
  HRESULT hr = args->get_Request(&request);
  if (FAILED(hr) || !request) {
    return hr;
  }

  ComPtr<WinDT::IDataPackage> data_package;
  hr = request->get_Data(&data_package);
  if (FAILED(hr) || !data_package) {
    return hr;
  }

  ComPtr<WinDT::IDataPackagePropertySet> props;
  if (SUCCEEDED(data_package->get_Properties(&props)) && props) {
    std::wstring title = Utf8ToWide(!req.title.empty()
                                        ? req.title
                                        : (!req.subject.empty() ? req.subject
                                                                : "Share"));
    if (title.empty()) {
      title = L"Share";
    }
    props->put_Title(HStringReference(title.c_str()).Get());

    if (!req.subject.empty()) {
      const std::wstring desc = Utf8ToWide(req.subject);
      if (!desc.empty()) {
        props->put_Description(HStringReference(desc.c_str()).Get());
      }
    }
  }

  if (!req.text.empty()) {
    const std::wstring wide_text = Utf8ToWide(req.text);
    if (!wide_text.empty()) {
      data_package->SetText(HStringReference(wide_text.c_str()).Get());
    }
  }

  if (!req.file_paths.empty()) {
    std::vector<std::wstring> normalized_paths;
    normalized_paths.reserve(req.file_paths.size());
    for (const auto& raw_path : req.file_paths) {
      std::wstring win_path = NormalizeWinPath(raw_path);
      if (!win_path.empty()) {
        normalized_paths.push_back(std::move(win_path));
      }
    }

    if (!normalized_paths.empty()) {
      ComPtr<WinStorage::IStorageFileStatics> file_statics;
      hr = ::RoGetActivationFactory(
          HStringReference(RuntimeClass_Windows_Storage_StorageFile).Get(),
          IID_PPV_ARGS(&file_statics));
      if (SUCCEEDED(hr) && file_statics) {
        ComPtr<WinDT::IDataRequestDeferral> deferral;
        if (SUCCEEDED(request->GetDeferral(&deferral)) && deferral) {
          auto state = std::make_shared<FileResolveState>();
          state->remaining = normalized_paths.size();
          state->data_package = data_package;
          state->deferral = deferral;

          auto finalize_if_done =
              [state](ComPtr<WinStorage::IStorageItem> resolved_item) {
                bool complete_now = false;
                std::vector<ComPtr<WinStorage::IStorageItem>> ready_items;
                {
                  std::lock_guard<std::mutex> lock(state->mutex);
                  if (resolved_item) {
                    state->items.push_back(std::move(resolved_item));
                  }
                  if (state->remaining > 0) {
                    --state->remaining;
                  }
                  if (state->remaining == 0) {
                    complete_now = true;
                    ready_items = std::move(state->items);
                  }
                }
                if (complete_now) {
                  if (!ready_items.empty()) {
                    auto iterable =
                        Make<StorageItemIterable>(std::move(ready_items));
                    state->data_package->SetStorageItemsReadOnly(
                        iterable.Get());
                  }
                  state->deferral->Complete();
                }
              };

          for (const auto& win_path : normalized_paths) {
            ComPtr<StorageFileAsyncOp> async_op;
            const HRESULT op_hr = file_statics->GetFileFromPathAsync(
                HStringReference(win_path.c_str()).Get(), &async_op);
            if (FAILED(op_hr) || !async_op) {
              finalize_if_done(nullptr);
              continue;
            }

            auto completed = Callback<StorageFileCompletedHandler>(
                [finalize_if_done](StorageFileAsyncOp* op,
                                   WinFound::AsyncStatus status) -> HRESULT {
                  ComPtr<WinStorage::IStorageItem> item;
                  if (status == WinFound::AsyncStatus::Completed &&
                      op != nullptr) {
                    ComPtr<WinStorage::IStorageFile> file;
                    if (SUCCEEDED(op->GetResults(&file)) && file) {
                      file.As(&item);
                    }
                  }
                  finalize_if_done(std::move(item));
                  return S_OK;
                });
            if (FAILED(async_op->put_Completed(completed.Get()))) {
              finalize_if_done(nullptr);
            }
          }
        }
      }
    }
  }

  return S_OK;
}

bool ShareService::Share(HWND hwnd,
                         const ShareRequest& request,
                         std::string* error_out) {
  HRESULT hr = S_OK;
  if (EnsureManagerForWindow(hwnd, &hr) && interop_) {
    pending_request_ = request;
    hr = interop_->ShowShareUIForWindow(hwnd);
    if (SUCCEEDED(hr)) {
      return true;
    }
    pending_request_.reset();
  }

  if (TryFallbackShare(hwnd, request)) {
    return true;
  }

  if (error_out != nullptr) {
    *error_out = FormatShareHResult(
        "Failed to open Windows Share UI for this window", hr);
  }
  return false;
}

}  // namespace libadwaitter
