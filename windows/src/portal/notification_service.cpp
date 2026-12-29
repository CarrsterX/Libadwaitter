#include "portal/notification_service.h"

#pragma warning(push)
#pragma warning(disable : 4265 4458)
#include <propkey.h>
#include <propvarutil.h>
#include <roapi.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <wincodec.h>
#include <windows.data.xml.dom.h>
#include <wrl/wrappers/corewrappers.h>
#pragma warning(pop)

#include <algorithm>
#include <cstdio>
#include <cstdint>
#include <utility>

#include "common/portal_result.h"
#include "common/win32_utils.h"

namespace libadwaitter {

namespace {

namespace WRL = Microsoft::WRL;
using WRL::Callback;
using WRL::ComPtr;
using WRL::Wrappers::HString;
using WRL::Wrappers::HStringReference;

namespace WinUI = ABI::Windows::UI::Notifications;
namespace WinXml = ABI::Windows::Data::Xml::Dom;
namespace WinFound = ABI::Windows::Foundation;

std::string FormatHResultError(const char* prefix, HRESULT hr) {
  char buf[128]{};
  std::snprintf(buf, sizeof(buf), "%s (HRESULT 0x%08lX).", prefix,
                static_cast<unsigned long>(hr));
  return std::string(buf);
}

std::wstring EscapeXml(const std::wstring& input) {
  std::wstring out;
  out.reserve(input.size() + 16);
  for (const wchar_t ch : input) {
    // Strip illegal XML 1.0 control characters and non-characters so
    // IXmlDocumentIO::LoadXml never fails on malformed text.
    if ((ch < 0x20 && ch != L'\t' && ch != L'\n' && ch != L'\r') ||
        ch == 0xFFFE || ch == 0xFFFF) {
      continue;
    }
    switch (ch) {
      case L'&':
        out.append(L"&amp;");
        break;
      case L'<':
        out.append(L"&lt;");
        break;
      case L'>':
        out.append(L"&gt;");
        break;
      case L'"':
        out.append(L"&quot;");
        break;
      case L'\'':
        out.append(L"&apos;");
        break;
      default:
        out.push_back(ch);
        break;
    }
  }
  return out;
}

/// Produces a deterministic 16-character hash string (FNV-1a).
std::wstring MakeNotificationTag(const std::string& id) {
  uint64_t hash = 14695981039346656037ULL;
  for (const unsigned char ch : id) {
    hash ^= static_cast<uint64_t>(ch);
    hash *= 1099511628211ULL;
  }
  wchar_t buf[17]{};
  std::swprintf(buf, 17, L"%016llx", static_cast<unsigned long long>(hash));
  return std::wstring(buf);
}

bool FileExists(const std::wstring& path) {
  if (path.empty()) {
    return false;
  }
  const DWORD attrs = ::GetFileAttributesW(path.c_str());
  return attrs != INVALID_FILE_ATTRIBUTES &&
         (attrs & FILE_ATTRIBUTE_DIRECTORY) == 0;
}

bool ContainsCaseInsensitive(const std::wstring& haystack,
                             const wchar_t* needle) {
  if (needle == nullptr || needle[0] == L'\0') {
    return false;
  }
  std::wstring h_lower = haystack;
  std::wstring n_lower(needle);
  for (wchar_t& ch : h_lower) {
    ch = static_cast<wchar_t>(::towlower(ch));
  }
  for (wchar_t& ch : n_lower) {
    ch = static_cast<wchar_t>(::towlower(ch));
  }
  return h_lower.find(n_lower) != std::wstring::npos;
}

std::wstring PathToFileUri(const std::wstring& path) {
  std::wstring forward = path;
  std::replace(forward.begin(), forward.end(), L'\\', L'/');
  std::wstring encoded;
  encoded.reserve(forward.size() + 16);
  encoded.append(L"file:///");
  size_t i = 0;
  if (forward.size() >= 2 && forward[0] == L'/' && forward[1] == L'/') {
    encoded = L"file:";
  }
  for (; i < forward.size(); ++i) {
    const wchar_t ch = forward[i];
    switch (ch) {
      case L' ':
        encoded.append(L"%20");
        break;
      case L'%':
        encoded.append(L"%25");
        break;
      case L'#':
        encoded.append(L"%23");
        break;
      case L'?':
        encoded.append(L"%3F");
        break;
      default:
        encoded.push_back(ch);
        break;
    }
  }
  return encoded;
}

std::wstring GetIconCacheDirectory() {
  PWSTR local_app_data = nullptr;
  if (FAILED(::SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr,
                                    &local_app_data)) ||
      local_app_data == nullptr) {
    if (local_app_data != nullptr) {
      ::CoTaskMemFree(local_app_data);
    }
    return std::wstring();
  }
  const std::wstring root = std::wstring(local_app_data) + L"\\Libadwaitter";
  ::CoTaskMemFree(local_app_data);
  ::CreateDirectoryW(root.c_str(), nullptr);
  const std::wstring icons_dir = root + L"\\Icons";
  ::CreateDirectoryW(icons_dir.c_str(), nullptr);
  return icons_dir;
}

bool SaveBgraBufferAsPng(IWICImagingFactory* factory,
                         UINT width,
                         UINT height,
                         const std::vector<uint8_t>& bgra,
                         const std::wstring& dst_path) {
  if (factory == nullptr || width == 0 || height == 0 ||
      bgra.size() < static_cast<size_t>(width) * height * 4 ||
      dst_path.empty()) {
    return false;
  }

  ComPtr<IWICStream> stream;
  if (FAILED(factory->CreateStream(&stream)) || !stream ||
      FAILED(stream->InitializeFromFilename(dst_path.c_str(), GENERIC_WRITE))) {
    return false;
  }

  ComPtr<IWICBitmapEncoder> encoder;
  if (FAILED(factory->CreateEncoder(GUID_ContainerFormatPng, nullptr,
                                    &encoder)) ||
      !encoder ||
      FAILED(encoder->Initialize(stream.Get(), WICBitmapEncoderNoCache))) {
    return false;
  }

  ComPtr<IWICBitmapFrameEncode> frame_encode;
  ComPtr<IPropertyBag2> prop_bag;
  if (FAILED(encoder->CreateNewFrame(&frame_encode, &prop_bag)) ||
      !frame_encode || FAILED(frame_encode->Initialize(prop_bag.Get())) ||
      FAILED(frame_encode->SetSize(width, height))) {
    return false;
  }

  WICPixelFormatGUID pixel_format = GUID_WICPixelFormat32bppBGRA;
  if (FAILED(frame_encode->SetPixelFormat(&pixel_format))) {
    return false;
  }

  const UINT stride = width * 4;
  if (FAILED(frame_encode->WritePixels(
          height, stride, static_cast<UINT>(bgra.size()),
          const_cast<BYTE*>(bgra.data()))) ||
      FAILED(frame_encode->Commit()) || FAILED(encoder->Commit())) {
    return false;
  }
  return true;
}

bool ReadSourceBgraPixels(IWICImagingFactory* factory,
                          IWICBitmapSource* source,
                          UINT* out_width,
                          UINT* out_height,
                          std::vector<uint8_t>* out_bgra) {
  if (factory == nullptr || source == nullptr || out_width == nullptr ||
      out_height == nullptr || out_bgra == nullptr) {
    return false;
  }

  ComPtr<IWICFormatConverter> converter;
  if (FAILED(factory->CreateFormatConverter(&converter)) || !converter) {
    return false;
  }
  if (FAILED(converter->Initialize(
          source, GUID_WICPixelFormat32bppBGRA, WICBitmapDitherTypeNone, nullptr,
          0.0, WICBitmapPaletteTypeCustom))) {
    return false;
  }

  UINT width = 0;
  UINT height = 0;
  if (FAILED(converter->GetSize(&width, &height)) || width == 0 ||
      height == 0) {
    return false;
  }

  const UINT stride = width * 4;
  const size_t total_bytes = static_cast<size_t>(stride) * height;
  out_bgra->assign(total_bytes, 0);
  if (FAILED(converter->CopyPixels(nullptr, stride,
                                   static_cast<UINT>(total_bytes),
                                   out_bgra->data()))) {
    out_bgra->clear();
    return false;
  }
  *out_width = width;
  *out_height = height;
  return true;
}

bool RenderTintedSymbolicPng(const std::wstring& src_path,
                             const std::wstring& dst_path,
                             bool dark_mode) {
  if (!FileExists(src_path) || dst_path.empty()) {
    return false;
  }
  ComPtr<IWICImagingFactory> factory;
  if (FAILED(::CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                                CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&factory))) ||
      !factory) {
    return false;
  }

  ComPtr<IWICBitmapDecoder> decoder;
  if (FAILED(factory->CreateDecoderFromFilename(
          src_path.c_str(), nullptr, GENERIC_READ,
          WICDecodeMetadataCacheOnDemand, &decoder)) ||
      !decoder) {
    return false;
  }
  ComPtr<IWICBitmapFrameDecode> frame;
  if (FAILED(decoder->GetFrame(0, &frame)) || !frame) {
    return false;
  }

  UINT width = 0;
  UINT height = 0;
  std::vector<uint8_t> bgra;
  if (!ReadSourceBgraPixels(factory.Get(), frame.Get(), &width, &height,
                            &bgra)) {
    return false;
  }

  // Tint every non-transparent pixel cleanly to match Windows Action Center
  // foreground contrast: white in dark mode, Adwaita dark ink (#241F31) in
  // light mode.
  const uint8_t target_b = dark_mode ? 0xFF : 0x31;
  const uint8_t target_g = dark_mode ? 0xFF : 0x1F;
  const uint8_t target_r = dark_mode ? 0xFF : 0x24;
  for (size_t i = 0; i + 3 < bgra.size(); i += 4) {
    if (bgra[i + 3] > 0) {
      bgra[i] = target_b;
      bgra[i + 1] = target_g;
      bgra[i + 2] = target_r;
    }
  }

  return SaveBgraBufferAsPng(factory.Get(), width, height, bgra, dst_path);
}

