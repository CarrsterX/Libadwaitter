#include "tray/tray_bridge.h"

#include <flutter/standard_method_codec.h>

#pragma warning(push)
#pragma warning(disable : 4265 4458)
#include <shellapi.h>
#include <wincodec.h>
#include <wrl/client.h>
#pragma warning(pop)

#include <algorithm>
#include <cstdint>
#include <cstring>
#include <cwchar>
#include <utility>

#include "common/portal_result.h"
#include "common/win32_utils.h"

namespace libadwaitter {

namespace {

using Microsoft::WRL::ComPtr;

constexpr UINT kTrayIconId = 1;
constexpr UINT kTrayCallbackMessage = WM_APP + 0x410;
constexpr UINT kMenuCommandBase = 1000;

bool FileExists(const std::wstring& path) {
  if (path.empty()) {
    return false;
  }
  const DWORD attrs = ::GetFileAttributesW(path.c_str());
  return attrs != INVALID_FILE_ATTRIBUTES &&
         (attrs & FILE_ATTRIBUTE_DIRECTORY) == 0;
}

bool EndsWithCaseInsensitive(const std::wstring& value, const wchar_t* suffix) {
  if (suffix == nullptr) {
    return false;
  }
  const size_t suffix_len = ::wcslen(suffix);
  if (value.size() < suffix_len) {
    return false;
  }
  return ::_wcsicmp(value.c_str() + (value.size() - suffix_len), suffix) == 0;
}

std::wstring GetExecutablePath() {
  wchar_t buffer[MAX_PATH]{};
  const DWORD len = ::GetModuleFileNameW(nullptr, buffer, MAX_PATH);
  if (len == 0 || len >= MAX_PATH) {
    return std::wstring();
  }
  return std::wstring(buffer, len);
}

std::wstring GetExecutableDir(const std::wstring& exe_path) {
  const size_t slash = exe_path.find_last_of(L"\\/");
  if (slash == std::wstring::npos) {
    return std::wstring();
  }
  return exe_path.substr(0, slash);
}

bool IsSystemTaskbarLight() {
  DWORD value = 0;
  DWORD size = sizeof(value);
  const LSTATUS status = ::RegGetValueW(
      HKEY_CURRENT_USER,
      L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
      L"SystemUsesLightTheme", RRF_RT_REG_DWORD, nullptr, &value, &size);
  if (status != ERROR_SUCCESS) {
    return false;
  }
  return value != 0;
}

std::wstring ResolveAssetPath(const std::wstring& exe_dir,
                              const std::string& icon_name) {
  if (icon_name.empty()) {
    return std::wstring();
  }
  std::wstring rel = Utf8ToWide(icon_name);
  std::replace(rel.begin(), rel.end(), L'/', L'\\');
  if (FileExists(rel)) {
    return rel;
  }
  if (exe_dir.empty()) {
    return std::wstring();
  }

  const std::wstring assets_root = exe_dir + L"\\data\\flutter_assets\\";
  const wchar_t* prefixes[] = {L"", L"assets\\icons\\"};
  const wchar_t* exts[] = {L"", L".ico", L".png"};

  for (const wchar_t* prefix : prefixes) {
    for (const wchar_t* ext : exts) {
      std::wstring candidate = assets_root + prefix + rel;
      if (ext[0] != L'\0' && !EndsWithCaseInsensitive(candidate, L".ico") &&
          !EndsWithCaseInsensitive(candidate, L".png")) {
        candidate.append(ext);
      }
      if (FileExists(candidate)) {
        return candidate;
      }
    }
  }
  return std::wstring();
}

HICON CreateHiconFromPngFile(const std::wstring& path, int size_px) {
  ComPtr<IWICImagingFactory> factory;
  if (FAILED(::CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                                CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&factory))) ||
      !factory) {
    return nullptr;
  }

  ComPtr<IWICBitmapDecoder> decoder;
  if (FAILED(factory->CreateDecoderFromFilename(
          path.c_str(), nullptr, GENERIC_READ,
          WICDecodeMetadataCacheOnDemand, &decoder)) ||
      !decoder) {
    return nullptr;
  }

