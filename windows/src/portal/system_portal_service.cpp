#include "portal/system_portal_service.h"

#pragma warning(push)
#pragma warning(disable : 4265 4458)
#include <shellapi.h>
#include <shobjidl.h>
#include <wincodec.h>
#include <wrl/client.h>
#pragma warning(pop)

#include <algorithm>
#include <atomic>
#include <cstdint>
#include <cstdio>
#include <cwchar>
#include <cwctype>

#include "common/portal_result.h"

namespace libadwaitter {

namespace {

using Microsoft::WRL::ComPtr;

std::atomic<uint64_t> g_screenshot_seq{1};

struct ScopedStaCom {
  bool uninit = false;
  ScopedStaCom() {
    const HRESULT hr = ::CoInitializeEx(
        nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
    uninit = (hr == S_OK || hr == S_FALSE);
  }
  ~ScopedStaCom() {
    if (uninit) {
      ::CoUninitialize();
    }
  }
};

constexpr wchar_t kRunRegistrySubkey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kWebcamConsentSubkey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\CapabilityAccessManager\\ConsentStore\\webcam";
constexpr wchar_t kWebcamNonPackagedSubkey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\CapabilityAccessManager\\ConsentStore\\webcam\\NonPackaged";

std::string FormatWin32Error(const char* prefix, DWORD code) {
  char buf[128]{};
  std::snprintf(buf, sizeof(buf), "%s (error %lu).", prefix,
                static_cast<unsigned long>(code));
  return std::string(buf);
}

std::string FormatHResultError(const char* prefix, HRESULT hr) {
  char buf[128]{};
  std::snprintf(buf, sizeof(buf), "%s (HRESULT 0x%08lX).", prefix,
                static_cast<unsigned long>(hr));
  return std::string(buf);
}

std::wstring GetExecutablePath() {
  wchar_t buffer[MAX_PATH]{};
  const DWORD len = ::GetModuleFileNameW(nullptr, buffer, MAX_PATH);
  if (len == 0 || len >= MAX_PATH) {
    return std::wstring();
  }
  return std::wstring(buffer, len);
}

std::wstring BuildAutostartValueName(const std::wstring& exe_path) {
  const size_t slash = exe_path.find_last_of(L"\\/");
  std::wstring name =
      (slash == std::wstring::npos) ? exe_path : exe_path.substr(slash + 1);
  const size_t dot = name.find_last_of(L'.');
  if (dot != std::wstring::npos) {
    name.resize(dot);
  }
  if (name.empty()) {
    return L"LibadwaitterApp";
  }
  return L"Libadwaitter_" + name;
}

bool IsConsentStoreKeyDenied(HKEY root, const wchar_t* subkey) {
  wchar_t value[64]{};
  DWORD size = sizeof(value);
  const LSTATUS status = ::RegGetValueW(
      root, subkey, L"Value", RRF_RT_REG_SZ, nullptr, value, &size);
  if (status != ERROR_SUCCESS) {
    return false;
  }
  return ::_wcsicmp(value, L"Deny") == 0;
}

bool IsConsentStoreDenied(HKEY root) {
  return IsConsentStoreKeyDenied(root, kWebcamConsentSubkey) ||
         IsConsentStoreKeyDenied(root, kWebcamNonPackagedSubkey);
}

bool IsHexDigit(char ch, uint8_t* out) {
  if (ch >= '0' && ch <= '9') {
    *out = static_cast<uint8_t>(ch - '0');
    return true;
  }
  if (ch >= 'a' && ch <= 'f') {
    *out = static_cast<uint8_t>(10 + (ch - 'a'));
    return true;
  }
  if (ch >= 'A' && ch <= 'F') {
    *out = static_cast<uint8_t>(10 + (ch - 'A'));
    return true;
  }
  return false;
}

bool PercentDecodeUtf8Strict(const std::string& input, std::string* out_decoded) {
  if (out_decoded == nullptr) return false;
  std::string out;
  out.reserve(input.size());
  for (size_t i = 0; i < input.size(); ++i) {
    if (input[i] == '\0') {
      return false;
    }
    if (input[i] == '%' && i + 2 < input.size()) {
      uint8_t hi = 0;
      uint8_t lo = 0;
      if (IsHexDigit(input[i + 1], &hi) && IsHexDigit(input[i + 2], &lo)) {
        const uint8_t byte = static_cast<uint8_t>((hi << 4) | lo);
        if (byte == 0) {
          return false;
        }
        out.push_back(static_cast<char>(byte));
        i += 2;
        continue;
      }
    }
    out.push_back(input[i]);
  }
  *out_decoded = std::move(out);
  return true;
}

bool IsBlockedExecutableExtension(const std::wstring& path) {
  std::wstring lower = path;
  while (!lower.empty() && (lower.back() == L' ' || lower.back() == L'.')) {
    lower.pop_back();
  }
  std::transform(lower.begin(), lower.end(), lower.begin(),
                 [](wchar_t c) { return static_cast<wchar_t>(::towlower(c)); });
  static constexpr const wchar_t* kBlockedExts[] = {
      L".exe", L".com", L".bat", L".cmd", L".ps1", L".vbs", L".vbe",
      L".js",  L".jse", L".wsf", L".wsh", L".msi", L".msp", L".scr",
      L".pif", L".hta", L".cpl", L".msc", L".lnk", L".reg", L".jar",
  };
  for (const wchar_t* ext : kBlockedExts) {
    const size_t elen = std::wcslen(ext);
    if (lower.size() >= elen &&
        lower.compare(lower.size() - elen, elen, ext) == 0) {
      return true;
    }
  }
  return false;
}

bool HasAllowedExternalUriScheme(const std::string& uri) {
  const size_t colon = uri.find(':');
  if (colon == std::string::npos || colon == 0) {
    return false;
  }
  std::string scheme = uri.substr(0, colon);
  std::transform(scheme.begin(), scheme.end(), scheme.begin(),
                 [](unsigned char c) {
                   return static_cast<char>(c >= 'A' && c <= 'Z' ? c + 32 : c);
                 });
  return scheme == "http" || scheme == "https" || scheme == "mailto" ||
         scheme == "tel" || scheme == "ms-settings";
}

bool TryLocalFileUriToWindowsPath(const std::string& uri,
                                  std::wstring* path_out,
                                  std::string* error_out) {
  if (path_out == nullptr || uri.size() < 7) {
    return false;
  }
  std::string scheme = uri.substr(0, 7);
  std::transform(scheme.begin(), scheme.end(), scheme.begin(),
                 [](unsigned char c) {
                   return static_cast<char>(c >= 'A' && c <= 'Z' ? c + 32 : c);
                 });
  if (scheme != "file://") {
    return false;
  }

  std::string rest;
  if (!PercentDecodeUtf8Strict(uri.substr(7), &rest)) {
    if (error_out) *error_out = "Invalid percent-encoded NUL byte in file URI.";
    return false;
  }
  if (rest.size() >= 10) {
    std::string host = rest.substr(0, 10);
    std::transform(host.begin(), host.end(), host.begin(),
                   [](unsigned char c) {
                     return static_cast<char>(c >= 'A' && c <= 'Z' ? c + 32
                                                                   : c);
                   });
    if (host == "localhost/") {
      rest = rest.substr(9);
    }
  }

  // Only allow local drive paths (file:///C:/...); block remote UNC/SMB shares.
  if (rest.size() < 3 || rest[0] != '/' ||
      !((rest[1] >= 'A' && rest[1] <= 'Z') ||
        (rest[1] >= 'a' && rest[1] <= 'z')) ||
      rest[2] != ':') {
    if (error_out) {
      *error_out = "Refusing remote UNC or non-local file URI.";
    }
    return false;
  }
  rest = rest.substr(1);
  std::replace(rest.begin(), rest.end(), '/', '\\');
  const std::wstring wide = Utf8ToWide(rest);
  if (wide.empty()) {
    if (error_out) *error_out = "Failed to encode file URI path.";
    return false;
  }
  if (IsBlockedExecutableExtension(wide)) {
    if (error_out) {
      *error_out = "Refusing to execute local executable via openUri.";
    }
    return false;
  }
  *path_out = wide;
  return true;
}

std::string WindowsPathToFileUri(const std::wstring& path) {
  std::wstring normalized = path;
  std::replace(normalized.begin(), normalized.end(), L'\\', L'/');
  const std::string utf8 = WideToUtf8(normalized);
  if (utf8.empty()) {
    return std::string();
  }
  static constexpr char kHex[] = "0123456789ABCDEF";
  std::string encoded;
  encoded.reserve(utf8.size() + 16);
  for (size_t i = 0; i < utf8.size(); ++i) {
    const unsigned char c = static_cast<unsigned char>(utf8[i]);
    const bool is_unreserved =
        (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
        (c >= '0' && c <= '9') || c == '-' || c == '.' || c == '_' ||
        c == '~' || c == '/' || (c == ':' && i == 1);
    if (is_unreserved) {
      encoded.push_back(static_cast<char>(c));
    } else {
      encoded.push_back('%');
      encoded.push_back(kHex[(c >> 4) & 0x0F]);
      encoded.push_back(kHex[c & 0x0F]);
    }
  }
  if (!encoded.empty() && encoded.front() == '/') {
    return "file://" + encoded;
  }
  return "file:///" + encoded;
}

bool SaveBgrBitmapAsPng(int width,
                        int height,
                        UINT stride,
                        const BYTE* pixels,
                        const std::wstring& output_path,
                        std::string* error_out) {
  ScopedStaCom com;
  ComPtr<IWICImagingFactory> factory;
  HRESULT hr = ::CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                                  CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(&factory));
  if (FAILED(hr) || !factory) {
    if (error_out) {
      *error_out =
          FormatHResultError("Failed to initialize WIC imaging factory", hr);
    }
    return false;
  }

  const UINT buffer_size = stride * static_cast<UINT>(height);
  ComPtr<IWICBitmap> src_bitmap;
  hr = factory->CreateBitmapFromMemory(
      static_cast<UINT>(width), static_cast<UINT>(height),
      GUID_WICPixelFormat32bppBGR, stride, buffer_size,
      const_cast<BYTE*>(pixels), &src_bitmap);
  if (FAILED(hr) || !src_bitmap) {
    if (error_out) {
      *error_out = FormatHResultError("Failed to wrap screenshot bitmap", hr);
    }
    return false;
  }

  ComPtr<IWICStream> stream;
  hr = factory->CreateStream(&stream);
  if (FAILED(hr) || !stream) {
    if (error_out) {
      *error_out = FormatHResultError("Failed to create WIC stream", hr);
    }
    return false;
  }

  hr = stream->InitializeFromFilename(output_path.c_str(), GENERIC_WRITE);
  if (FAILED(hr)) {
    if (error_out) {
      *error_out = FormatHResultError("Failed to open screenshot file", hr);
    }
    return false;
  }

  ComPtr<IWICBitmapEncoder> encoder;
  hr = factory->CreateEncoder(GUID_ContainerFormatPng, nullptr, &encoder);
  if (FAILED(hr) || !encoder) {
    if (error_out) {
      *error_out = FormatHResultError("Failed to create PNG encoder", hr);
    }
    return false;
  }

  hr = encoder->Initialize(stream.Get(), WICBitmapEncoderNoCache);
  if (FAILED(hr)) {
    if (error_out) {
      *error_out = FormatHResultError("Failed to initialize PNG encoder", hr);
    }
    return false;
  }

  ComPtr<IWICBitmapFrameEncode> frame;
  hr = encoder->CreateNewFrame(&frame, nullptr);
  if (FAILED(hr) || !frame) {
    if (error_out) {
      *error_out = FormatHResultError("Failed to create PNG frame", hr);
    }
    return false;
  }

  hr = frame->Initialize(nullptr);
  if (SUCCEEDED(hr)) {
    hr = frame->SetSize(static_cast<UINT>(width), static_cast<UINT>(height));
  }
  WICPixelFormatGUID target_format = GUID_WICPixelFormat24bppBGR;
  if (SUCCEEDED(hr)) {
    hr = frame->SetPixelFormat(&target_format);
  }
  if (SUCCEEDED(hr)) {
    ComPtr<IWICFormatConverter> converter;
    hr = factory->CreateFormatConverter(&converter);
    if (SUCCEEDED(hr) && converter) {
      hr = converter->Initialize(src_bitmap.Get(), target_format,
                                 WICBitmapDitherTypeNone, nullptr, 0.0,
                                 WICBitmapPaletteTypeCustom);
    }
    if (SUCCEEDED(hr) && converter) {
      hr = frame->WriteSource(converter.Get(), nullptr);
    }
  }
  if (SUCCEEDED(hr)) {
    hr = frame->Commit();
  }
  if (SUCCEEDED(hr)) {
    hr = encoder->Commit();
  }
  if (FAILED(hr)) {
    if (error_out) {
      *error_out = FormatHResultError("Failed to write screenshot PNG", hr);
    }
    return false;
  }
  return true;
}

bool TryGetShellItemFilePath(IShellItem* item, std::string* path_out) {
  if (item == nullptr || path_out == nullptr) {
    return false;
  }
  PWSTR raw_path = nullptr;
  const HRESULT hr = item->GetDisplayName(SIGDN_FILESYSPATH, &raw_path);
  if (FAILED(hr) || raw_path == nullptr) {
    return false;
  }
  *path_out = WideToUtf8(std::wstring(raw_path));
  ::CoTaskMemFree(raw_path);
  return !path_out->empty();
}

}  // namespace

SystemPortalService::~SystemPortalService() {
  ClearInhibits(nullptr);
}

bool SystemPortalService::OpenUri(HWND owner,
                                  const std::string& uri,
                                  std::string* error_out) {
  if (uri.empty() || uri.find('\0') != std::string::npos) {
    if (error_out) {
      *error_out = "URI must not be empty.";
    }
    return false;
  }

  std::wstring wide_target;
  if (uri.size() >= 7 && _strnicmp(uri.c_str(), "file://", 7) == 0) {
    if (!TryLocalFileUriToWindowsPath(uri, &wide_target, error_out)) {
      return false;
    }
  } else if (HasAllowedExternalUriScheme(uri)) {
    wide_target = Utf8ToWide(uri);
  } else {
    if (error_out) {
      *error_out = "Unsupported or disallowed URI scheme.";
    }
    return false;
  }
  if (wide_target.empty()) {
    if (error_out) {
      *error_out = "Failed to encode URI as UTF-16.";
    }
    return false;
  }

  HINSTANCE result = ::ShellExecuteW(owner, L"open", wide_target.c_str(),
                                     nullptr, nullptr, SW_SHOWNORMAL);
  INT_PTR code = reinterpret_cast<INT_PTR>(result);
  if (code <= 32) {
    result = ::ShellExecuteW(owner, nullptr, wide_target.c_str(), nullptr,
                             nullptr, SW_SHOWNORMAL);
    code = reinterpret_cast<INT_PTR>(result);
  }
  if (code <= 32) {
    if (error_out) {
      *error_out = FormatWin32Error("ShellExecuteW failed to open URI",
                                    static_cast<DWORD>(code));
    }
    return false;
  }
  return true;
}

PortalDialogStatus SystemPortalService::OpenFiles(
    HWND owner,
    const std::string& title,
    bool multiple,
    bool directory,
    std::vector<std::string>* paths_out,
    std::string* error_out) {
  if (paths_out == nullptr) {
    return PortalDialogStatus::kError;
  }
  paths_out->clear();
  ScopedStaCom com;

  ComPtr<IFileOpenDialog> dialog;
  HRESULT hr = ::CoCreateInstance(CLSID_FileOpenDialog, nullptr,
                                  CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(&dialog));
  if (FAILED(hr) || !dialog) {
    if (error_out) {
      *error_out = FormatHResultError("Failed to create IFileOpenDialog", hr);
    }
    return PortalDialogStatus::kError;
  }

  DWORD options = 0;
  if (SUCCEEDED(dialog->GetOptions(&options))) {
    options |= FOS_FORCEFILESYSTEM;
    if (multiple) {
      options |= FOS_ALLOWMULTISELECT;
    }
    if (directory) {
      options |= FOS_PICKFOLDERS;
    }
    dialog->SetOptions(options);
  }

  if (!title.empty()) {
    dialog->SetTitle(Utf8ToWide(title).c_str());
  }

  hr = dialog->Show(owner);
  if (hr == HRESULT_FROM_WIN32(ERROR_CANCELLED)) {
    return PortalDialogStatus::kCancelled;
  }
  if (FAILED(hr)) {
    if (error_out) {
      *error_out = FormatHResultError("File open dialog failed", hr);
    }
    return PortalDialogStatus::kError;
  }

  ComPtr<IShellItemArray> results;
  hr = dialog->GetResults(&results);
  if (FAILED(hr) || !results) {
    if (error_out) {
      *error_out = FormatHResultError("Failed to read selected items", hr);
    }
    return PortalDialogStatus::kError;
  }

  DWORD count = 0;
  results->GetCount(&count);
  paths_out->reserve(count);
  for (DWORD i = 0; i < count; ++i) {
    ComPtr<IShellItem> item;
    if (SUCCEEDED(results->GetItemAt(i, &item)) && item) {
      std::string path;
      if (TryGetShellItemFilePath(item.Get(), &path)) {
        paths_out->push_back(std::move(path));
      }
    }
  }
  return PortalDialogStatus::kGranted;
}

PortalDialogStatus SystemPortalService::SaveFile(HWND owner,
                                                 const std::string& title,
                                                 const std::string& current_name,
                                                 std::string* path_out,
                                                 std::string* error_out) {
  if (path_out == nullptr) {
    return PortalDialogStatus::kError;
  }
  path_out->clear();
  ScopedStaCom com;

  ComPtr<IFileSaveDialog> dialog;
  HRESULT hr = ::CoCreateInstance(CLSID_FileSaveDialog, nullptr,
                                  CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(&dialog));
  if (FAILED(hr) || !dialog) {
    if (error_out) {
      *error_out = FormatHResultError("Failed to create IFileSaveDialog", hr);
    }
    return PortalDialogStatus::kError;
  }

  DWORD options = 0;
  if (SUCCEEDED(dialog->GetOptions(&options))) {
    options |= FOS_FORCEFILESYSTEM | FOS_OVERWRITEPROMPT;
    dialog->SetOptions(options);
  }

  if (!title.empty()) {
    dialog->SetTitle(Utf8ToWide(title).c_str());
  }
  if (!current_name.empty()) {
    dialog->SetFileName(Utf8ToWide(current_name).c_str());
  }

  hr = dialog->Show(owner);
  if (hr == HRESULT_FROM_WIN32(ERROR_CANCELLED)) {
    return PortalDialogStatus::kCancelled;
  }
  if (FAILED(hr)) {
    if (error_out) {
      *error_out = FormatHResultError("Save file dialog failed", hr);
    }
    return PortalDialogStatus::kError;
  }

  ComPtr<IShellItem> item;
  hr = dialog->GetResult(&item);
  if (FAILED(hr) || !item || !TryGetShellItemFilePath(item.Get(), path_out)) {
    if (error_out) {
      *error_out = FormatHResultError("Failed to resolve save file path", hr);
    }
    return PortalDialogStatus::kError;
  }
  return PortalDialogStatus::kGranted;
}

bool SystemPortalService::RequestBackground(bool autostart,
                                            std::string* error_out) {
  const std::wstring exe_path = GetExecutablePath();
  if (exe_path.empty()) {
    if (error_out) {
      *error_out = "Unable to resolve application executable path.";
    }
    return false;
  }
  const std::wstring value_name = BuildAutostartValueName(exe_path);

  HKEY key = nullptr;
  LSTATUS status = ::RegCreateKeyExW(
      HKEY_CURRENT_USER, kRunRegistrySubkey, 0, nullptr,
      REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, nullptr, &key, nullptr);
  if (status != ERROR_SUCCESS) {
    if (error_out) {
      *error_out = FormatWin32Error("Failed to open HKCU Run key",
                                    static_cast<DWORD>(status));
    }
    return false;
  }

  if (autostart) {
    const std::wstring cmd = L"\"" + exe_path + L"\"";
    const DWORD byte_len =
        static_cast<DWORD>((cmd.size() + 1) * sizeof(wchar_t));
    status = ::RegSetValueExW(key, value_name.c_str(), 0, REG_SZ,
                              reinterpret_cast<const BYTE*>(cmd.c_str()),
                              byte_len);
  } else {
    status = ::RegDeleteValueW(key, value_name.c_str());
    if (status == ERROR_FILE_NOT_FOUND) {
      status = ERROR_SUCCESS;
    }
  }
  ::RegCloseKey(key);

  if (status != ERROR_SUCCESS) {
    if (error_out) {
      *error_out = FormatWin32Error("Failed to update autostart setting",
                                    static_cast<DWORD>(status));
    }
    return false;
  }
  return true;
}

bool SystemPortalService::CheckCameraPermission(bool* granted_out,
                                                std::string* error_out) {
  if (granted_out == nullptr) {
    return false;
  }
  if (error_out) {
    error_out->clear();
  }
  const bool denied = IsConsentStoreDenied(HKEY_CURRENT_USER) ||
                      IsConsentStoreDenied(HKEY_LOCAL_MACHINE);
  *granted_out = !denied;
  if (denied && error_out) {
    *error_out =
        "Camera access is disabled in Windows Privacy & Security settings.";
  }
  return true;
}

PortalDialogStatus SystemPortalService::TakeScreenshot(
    HWND owner,
    bool interactive,
    std::string* uri_out,
    std::string* error_out) {
  if (uri_out == nullptr) {
    return PortalDialogStatus::kError;
  }
  uri_out->clear();

  if (interactive) {
    const int choice = ::MessageBoxW(
        owner,
        L"Allow this application to capture a screenshot of your screen?",
        L"Take Screenshot", MB_OKCANCEL | MB_ICONQUESTION);
    if (choice != IDOK) {
      return PortalDialogStatus::kCancelled;
    }
  }

  int left = ::GetSystemMetrics(SM_XVIRTUALSCREEN);
  int top = ::GetSystemMetrics(SM_YVIRTUALSCREEN);
  int width = ::GetSystemMetrics(SM_CXVIRTUALSCREEN);
  int height = ::GetSystemMetrics(SM_CYVIRTUALSCREEN);
  if (width <= 0 || height <= 0) {
    left = 0;
    top = 0;
    width = ::GetSystemMetrics(SM_CXSCREEN);
    height = ::GetSystemMetrics(SM_CYSCREEN);
  }
  if (width <= 0 || height <= 0) {
    if (error_out) {
      *error_out = "Unable to query desktop screen dimensions.";
    }
    return PortalDialogStatus::kError;
  }

  HDC screen_dc = ::GetDC(nullptr);
  if (screen_dc == nullptr) {
    if (error_out) {
      *error_out = "GetDC failed for screen capture.";
    }
    return PortalDialogStatus::kError;
  }
  HDC mem_dc = ::CreateCompatibleDC(screen_dc);
  if (mem_dc == nullptr) {
    ::ReleaseDC(nullptr, screen_dc);
    if (error_out) {
      *error_out = "CreateCompatibleDC failed for screen capture.";
    }
    return PortalDialogStatus::kError;
  }

  BITMAPINFO bi{};
  bi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bi.bmiHeader.biWidth = width;
  bi.bmiHeader.biHeight = -height;  // Top-down DIB.
  bi.bmiHeader.biPlanes = 1;
  bi.bmiHeader.biBitCount = 32;
  bi.bmiHeader.biCompression = BI_RGB;

  void* bits = nullptr;
  HBITMAP dib = ::CreateDIBSection(mem_dc, &bi, DIB_RGB_COLORS, &bits, nullptr,
                                   0);
  if (dib == nullptr || bits == nullptr) {
    if (dib != nullptr) {
      ::DeleteObject(dib);
    }
    ::DeleteDC(mem_dc);
    ::ReleaseDC(nullptr, screen_dc);
    if (error_out) {
      *error_out = "CreateDIBSection failed for screen capture.";
    }
    return PortalDialogStatus::kError;
  }

  HGDIOBJ old_obj = ::SelectObject(mem_dc, dib);
  const BOOL blt_ok = ::BitBlt(mem_dc, 0, 0, width, height, screen_dc, left,
                               top, SRCCOPY | CAPTUREBLT);
  ::GdiFlush();
  ::SelectObject(mem_dc, old_obj);
  ::DeleteDC(mem_dc);
  ::ReleaseDC(nullptr, screen_dc);

  if (blt_ok == FALSE) {
    ::DeleteObject(dib);
    if (error_out) {
      *error_out =
          FormatWin32Error("BitBlt screen capture failed", ::GetLastError());
    }
    return PortalDialogStatus::kError;
  }

  wchar_t temp_dir[MAX_PATH]{};
  const DWORD temp_len = ::GetTempPathW(MAX_PATH, temp_dir);
  if (temp_len == 0 || temp_len >= MAX_PATH) {
    ::DeleteObject(dib);
    if (error_out) {
      *error_out = "GetTempPathW failed for screenshot output.";
    }
    return PortalDialogStatus::kError;
  }

  wchar_t filename[128]{};
  const uint64_t seq = g_screenshot_seq.fetch_add(1);
  std::swprintf(filename, 128, L"libadwaitter_screenshot_%lu_%llu_%llu.png",
                static_cast<unsigned long>(::GetCurrentProcessId()),
                static_cast<unsigned long long>(::GetTickCount64()),
                static_cast<unsigned long long>(seq));
  const std::wstring output_path = std::wstring(temp_dir) + filename;

  const UINT stride = static_cast<UINT>(width * 4);
  const bool saved =
      SaveBgrBitmapAsPng(width, height, stride, static_cast<const BYTE*>(bits),
                         output_path, error_out);
  ::DeleteObject(dib);

  if (!saved) {
    return PortalDialogStatus::kError;
  }

  *uri_out = WindowsPathToFileUri(output_path);
  return !uri_out->empty() ? PortalDialogStatus::kGranted
                           : PortalDialogStatus::kError;
}

std::string SystemPortalService::Inhibit(HWND owner,
                                         const std::string& reason,
                                         bool idle,
                                         bool suspend,
                                         bool logout) {
  const std::string handle =
      "inhibit_" + std::to_string(next_inhibit_id_++);
  InhibitEntry entry;
  entry.idle = idle;
  entry.suspend = suspend;
  entry.logout = logout;
  entry.reason =
      reason.empty() ? L"Application activity in progress" : Utf8ToWide(reason);
  inhibits_[handle] = std::move(entry);
  ApplyInhibitState(owner);
  return handle;
}

bool SystemPortalService::Uninhibit(HWND owner, const std::string& handle) {
  const auto it = inhibits_.find(handle);
  if (it == inhibits_.end()) {
    return false;
  }
  inhibits_.erase(it);
  ApplyInhibitState(owner);
  return true;
}

void SystemPortalService::ClearInhibits(HWND owner) {
  inhibits_.clear();
  ApplyInhibitState(owner);
}

void SystemPortalService::ApplyInhibitState(HWND owner) {
  EXECUTION_STATE flags = ES_CONTINUOUS;
  bool want_logout_block = false;
  std::wstring logout_reason;

  for (const auto& kv : inhibits_) {
    if (kv.second.idle) {
      flags |= ES_DISPLAY_REQUIRED;
    }
    if (kv.second.suspend) {
      flags |= ES_SYSTEM_REQUIRED;
    }
    if (kv.second.logout && !want_logout_block) {
      want_logout_block = true;
      logout_reason = kv.second.reason;
    }
  }

  ::SetThreadExecutionState(flags);

  if (owner != nullptr && ::IsWindow(owner) != FALSE) {
    if (want_logout_block) {
      if (::ShutdownBlockReasonCreate(owner, logout_reason.c_str()) != FALSE) {
        shutdown_blocked_ = true;
      }
    } else if (shutdown_blocked_) {
      ::ShutdownBlockReasonDestroy(owner);
      shutdown_blocked_ = false;
    }
  } else if (!want_logout_block) {
    shutdown_blocked_ = false;
  }
}

}  // namespace libadwaitter