bool ExtractExeIconToPng(const std::wstring& exe_path,
                         const std::wstring& dst_path) {
  if (dst_path.empty()) {
    return false;
  }

  HICON icon = static_cast<HICON>(::LoadImageW(
      ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(101), IMAGE_ICON, 64, 64,
      LR_DEFAULTCOLOR));
  if (icon == nullptr && !exe_path.empty()) {
    HICON large_icon = nullptr;
    if (::ExtractIconExW(exe_path.c_str(), 0, &large_icon, nullptr, 1) > 0 &&
        large_icon != nullptr) {
      icon = large_icon;
    }
  }
  if (icon == nullptr) {
    return false;
  }

  ComPtr<IWICImagingFactory> factory;
  bool ok = false;
  if (SUCCEEDED(::CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                                   CLSCTX_INPROC_SERVER,
                                   IID_PPV_ARGS(&factory))) &&
      factory) {
    ComPtr<IWICBitmap> bitmap;
    if (SUCCEEDED(factory->CreateBitmapFromHICON(icon, &bitmap)) && bitmap) {
      UINT width = 0;
      UINT height = 0;
      std::vector<uint8_t> bgra;
      if (ReadSourceBgraPixels(factory.Get(), bitmap.Get(), &width, &height,
                               &bgra)) {
        ok = SaveBgraBufferAsPng(factory.Get(), width, height, bgra, dst_path);
      }
    }
  }

  ::DestroyIcon(icon);
  return ok;
}