  ComPtr<IWICBitmapFrameDecode> frame;
  if (FAILED(decoder->GetFrame(0, &frame)) || !frame) {
    return nullptr;
  }

  ComPtr<IWICBitmapScaler> scaler;
  if (FAILED(factory->CreateBitmapScaler(&scaler)) || !scaler) {
    return nullptr;
  }
  if (FAILED(scaler->Initialize(frame.Get(), static_cast<UINT>(size_px),
                                static_cast<UINT>(size_px),
                                WICBitmapInterpolationModeFant))) {
    return nullptr;
  }

  ComPtr<IWICFormatConverter> converter;
  if (FAILED(factory->CreateFormatConverter(&converter)) || !converter) {
    return nullptr;
  }
  if (FAILED(converter->Initialize(
          scaler.Get(), GUID_WICPixelFormat32bppBGRA, WICBitmapDitherTypeNone,
          nullptr, 0.0, WICBitmapPaletteTypeCustom))) {
    return nullptr;
  }

  BITMAPV5HEADER bi{};
  bi.bV5Size = sizeof(BITMAPV5HEADER);
  bi.bV5Width = size_px;
  bi.bV5Height = -size_px;  // Top-down DIB.
  bi.bV5Planes = 1;
  bi.bV5BitCount = 32;
  bi.bV5Compression = BI_BITFIELDS;
  bi.bV5RedMask = 0x00FF0000;
  bi.bV5GreenMask = 0x0000FF00;
  bi.bV5BlueMask = 0x000000FF;
  bi.bV5AlphaMask = 0xFF000000;

  void* bits = nullptr;
  HDC screen_dc = ::GetDC(nullptr);
  HBITMAP color_bmp = ::CreateDIBSection(
      screen_dc, reinterpret_cast<BITMAPINFO*>(&bi), DIB_RGB_COLORS, &bits,
      nullptr, 0);
  ::ReleaseDC(nullptr, screen_dc);
  if (color_bmp == nullptr || bits == nullptr) {
    if (color_bmp != nullptr) {
      ::DeleteObject(color_bmp);
    }
    return nullptr;
  }

  const UINT stride = static_cast<UINT>(size_px * 4);
  const UINT total_bytes = stride * static_cast<UINT>(size_px);
  if (FAILED(converter->CopyPixels(nullptr, stride, total_bytes,
                                   static_cast<BYTE*>(bits)))) {
    ::DeleteObject(color_bmp);
    return nullptr;
  }

  if (EndsWithCaseInsensitive(path, L"-symbolic.png")) {
    const bool light_taskbar = IsSystemTaskbarLight();
    const uint8_t target_b = light_taskbar ? 0x31 : 0xFF;
    const uint8_t target_g = light_taskbar ? 0x1F : 0xFF;
    const uint8_t target_r = light_taskbar ? 0x24 : 0xFF;
    auto* pixels = static_cast<uint8_t*>(bits);
    for (UINT i = 0; i + 3 < total_bytes; i += 4) {
      if (pixels[i + 3] > 0) {
        pixels[i] = target_b;
        pixels[i + 1] = target_g;
        pixels[i + 2] = target_r;
      }
    }
  }

  HBITMAP mask_bmp = ::CreateBitmap(size_px, size_px, 1, 1, nullptr);
  if (mask_bmp == nullptr) {
    ::DeleteObject(color_bmp);
    return nullptr;
  }

  ICONINFO ii{};
  ii.fIcon = TRUE;
  ii.hbmMask = mask_bmp;
  ii.hbmColor = color_bmp;
  HICON icon = ::CreateIconIndirect(&ii);

  ::DeleteObject(mask_bmp);
  ::DeleteObject(color_bmp);
  return icon;
}

std::wstring EscapeWin32MenuLabel(const std::wstring& label) {
  std::wstring out;
  out.reserve(label.size() + 4);
  for (wchar_t ch : label) {
    if (ch == L'&') {
      out.append(L"&&");
    } else {
      out.push_back(ch);
    }
  }
  return out;
}

}  // namespace