std::wstring FindFirstMatchingPng(const std::wstring& dir,
                                  const wchar_t* pattern) {
  if (dir.empty() || pattern == nullptr) {
    return std::wstring();
  }
  const std::wstring search = dir + L"\\" + pattern;
  WIN32_FIND_DATAW fd{};
  HANDLE find = ::FindFirstFileW(search.c_str(), &fd);
  if (find == INVALID_HANDLE_VALUE) {
    return std::wstring();
  }
  std::wstring found;
  do {
    if ((fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) == 0) {
      found = dir + L"\\" + fd.cFileName;
      break;
    }
  } while (::FindNextFileW(find, &fd) != FALSE);
  ::FindClose(find);
  return found;
}

std::wstring FindBundledSymbolicIcon(const std::wstring& exe_dir) {
  if (exe_dir.empty()) {
    return std::wstring();
  }
  std::wstring match = FindFirstMatchingPng(
      exe_dir + L"\\data\\flutter_assets\\assets\\icons", L"*-symbolic.png");
  if (!match.empty()) {
    return match;
  }
  return FindFirstMatchingPng(exe_dir + L"\\data", L"*-symbolic.png");
}

bool HasPathTraversalSegment(const std::wstring& path) {
  size_t start = 0;
  while (start < path.size()) {
    size_t end = path.find_first_of(L"\\/", start);
    if (end == std::wstring::npos) {
      end = path.size();
    }
    if (end - start == 2 && path[start] == L'.' && path[start + 1] == L'.') {
      return true;
    }
    start = end + 1;
  }
  return false;
}

std::wstring ResolveExplicitIconSource(const std::wstring& exe_dir,
                                       const std::string& icon_name) {
  if (icon_name.empty()) {
    return std::wstring();
  }
  std::wstring rel = Utf8ToWide(icon_name);
  if (rel.empty()) {
    return std::wstring();
  }
  std::replace(rel.begin(), rel.end(), L'/', L'\\');
  // Reject UNC paths (preventing SMB/NTLM leaks) and parent-directory traversal.
  if (rel.size() >= 2 && rel[0] == L'\\' && rel[1] == L'\\') {
    return std::wstring();
  }
  if (HasPathTraversalSegment(rel)) {
    return std::wstring();
  }
  if (FileExists(rel)) {
    return rel;
  }
  if (exe_dir.empty()) {
    return std::wstring();
  }
  // Do not treat absolute or drive-relative paths as asset-relative names.
  if (rel[0] == L'\\' || (rel.size() >= 2 && rel[1] == L':')) {
    return std::wstring();
  }

  const std::wstring assets_root = exe_dir + L"\\data\\flutter_assets\\";
  std::wstring candidate = assets_root + rel;
  if (FileExists(candidate)) {
    return candidate;
  }
  if (!ContainsCaseInsensitive(candidate, L".png")) {
    std::wstring with_ext = candidate + L".png";
    if (FileExists(with_ext)) {
      return with_ext;
    }
  }

  const std::wstring icons_root = assets_root + L"assets\\icons\\";
  candidate = icons_root + rel;
  if (FileExists(candidate)) {
    return candidate;
  }
  if (!ContainsCaseInsensitive(candidate, L".png")) {
    std::wstring with_ext = candidate + L".png";
    if (FileExists(with_ext)) {
      return with_ext;
    }
  }
  return std::wstring();
}

std::wstring BuildToastXml(const NotificationRequest& request,
                           const std::wstring& logo_path) {
  std::wstring xml = L"<toast launch=\"default\"";
  if (request.priority == "urgent") {
    xml.append(L" scenario=\"urgent\"");
  }
  xml.append(L"><visual><binding template=\"ToastGeneric\">");
  if (!logo_path.empty()) {
    xml.append(L"<image placement=\"appLogoOverride\" src=\"");
    xml.append(EscapeXml(PathToFileUri(logo_path)));
    xml.append(L"\"/>");
  }
  xml.append(L"<text>");
  xml.append(EscapeXml(Utf8ToWide(request.title)));
  xml.append(L"</text>");
  if (!request.body.empty()) {
    xml.append(L"<text>");
    xml.append(EscapeXml(Utf8ToWide(request.body)));
    xml.append(L"</text>");
  }
  xml.append(L"</binding></visual>");

  if (!request.actions.empty()) {
    xml.append(L"<actions>");
    const size_t max_actions =
        request.actions.size() < 5 ? request.actions.size() : 5;
    for (size_t i = 0; i < max_actions; ++i) {
      const auto& action = request.actions[i];
      xml.append(L"<action content=\"");
      xml.append(EscapeXml(Utf8ToWide(action.label)));
      xml.append(L"\" arguments=\"action:");
      xml.append(EscapeXml(Utf8ToWide(action.id)));
      xml.append(L"\" activationType=\"foreground\"/>");
    }
    xml.append(L"</actions>");
  }

  if (request.priority == "low") {
    xml.append(L"<audio silent=\"true\"/>");
  }

  xml.append(L"</toast>");
  return xml;
}

std::wstring SanitizeAumidSegment(const std::wstring& input) {
  std::wstring out;
  out.reserve(input.size());
  for (const wchar_t ch : input) {
    if ((ch >= L'a' && ch <= L'z') || (ch >= L'A' && ch <= L'Z') ||
        (ch >= L'0' && ch <= L'9') || ch == L'-' || ch == L'_') {
      out.push_back(ch);
    }
  }
  if (out.empty()) {
    return L"App";
  }
  return out;
}

std::wstring SanitizeShortcutFileName(const std::wstring& input) {
  std::wstring out;
  out.reserve(input.size());
  for (const wchar_t ch : input) {
    if (ch == L'\\' || ch == L'/' || ch == L':' || ch == L'*' ||
        ch == L'?' || ch == L'"' || ch == L'<' || ch == L'>' ||
        ch == L'|' || ch < 32) {
      out.push_back(L'_');
    } else {
      out.push_back(ch);
    }
  }
  if (out.empty()) {
    return L"Libadwaitter App";
  }
  return out;
}

void EnsureStartMenuShortcut(const std::wstring& aumid,
                             const std::wstring& display_name,
                             const std::wstring& exe_path) {
  if (aumid.empty() || exe_path.empty()) {
    return;
  }

  PWSTR programs_dir = nullptr;
  if (FAILED(::SHGetKnownFolderPath(FOLDERID_Programs, 0, nullptr,
                                    &programs_dir)) ||
      programs_dir == nullptr) {
    if (programs_dir != nullptr) {
      ::CoTaskMemFree(programs_dir);
    }
    return;
  }

  const std::wstring shortcut_path = std::wstring(programs_dir) + L"\\" +
                                     SanitizeShortcutFileName(display_name) +
                                     L".lnk";
  ::CoTaskMemFree(programs_dir);

  ComPtr<IShellLinkW> shell_link;
  HRESULT hr = ::CoCreateInstance(CLSID_ShellLink, nullptr,
                                  CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(&shell_link));
  if (FAILED(hr) || !shell_link) {
    return;
  }

  shell_link->SetPath(exe_path.c_str());
  const size_t slash = exe_path.find_last_of(L"\\/");
  if (slash != std::wstring::npos && slash > 0) {
    const std::wstring exe_dir = exe_path.substr(0, slash);
    shell_link->SetWorkingDirectory(exe_dir.c_str());
  }
  shell_link->SetArguments(L"");
  shell_link->SetIconLocation(exe_path.c_str(), 0);

  ComPtr<IPropertyStore> prop_store;
  hr = shell_link.As(&prop_store);
  if (SUCCEEDED(hr) && prop_store) {
    PROPVARIANT prop_var{};
    if (SUCCEEDED(::InitPropVariantFromString(aumid.c_str(), &prop_var))) {
      prop_store->SetValue(PKEY_AppUserModel_ID, prop_var);
      ::PropVariantClear(&prop_var);
    }
    prop_store->Commit();
  }

  ComPtr<IPersistFile> persist_file;
  hr = shell_link.As(&persist_file);
  if (SUCCEEDED(hr) && persist_file) {
    persist_file->Save(shortcut_path.c_str(), TRUE);
  }
}