TrayBridge::TrayBridge(flutter::PluginRegistrarWindows* registrar)
    : registrar_(registrar),
      taskbar_created_msg_(::RegisterWindowMessageW(L"TaskbarCreated")) {
  if (registrar_ == nullptr) {
    return;
  }
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      registrar_->messenger(), "libadwaitter/tray",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        HandleMethodCall(call, std::move(result));
      });

  window_proc_id_ = registrar_->RegisterTopLevelWindowProcDelegate(
      [this](HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
        return HandleWindowProc(hwnd, message, wparam, lparam);
      });
}

TrayBridge::~TrayBridge() {
  if (alive_) {
    alive_->store(false);
  }
  RemoveTrayIcon();
  DestroyTrayIcon();
  if (registrar_ != nullptr && window_proc_id_ != -1) {
    registrar_->UnregisterTopLevelWindowProcDelegate(window_proc_id_);
    window_proc_id_ = -1;
  }
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }
}

void TrayBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  const flutter::EncodableValue* args = call.arguments();

  if (method == "isAvailable") {
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "show") {
    std::string title;
    std::string tooltip;
    std::string icon_name;
    TryGetStringArg(args, "title", &title);
    TryGetStringArg(args, "tooltip", &tooltip);
    TryGetStringArg(args, "iconName", &icon_name);

    const std::string effective_tip = tooltip.empty() ? title : tooltip;
    tooltip_ = Utf8ToWide(effective_tip);
    menu_items_ = ParseMenuItems(args);

    if (tray_icon_ == nullptr || icon_name != current_icon_name_) {
      DestroyTrayIcon();
      current_icon_name_ = icon_name;
      tray_icon_ = ResolveTrayIcon(icon_name);
    }

    const bool modify_existing = tray_active_;
    const bool ok = AddOrUpdateTrayIcon(modify_existing);
    if (ok) {
      tray_active_ = true;
    }
    result->Success(flutter::EncodableValue(ok));
    return;
  }

  if (method == "updateMenu") {
    menu_items_ = ParseMenuItems(args);
    result->Success(flutter::EncodableValue(tray_active_));
    return;
  }

  if (method == "setHideOnClose") {
    bool enabled = false;
    TryGetBoolArg(args, "enabled", &enabled);
    hide_on_close_ = enabled;
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "hideWindow") {
    result->Success(flutter::EncodableValue(HideMainWindow()));
    return;
  }

  if (method == "showWindow") {
    result->Success(flutter::EncodableValue(ShowMainWindow()));
    return;
  }

  if (method == "hide") {
    RemoveTrayIcon();
    DestroyTrayIcon();
    tray_active_ = false;
    hide_on_close_ = false;
    if (window_hidden_) {
      ShowMainWindow();
    }
    result->Success(flutter::EncodableValue(true));
    return;
  }

  result->NotImplemented();
}

std::optional<LRESULT> TrayBridge::HandleWindowProc(HWND hwnd,
                                                    UINT message,
                                                    WPARAM wparam,
                                                    LPARAM lparam) {
  if (main_window_ == nullptr && hwnd != nullptr) {
    main_window_ = hwnd;
  }

  if (taskbar_created_msg_ != 0 && message == taskbar_created_msg_ &&
      tray_active_) {
    // Windows Explorer restarted: re-register the notification area icon.
    AddOrUpdateTrayIcon(false);
    return std::nullopt;
  }

  if (message == kTrayCallbackMessage && wparam == kTrayIconId) {
    const UINT tray_msg = static_cast<UINT>(LOWORD(lparam));
    if (tray_msg == WM_LBUTTONUP) {
      EmitTrayEvent("activate");
      return 0;
    }
    if (tray_msg == WM_RBUTTONUP) {
      ShowContextMenu();
      return 0;
    }
    return std::nullopt;
  }

  if (message == WM_CLOSE && hide_on_close_ && tray_active_ &&
      hwnd == main_window_) {
    HideMainWindow();
    return 0;
  }

  if (message == WM_DESTROY && hwnd == main_window_) {
    RemoveTrayIcon();
    DestroyTrayIcon();
    tray_active_ = false;
    main_window_ = nullptr;
  }

  return std::nullopt;
}

HWND TrayBridge::ResolveMainWindow() {
  if (main_window_ != nullptr && ::IsWindow(main_window_)) {
    return main_window_;
  }
  if (registrar_ == nullptr || registrar_->GetView() == nullptr) {
    return nullptr;
  }
  main_window_ =
      GetTopLevelWindowForView(registrar_->GetView()->GetNativeWindow());
  return main_window_;
}