void CheckWindowsNotificationRegistry(const std::wstring& aumid,
                                      bool* granted,
                                      std::string* error_out) {
  DWORD toast_enabled = 1;
  DWORD size = sizeof(toast_enabled);
  if (::RegGetValueW(
          HKEY_CURRENT_USER,
          L"Software\\Microsoft\\Windows\\CurrentVersion\\PushNotifications",
          L"ToastEnabled", RRF_RT_REG_DWORD, nullptr, &toast_enabled, &size) ==
          ERROR_SUCCESS &&
      toast_enabled == 0) {
    *granted = false;
    if (error_out != nullptr) {
      *error_out = "Notifications are disabled in Windows Settings.";
    }
    return;
  }

  const std::wstring app_settings_key =
      L"Software\\Microsoft\\Windows\\CurrentVersion\\Notifications\\Settings\\" +
      aumid;
  DWORD app_enabled = 1;
  size = sizeof(app_enabled);
  if (::RegGetValueW(HKEY_CURRENT_USER, app_settings_key.c_str(), L"Enabled",
                     RRF_RT_REG_DWORD, nullptr, &app_enabled, &size) ==
          ERROR_SUCCESS &&
      app_enabled == 0) {
    *granted = false;
    if (error_out != nullptr) {
      *error_out = "Notifications are disabled for this app in Windows Settings.";
    }
    return;
  }

  *granted = true;
}

}  // namespace

NotificationService::NotificationService()
    : shared_state_(std::make_shared<ActivationSharedState>()) {}

NotificationService::~NotificationService() {
  if (shared_state_) {
    shared_state_->alive.store(false);
    shared_state_->notify_hwnd.store(nullptr);
  }
  active_toasts_.clear();
  toast_order_.clear();
  notifier_.Reset();
  if (ro_initialized_) {
    ::RoUninitialize();
    ro_initialized_ = false;
  }
}

void NotificationService::EnsureRoInitialized() {
  if (ro_attempt_done_) {
    return;
  }
  ro_attempt_done_ = true;
  const HRESULT hr = ::RoInitialize(RO_INIT_SINGLETHREADED);
  ro_initialized_ = (hr == S_OK || hr == S_FALSE);
}

void NotificationService::SetNotifyWindow(HWND hwnd) {
  if (shared_state_) {
    shared_state_->notify_hwnd.store(hwnd);
  }
}

void NotificationService::PruneDismissedToasts() {
  if (shared_state_) {
    std::vector<std::wstring> dismissed;
    {
      std::lock_guard<std::mutex> lock(shared_state_->mutex);
      dismissed.swap(shared_state_->dismissed_tags);
    }
    for (const auto& tag : dismissed) {
      active_toasts_.erase(tag);
    }
  }
  constexpr size_t kMaxActiveToasts = 64;
  while (active_toasts_.size() > kMaxActiveToasts && !toast_order_.empty()) {
    const std::wstring oldest = std::move(toast_order_.front());
    toast_order_.pop_front();
    active_toasts_.erase(oldest);
  }
  if (toast_order_.size() > kMaxActiveToasts * 4) {
    std::deque<std::wstring> compacted;
    for (const auto& t : toast_order_) {
      if (active_toasts_.find(t) != active_toasts_.end()) {
        compacted.push_back(t);
      }
    }
    toast_order_.swap(compacted);
  }
}

std::vector<NotificationActionEvent> NotificationService::TakePendingEvents() {
  PruneDismissedToasts();
  std::vector<NotificationActionEvent> out;
  if (!shared_state_) {
    return out;
  }
  std::lock_guard<std::mutex> lock(shared_state_->mutex);
  out.swap(shared_state_->events);
  return out;
}

void NotificationService::EnsureAumidRegistered() {
  if (aumid_registered_) {
    return;
  }
  aumid_registered_ = true;

  wchar_t exe_path[MAX_PATH]{};
  const DWORD path_len = ::GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
  std::wstring stem = L"App";
  if (path_len > 0 && path_len < MAX_PATH) {
    exe_path_.assign(exe_path, path_len);
    const size_t slash = exe_path_.find_last_of(L"\\/");
    if (slash != std::wstring::npos && slash > 0) {
      exe_dir_ = exe_path_.substr(0, slash);
    }
    const size_t start = (slash == std::wstring::npos) ? 0 : slash + 1;
    const size_t dot = exe_path_.find_last_of(L'.');
    const size_t end =
        (dot != std::wstring::npos && dot > start) ? dot : exe_path_.size();
    if (end > start) {
      stem = exe_path_.substr(start, end - start);
    }
  }

  aumid_ = L"Libadwaitter." + SanitizeAumidSegment(stem);
  ::SetCurrentProcessExplicitAppUserModelID(aumid_.c_str());

  std::wstring display_name =
      (stem == L"example") ? L"Adwaitter Demo" : stem;
  HWND hwnd = shared_state_ ? shared_state_->notify_hwnd.load() : nullptr;
  if (hwnd != nullptr && ::IsWindow(hwnd)) {
    wchar_t title_buf[256]{};
    const int title_len = ::GetWindowTextW(hwnd, title_buf, 256);
    if (title_len > 0) {
      std::wstring window_title(title_buf, static_cast<size_t>(title_len));
      if (window_title != L"example") {
        display_name = window_title;
      }
    }
  }

  const std::wstring reg_path =
      L"Software\\Classes\\AppUserModelId\\" + aumid_;
  HKEY key = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, reg_path.c_str(), 0, nullptr,
                        REG_OPTION_NON_VOLATILE, KEY_WRITE, nullptr, &key,
                        nullptr) == ERROR_SUCCESS) {
    const DWORD display_bytes =
        static_cast<DWORD>((display_name.size() + 1) * sizeof(wchar_t));
    ::RegSetValueExW(key, L"DisplayName", 0, REG_SZ,
                     reinterpret_cast<const BYTE*>(display_name.c_str()),
                     display_bytes);
    const DWORD show_in_settings = 1;
    ::RegSetValueExW(key, L"ShowInSettings", 0, REG_DWORD,
                     reinterpret_cast<const BYTE*>(&show_in_settings),
                     sizeof(show_in_settings));
    ::RegCloseKey(key);
  }

  RefreshAppIconRegistration();
  EnsureStartMenuShortcut(aumid_, display_name, exe_path_);
}