bool TrayBridge::AddOrUpdateTrayIcon(bool modify_existing) {
  HWND hwnd = ResolveMainWindow();
  if (hwnd == nullptr) {
    return false;
  }

  if (tray_icon_ == nullptr) {
    tray_icon_ = ResolveTrayIcon(current_icon_name_);
  }

  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(NOTIFYICONDATAW);
  nid.hWnd = hwnd;
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_MESSAGE | NIF_TIP;
  nid.uCallbackMessage = kTrayCallbackMessage;

  if (tray_icon_ != nullptr) {
    nid.uFlags |= NIF_ICON;
    nid.hIcon = tray_icon_;
  }

  const size_t max_chars = sizeof(nid.szTip) / sizeof(nid.szTip[0]) - 1;
  const size_t copy_len = std::min<size_t>(tooltip_.size(), max_chars);
  if (copy_len > 0) {
    std::memcpy(nid.szTip, tooltip_.data(), copy_len * sizeof(wchar_t));
  }
  nid.szTip[copy_len] = L'\0';

  if (modify_existing) {
    if (::Shell_NotifyIconW(NIM_MODIFY, &nid) != FALSE) {
      return true;
    }
  }
  return ::Shell_NotifyIconW(NIM_ADD, &nid) != FALSE;
}

void TrayBridge::RemoveTrayIcon() {
  if (main_window_ == nullptr) {
    return;
  }
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(NOTIFYICONDATAW);
  nid.hWnd = main_window_;
  nid.uID = kTrayIconId;
  ::Shell_NotifyIconW(NIM_DELETE, &nid);
}

void TrayBridge::DestroyTrayIcon() {
  if (tray_icon_ != nullptr && owns_tray_icon_) {
    ::DestroyIcon(tray_icon_);
  }
  tray_icon_ = nullptr;
  owns_tray_icon_ = false;
}

HICON TrayBridge::ResolveTrayIcon(const std::string& icon_name) {
  const int icon_size = ::GetSystemMetrics(SM_CXSMICON) > 0
                            ? ::GetSystemMetrics(SM_CXSMICON)
                            : 16;
  const std::wstring exe_path = GetExecutablePath();
  const std::wstring exe_dir = GetExecutableDir(exe_path);
  const std::wstring asset_path = ResolveAssetPath(exe_dir, icon_name);

  if (!asset_path.empty()) {
    if (EndsWithCaseInsensitive(asset_path, L".ico")) {
      HICON ico = static_cast<HICON>(::LoadImageW(
          nullptr, asset_path.c_str(), IMAGE_ICON, icon_size, icon_size,
          LR_LOADFROMFILE));
      if (ico != nullptr) {
        owns_tray_icon_ = true;
        return ico;
      }
    } else if (EndsWithCaseInsensitive(asset_path, L".png")) {
      HICON png_ico = CreateHiconFromPngFile(asset_path, icon_size);
      if (png_ico != nullptr) {
        owns_tray_icon_ = true;
        return png_ico;
      }
    }
  }

  // Fallback to the application executable's embedded icon (IDI_APP_ICON = 101
  // in standard Flutter Windows runners) or the first icon in the executable.
  HICON app_icon = static_cast<HICON>(::LoadImageW(
      ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(101), IMAGE_ICON, icon_size,
      icon_size, LR_DEFAULTCOLOR));
  if (app_icon != nullptr) {
    owns_tray_icon_ = true;
    return app_icon;
  }

  if (!exe_path.empty()) {
    HICON small_icon = nullptr;
    if (::ExtractIconExW(exe_path.c_str(), 0, nullptr, &small_icon, 1) > 0 &&
        small_icon != nullptr) {
      owns_tray_icon_ = true;
      return small_icon;
    }
  }

  owns_tray_icon_ = false;
  return ::LoadIconW(nullptr, IDI_APPLICATION);
}

bool TrayBridge::HideMainWindow() {
  HWND hwnd = ResolveMainWindow();
  if (hwnd == nullptr) {
    return false;
  }
  ::ShowWindow(hwnd, SW_HIDE);
  window_hidden_ = true;
  EmitTrayEvent("windowHiddenToTray");
  return true;
}