void NotificationService::RefreshAppIconRegistration() {
  const bool dark_mode = IsSystemDarkTheme();
  if (has_icon_theme_state_ && last_icon_dark_mode_ == dark_mode &&
      !default_icon_png_path_.empty() && FileExists(default_icon_png_path_)) {
    return;
  }
  has_icon_theme_state_ = true;
  last_icon_dark_mode_ = dark_mode;

  const std::wstring cache_dir = GetIconCacheDirectory();
  if (cache_dir.empty() || aumid_.empty()) {
    return;
  }

  std::wstring resolved_png;
  const std::wstring bundled_symbolic = FindBundledSymbolicIcon(exe_dir_);
  if (!bundled_symbolic.empty()) {
    const std::wstring tinted_path =
        cache_dir + L"\\" + aumid_ + L"_symbolic_" +
        (dark_mode ? L"dark.png" : L"light.png");
    if (RenderTintedSymbolicPng(bundled_symbolic, tinted_path, dark_mode)) {
      resolved_png = tinted_path;
    }
  }

  if (resolved_png.empty()) {
    const std::wstring app_png = cache_dir + L"\\" + aumid_ + L"_app.png";
    if (ExtractExeIconToPng(exe_path_, app_png)) {
      resolved_png = app_png;
    }
  }

  if (resolved_png.empty()) {
    return;
  }

  default_icon_png_path_ = resolved_png;
  const std::wstring reg_path =
      L"Software\\Classes\\AppUserModelId\\" + aumid_;
  HKEY key = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, reg_path.c_str(), 0, nullptr,
                        REG_OPTION_NON_VOLATILE, KEY_WRITE, nullptr, &key,
                        nullptr) == ERROR_SUCCESS) {
    const DWORD uri_bytes = static_cast<DWORD>(
        (default_icon_png_path_.size() + 1) * sizeof(wchar_t));
    ::RegSetValueExW(
        key, L"IconUri", 0, REG_SZ,
        reinterpret_cast<const BYTE*>(default_icon_png_path_.c_str()),
        uri_bytes);
    static constexpr wchar_t kTransparentBg[] = L"0";
    ::RegSetValueExW(key, L"IconBackgroundColor", 0, REG_SZ,
                     reinterpret_cast<const BYTE*>(kTransparentBg),
                     sizeof(kTransparentBg));
    ::RegCloseKey(key);
  }
}

std::wstring NotificationService::ResolveToastLogoPath(
    const std::string& icon_name) {
  if (!icon_name.empty()) {
    const std::wstring explicit_src =
        ResolveExplicitIconSource(exe_dir_, icon_name);
    if (!explicit_src.empty()) {
      if (ContainsCaseInsensitive(explicit_src, L"symbolic")) {
        const std::wstring cache_dir = GetIconCacheDirectory();
        if (!cache_dir.empty()) {
          const bool dark_mode = IsSystemDarkTheme();
          const std::wstring tinted_path =
              cache_dir + L"\\icon_" + MakeNotificationTag(icon_name) +
              (dark_mode ? L"_dark.png" : L"_light.png");
          if (RenderTintedSymbolicPng(explicit_src, tinted_path, dark_mode)) {
            return tinted_path;
          }
        }
      }
      return explicit_src;
    }
  }
  return default_icon_png_path_;
}

bool NotificationService::EnsureNotifier(std::string* error_out) {
  EnsureRoInitialized();
  EnsureAumidRegistered();
  if (notifier_) {
    return true;
  }

  ComPtr<WinUI::IToastNotificationManagerStatics> manager_statics;
  HRESULT hr = WinFound::GetActivationFactory(
      HStringReference(
          RuntimeClass_Windows_UI_Notifications_ToastNotificationManager)
          .Get(),
      &manager_statics);
  if (FAILED(hr) || !manager_statics) {
    if (error_out != nullptr) {
      *error_out = FormatHResultError(
          "Failed to acquire ToastNotificationManager", hr);
    }
    return false;
  }

  hr = manager_statics->CreateToastNotifierWithId(
      HStringReference(aumid_.c_str()).Get(), &notifier_);
  if (FAILED(hr) || !notifier_) {
    notifier_.Reset();
    if (error_out != nullptr) {
      *error_out =
          FormatHResultError("Failed to create Windows ToastNotifier", hr);
    }
    return false;
  }

  return true;
}