bool TrayBridge::ShowMainWindow() {
  HWND hwnd = ResolveMainWindow();
  if (hwnd == nullptr) {
    return false;
  }
  if (::IsIconic(hwnd) != FALSE) {
    ::ShowWindow(hwnd, SW_RESTORE);
  } else {
    ::ShowWindow(hwnd, SW_SHOW);
  }
  ::SetForegroundWindow(hwnd);
  window_hidden_ = false;
  EmitTrayEvent("windowRestored");
  return true;
}

void TrayBridge::ShowContextMenu() {
  HWND hwnd = ResolveMainWindow();
  if (hwnd == nullptr || menu_items_.empty()) {
    return;
  }

  const std::vector<TrayMenuItem> items_snapshot = menu_items_;
  auto alive = alive_;

  HMENU menu = ::CreatePopupMenu();
  if (menu == nullptr) {
    return;
  }

  for (size_t i = 0; i < items_snapshot.size(); ++i) {
    const TrayMenuItem& item = items_snapshot[i];
    if (item.is_separator) {
      ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
      continue;
    }
    const UINT flags = MF_STRING | (item.enabled ? MF_ENABLED : MF_GRAYED);
    const std::wstring label = EscapeWin32MenuLabel(Utf8ToWide(item.label));
    ::AppendMenuW(menu, flags, kMenuCommandBase + static_cast<UINT>(i),
                  label.c_str());
  }

  POINT pt{};
  ::GetCursorPos(&pt);

  // Required by Win32 TrackPopupMenuEx so clicking outside dismisses the menu.
  ::SetForegroundWindow(hwnd);
  const UINT chosen = static_cast<UINT>(::TrackPopupMenuEx(
      menu, TPM_RIGHTBUTTON | TPM_RETURNCMD | TPM_NONOTIFY, pt.x, pt.y, hwnd,
      nullptr));
  if (::IsWindow(hwnd)) {
    ::PostMessageW(hwnd, WM_NULL, 0, 0);
  }
  ::DestroyMenu(menu);

  if (!alive || !alive->load()) {
    return;
  }

  if (chosen >= kMenuCommandBase) {
    const size_t idx = static_cast<size_t>(chosen - kMenuCommandBase);
    if (idx < items_snapshot.size() && !items_snapshot[idx].is_separator) {
      EmitTrayEvent("menuItemClicked", items_snapshot[idx].id);
    }
  }
}

void TrayBridge::EmitTrayEvent(const std::string& event_name,
                               const std::string& item_id) {
  if (!channel_) {
    return;
  }
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("event")] =
      flutter::EncodableValue(event_name);
  if (!item_id.empty()) {
    payload[flutter::EncodableValue("itemId")] =
        flutter::EncodableValue(item_id);
  }
  channel_->InvokeMethod(
      "onTrayEvent",
      std::make_unique<flutter::EncodableValue>(std::move(payload)));
}

std::vector<TrayBridge::TrayMenuItem> TrayBridge::ParseMenuItems(
    const flutter::EncodableValue* args) {
  std::vector<TrayMenuItem> items;
  if (args == nullptr) {
    return items;
  }
  const auto* args_map = std::get_if<flutter::EncodableMap>(args);
  if (args_map == nullptr) {
    return items;
  }
  const auto it = args_map->find(flutter::EncodableValue("menuItems"));
  if (it == args_map->end()) {
    return items;
  }
  const auto* list = std::get_if<flutter::EncodableList>(&it->second);
  if (list == nullptr) {
    return items;
  }

  items.reserve(list->size());
  for (const auto& entry : *list) {
    if (!std::holds_alternative<flutter::EncodableMap>(entry)) {
      continue;
    }
    TrayMenuItem item;
    TryGetStringArg(&entry, "id", &item.id);
    TryGetStringArg(&entry, "label", &item.label);
    TryGetBoolArg(&entry, "enabled", &item.enabled);
    TryGetBoolArg(&entry, "isSeparator", &item.is_separator);
    items.push_back(std::move(item));
  }
  return items;
}

}  // namespace libadwaitter