bool NotificationService::CheckNotificationPermission(bool* granted,
                                                      std::string* error_out) {
  if (granted == nullptr) {
    return false;
  }
  *granted = false;
  if (!EnsureNotifier(error_out)) {
    return false;
  }

  WinUI::NotificationSetting setting = WinUI::NotificationSetting_Enabled;
  const HRESULT hr = notifier_->get_Setting(&setting);
  if (hr == HRESULT_FROM_WIN32(ERROR_NOT_FOUND)) {
    CheckWindowsNotificationRegistry(aumid_, granted, error_out);
    return true;
  }
  if (FAILED(hr)) {
    if (error_out != nullptr) {
      *error_out =
          FormatHResultError("Failed to query notification setting", hr);
    }
    return false;
  }

  if (setting == WinUI::NotificationSetting_Enabled) {
    *granted = true;
    return true;
  }

  *granted = false;
  if (error_out != nullptr) {
    *error_out = "Notifications are disabled in Windows Settings.";
  }
  return true;
}

bool NotificationService::SendNotification(const NotificationRequest& request,
                                           std::string* error_out) {
  if (!EnsureNotifier(error_out)) {
    return false;
  }
  PruneDismissedToasts();
  RefreshAppIconRegistration();

  const std::wstring logo_path = ResolveToastLogoPath(request.icon_name);
  const std::wstring xml = BuildToastXml(request, logo_path);
  ComPtr<IInspectable> doc_inspectable;
  HRESULT hr = WinFound::ActivateInstance(
      HStringReference(RuntimeClass_Windows_Data_Xml_Dom_XmlDocument).Get(),
      &doc_inspectable);
  if (FAILED(hr) || !doc_inspectable) {
    if (error_out != nullptr) {
      *error_out = FormatHResultError("Failed to create XmlDocument", hr);
    }
    return false;
  }

  ComPtr<WinXml::IXmlDocument> xml_doc;
  hr = doc_inspectable.As(&xml_doc);
  if (FAILED(hr) || !xml_doc) {
    if (error_out != nullptr) {
      *error_out = FormatHResultError("Failed to query IXmlDocument", hr);
    }
    return false;
  }

  ComPtr<WinXml::IXmlDocumentIO> xml_io;
  hr = xml_doc.As(&xml_io);
  if (FAILED(hr) || !xml_io) {
    if (error_out != nullptr) {
      *error_out = FormatHResultError("Failed to query IXmlDocumentIO", hr);
    }
    return false;
  }

  hr = xml_io->LoadXml(HStringReference(xml.c_str()).Get());
  if (FAILED(hr)) {
    if (error_out != nullptr) {
      *error_out = FormatHResultError("Failed to parse Toast XML", hr);
    }
    return false;
  }

  ComPtr<WinUI::IToastNotificationFactory> toast_factory;
  hr = WinFound::GetActivationFactory(
      HStringReference(
          RuntimeClass_Windows_UI_Notifications_ToastNotification)
          .Get(),
      &toast_factory);
  if (FAILED(hr) || !toast_factory) {
    if (error_out != nullptr) {
      *error_out =
          FormatHResultError("Failed to acquire IToastNotificationFactory", hr);
    }
    return false;
  }

  ComPtr<WinUI::IToastNotification> toast;
  hr = toast_factory->CreateToastNotification(xml_doc.Get(), &toast);
  if (FAILED(hr) || !toast) {
    if (error_out != nullptr) {
      *error_out =
          FormatHResultError("Failed to create ToastNotification", hr);
    }
    return false;
  }

  const std::string notif_id = request.id.empty() ? "default" : request.id;
  const std::wstring tag = MakeNotificationTag(notif_id);
  ComPtr<WinUI::IToastNotification2> toast2;
  if (SUCCEEDED(toast.As(&toast2)) && toast2) {
    toast2->put_Tag(HStringReference(tag.c_str()).Get());
    toast2->put_Group(HStringReference(L"libadwaitter").Get());
  }

  using ActivatedHandler =
      WinFound::ITypedEventHandler<WinUI::ToastNotification*, IInspectable*>;
  using DismissedHandler =
      WinFound::ITypedEventHandler<WinUI::ToastNotification*,
                                   WinUI::ToastDismissedEventArgs*>;
  using FailedHandler =
      WinFound::ITypedEventHandler<WinUI::ToastNotification*,
                                   WinUI::ToastFailedEventArgs*>;
  EventRegistrationToken token{};
  auto state = shared_state_;
  const std::string payload = request.payload;

  auto callback = Callback<ActivatedHandler>(
      [state, notif_id, payload](WinUI::IToastNotification*,
                                 IInspectable* args) -> HRESULT {
        if (!state || !state->alive.load()) {
          return S_OK;
        }
        std::string action_id;
        if (args != nullptr) {
          ComPtr<WinUI::IToastActivatedEventArgs> activated_args;
          if (SUCCEEDED(args->QueryInterface(IID_PPV_ARGS(&activated_args))) &&
              activated_args) {
            HString raw_args;
            if (SUCCEEDED(activated_args->get_Arguments(
                    raw_args.GetAddressOf()))) {
              unsigned int len = 0;
              const wchar_t* buf = raw_args.GetRawBuffer(&len);
              if (buf != nullptr && len > 0) {
                const std::string arg_utf8 =
                    WideToUtf8(std::wstring(buf, static_cast<size_t>(len)));
                constexpr char kActionPrefix[] = "action:";
                constexpr size_t kPrefixLen = sizeof(kActionPrefix) - 1;
                if (arg_utf8.compare(0, kPrefixLen, kActionPrefix) == 0) {
                  action_id = arg_utf8.substr(kPrefixLen);
                }
              }
            }
          }
        }
        {
          std::lock_guard<std::mutex> lock(state->mutex);
          state->events.push_back(
              NotificationActionEvent{notif_id, action_id, payload});
        }
        HWND hwnd = state->notify_hwnd.load();
        if (hwnd != nullptr && ::IsWindow(hwnd)) {
          ::PostMessageW(hwnd, kNotificationActionMessage, 0, 0);
        }
        return S_OK;
      });

  if (callback) {
    toast->add_Activated(callback.Get(), &token);
  }

  auto dismissed_cb = Callback<DismissedHandler>(
      [state, tag](WinUI::IToastNotification*,
                   WinUI::IToastDismissedEventArgs*) -> HRESULT {
        if (!state || !state->alive.load()) {
          return S_OK;
        }
        {
          std::lock_guard<std::mutex> lock(state->mutex);
          state->dismissed_tags.push_back(tag);
        }
        HWND hwnd = state->notify_hwnd.load();
        if (hwnd != nullptr && ::IsWindow(hwnd)) {
          ::PostMessageW(hwnd, kNotificationActionMessage, 0, 0);
        }
        return S_OK;
      });
  if (dismissed_cb) {
    EventRegistrationToken dismissed_token{};
    toast->add_Dismissed(dismissed_cb.Get(), &dismissed_token);
  }

  auto failed_cb = Callback<FailedHandler>(
      [state, tag](WinUI::IToastNotification*,
                   WinUI::IToastFailedEventArgs*) -> HRESULT {
        if (!state || !state->alive.load()) {
          return S_OK;
        }
        {
          std::lock_guard<std::mutex> lock(state->mutex);
          state->dismissed_tags.push_back(tag);
        }
        HWND hwnd = state->notify_hwnd.load();
        if (hwnd != nullptr && ::IsWindow(hwnd)) {
          ::PostMessageW(hwnd, kNotificationActionMessage, 0, 0);
        }
        return S_OK;
      });
  if (failed_cb) {
    EventRegistrationToken failed_token{};
    toast->add_Failed(failed_cb.Get(), &failed_token);
  }

  active_toasts_[tag] = toast;
  toast_order_.push_back(tag);
  hr = notifier_->Show(toast.Get());
  if (FAILED(hr)) {
    active_toasts_.erase(tag);
    if (error_out != nullptr) {
      *error_out = FormatHResultError("Failed to display Toast notification", hr);
    }
    return false;
  }
  PruneDismissedToasts();

  return true;
}

bool NotificationService::WithdrawNotification(const std::string& id,
                                               std::string* error_out) {
  EnsureRoInitialized();
  EnsureAumidRegistered();
  const std::string notif_id = id.empty() ? "default" : id;
  const std::wstring tag = MakeNotificationTag(notif_id);
  active_toasts_.erase(tag);

  ComPtr<WinUI::IToastNotificationManagerStatics2> manager_statics2;
  HRESULT hr = WinFound::GetActivationFactory(
      HStringReference(
          RuntimeClass_Windows_UI_Notifications_ToastNotificationManager)
          .Get(),
      &manager_statics2);
  if (FAILED(hr) || !manager_statics2) {
    if (error_out != nullptr) {
      *error_out = FormatHResultError(
          "Failed to acquire ToastNotificationManagerStatics2", hr);
    }
    return false;
  }

  ComPtr<WinUI::IToastNotificationHistory> history;
  hr = manager_statics2->get_History(&history);
  if (FAILED(hr) || !history) {
    if (error_out != nullptr) {
      *error_out =
          FormatHResultError("Failed to acquire ToastNotificationHistory", hr);
    }
    return false;
  }

  hr = history->RemoveGroupedTagWithId(
      HStringReference(tag.c_str()).Get(),
      HStringReference(L"libadwaitter").Get(),
      HStringReference(aumid_.c_str()).Get());
  if (FAILED(hr)) {
    if (error_out != nullptr) {
      *error_out =
          FormatHResultError("Failed to withdraw Toast notification", hr);
    }
    return false;
  }

  return true;
}

}  // namespace libadwaitter
