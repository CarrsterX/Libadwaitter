#include "icons/icons_bridge.h"

#include <flutter/standard_method_codec.h>
#include <windows.h>
#include <objbase.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <algorithm>
#include <cstdint>
#include <cstring>
#include <optional>
#include <string>
#include <vector>

namespace libadwaitter {
namespace {

using Microsoft::WRL::ComPtr;

const char* kIconsChannelName = "libadwaitter/icons";

class ScopedComInit {
 public:
  ScopedComInit() {
    HRESULT hr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    should_uninit_ = (hr == S_OK || hr == S_FALSE);
  }
  ~ScopedComInit() {
    if (should_uninit_) {
      CoUninitialize();
    }
  }

 private:
  bool should_uninit_ = false;
};

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) {
    return L"";
  }
  const int len = MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                      static_cast<int>(utf8.size()), nullptr, 0);
  if (len <= 0) {
    return L"";
  }
  std::wstring out(static_cast<size_t>(len), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                      out.data(), len);
  return out;
}

std::string NormalizeFilePath(const std::string& input) {
  std::string path = input;
  if (path.rfind("file:///", 0) == 0) {
    path = path.substr(8);
  } else if (path.rfind("file://", 0) == 0) {
    path = path.substr(7);
  }
  for (char& ch : path) {
    if (ch == '/') {
      ch = '\\';
    }
  }
  return path;
}

std::string ExtractString(const flutter::EncodableMap& map, const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) {
    return "";
  }
  if (const auto* str = std::get_if<std::string>(&it->second)) {
    return *str;
  }
  return "";
}

int ExtractInt(const flutter::EncodableMap& map,
               const char* key,
               int fallback) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) {
    return fallback;
  }
  if (const auto* val = std::get_if<int32_t>(&it->second)) {
    return *val;
  }
  if (const auto* val = std::get_if<int64_t>(&it->second)) {
    return static_cast<int>(*val);
  }
  return fallback;
}

bool HasBool(const flutter::EncodableMap& map,
             const char* key,
             bool* out_value) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) {
    return false;
  }
  if (const auto* val = std::get_if<bool>(&it->second)) {
    if (out_value != nullptr) {
      *out_value = *val;
    }
    return true;
  }
  return false;
}

std::vector<uint8_t> EncodeWicSourceToPng(IWICImagingFactory* factory,
                                          IWICBitmapSource* source) {
  if (factory == nullptr || source == nullptr) {
    return {};
  }

  ComPtr<IStream> stream;
  if (FAILED(CreateStreamOnHGlobal(nullptr, TRUE, &stream))) {
    return {};
  }

  ComPtr<IWICBitmapEncoder> encoder;
  if (FAILED(factory->CreateEncoder(GUID_ContainerFormatPng, nullptr,
                                    &encoder))) {
    return {};
  }
  if (FAILED(encoder->Initialize(stream.Get(), WICBitmapEncoderNoCache))) {
    return {};
  }

  ComPtr<IWICBitmapFrameEncode> frame;
  ComPtr<IPropertyBag2> props;
  if (FAILED(encoder->CreateNewFrame(&frame, &props))) {
    return {};
  }
  if (FAILED(frame->Initialize(props.Get()))) {
    return {};
  }

  UINT width = 0;
  UINT height = 0;
  if (FAILED(source->GetSize(&width, &height)) || width == 0 || height == 0) {
    return {};
  }
  if (FAILED(frame->SetSize(width, height))) {
    return {};
  }

  WICPixelFormatGUID format = GUID_WICPixelFormat32bppBGRA;
  if (FAILED(frame->SetPixelFormat(&format))) {
    return {};
  }

  ComPtr<IWICFormatConverter> converter;
  if (FAILED(factory->CreateFormatConverter(&converter))) {
    return {};
  }
  if (FAILED(converter->Initialize(source, GUID_WICPixelFormat32bppBGRA,
                                   WICBitmapDitherTypeNone, nullptr, 0.0,
                                   WICBitmapPaletteTypeCustom))) {
    return {};
  }

  if (FAILED(frame->WriteSource(converter.Get(), nullptr))) {
    return {};
  }
  if (FAILED(frame->Commit()) || FAILED(encoder->Commit())) {
    return {};
  }

  HGLOBAL hglobal = nullptr;
  if (FAILED(GetHGlobalFromStream(stream.Get(), &hglobal)) ||
      hglobal == nullptr) {
    return {};
  }
  STATSTG stat = {};
  if (FAILED(stream->Stat(&stat, STATFLAG_NONAME)) ||
      stat.cbSize.QuadPart == 0) {
    return {};
  }
  const size_t byte_count = static_cast<size_t>(stat.cbSize.QuadPart);
  void* data = GlobalLock(hglobal);
  if (data == nullptr) {
    return {};
  }
  std::vector<uint8_t> out(byte_count);
  std::memcpy(out.data(), data, byte_count);
  GlobalUnlock(hglobal);
  return out;
}

std::vector<uint8_t> EncodeHIconToPng(HICON icon) {
  if (icon == nullptr) {
    return {};
  }
  ComPtr<IWICImagingFactory> factory;
  if (FAILED(CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                              CLSCTX_INPROC_SERVER,
                              IID_PPV_ARGS(&factory)))) {
    return {};
  }
  ComPtr<IWICBitmap> bitmap;
  if (FAILED(factory->CreateBitmapFromHICON(icon, &bitmap))) {
    return {};
  }
  return EncodeWicSourceToPng(factory.Get(), bitmap.Get());
}

std::vector<uint8_t> EncodeHBitmapToPng(HBITMAP hbitmap) {
  if (hbitmap == nullptr) {
    return {};
  }
  ComPtr<IWICImagingFactory> factory;
  if (FAILED(CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                              CLSCTX_INPROC_SERVER,
                              IID_PPV_ARGS(&factory)))) {
    return {};
  }
  ComPtr<IWICBitmap> bitmap;
  if (FAILED(factory->CreateBitmapFromHBITMAP(
          hbitmap, nullptr, WICBitmapUsePremultipliedAlpha, &bitmap))) {
    return {};
  }
  return EncodeWicSourceToPng(factory.Get(), bitmap.Get());
}

std::optional<SHSTOCKICONID> MapXdgNameToStockIconId(const std::string& name) {
  if (name == "folder" || name == "inode-directory" ||
      name == "folder-symbolic" || name == "user-home" ||
      name == "user-desktop") {
    return SIID_FOLDER;
  }
  if (name == "folder-open") {
    return SIID_FOLDEROPEN;
  }
  if (name == "user-trash" || name == "user-trash-symbolic") {
    return SIID_RECYCLER;
  }
  if (name == "user-trash-full") {
    return SIID_RECYCLERFULL;
  }
  if (name == "drive-harddisk" || name == "drive-harddisk-symbolic") {
    return SIID_DRIVEFIXED;
  }
  if (name == "drive-removable-media" ||
      name == "drive-removable-media-symbolic") {
    return SIID_DRIVEREMOVE;
  }
  if (name == "drive-optical" || name == "media-optical") {
    return SIID_DRIVECD;
  }
  if (name == "network-workgroup" || name == "folder-remote" ||
      name == "network-server") {
    return SIID_DRIVENET;
  }
  if (name == "text-x-generic" || name == "document-open") {
    return SIID_DOCNOASSOC;
  }
  if (name == "application-x-executable") {
    return SIID_APPLICATION;
  }
  if (name == "image-x-generic") {
    return SIID_IMAGEFILES;
  }
  if (name == "audio-x-generic") {
    return SIID_AUDIOFILES;
  }
  if (name == "video-x-generic") {
    return SIID_VIDEOFILES;
  }
  if (name == "package-x-generic") {
    return SIID_ZIPFILE;
  }
  if (name == "preferences-system") {
    return SIID_SETTINGS;
  }
  if (name == "dialog-information") {
    return SIID_INFO;
  }
  if (name == "dialog-warning") {
    return SIID_WARNING;
  }
  if (name == "dialog-error") {
    return SIID_ERROR;
  }
  if (name == "security-high") {
    return SIID_SHIELD;
  }
  if (name == "help-browser") {
    return SIID_HELP;
  }
  if (name == "edit-find") {
    return SIID_FIND;
  }
  if (name == "printer" || name == "document-print") {
    return SIID_PRINTER;
  }
  return std::nullopt;
}

std::vector<uint8_t> ResolveNamedIconPng(const std::string& name,
                                         int size,
                                         int scale) {
  const auto stock_id = MapXdgNameToStockIconId(name);
  if (!stock_id.has_value()) {
    return {};
  }
  ScopedComInit com;
  const int px = std::clamp(size * std::clamp(scale, 1, 4), 8, 256);
  SHSTOCKICONINFO sii = {};
  sii.cbSize = sizeof(sii);
  const UINT flags =
      SHGSI_ICON | (px <= 20 ? SHGSI_SMALLICON : SHGSI_LARGEICON);
  if (FAILED(SHGetStockIconInfo(*stock_id, flags, &sii)) ||
      sii.hIcon == nullptr) {
    return {};
  }
  std::vector<uint8_t> png = EncodeHIconToPng(sii.hIcon);
  DestroyIcon(sii.hIcon);
  return png;
}

std::vector<uint8_t> ResolveFileIconPng(const std::string& raw_path,
                                        bool is_directory,
                                        bool has_is_directory,
                                        int size,
                                        int scale) {
  if (raw_path.empty()) {
    return {};
  }
  ScopedComInit com;
  const std::string normalized = NormalizeFilePath(raw_path);
  const std::wstring wide_path = Utf8ToWide(normalized);
  if (wide_path.empty()) {
    return {};
  }
  const int px = std::clamp(size * std::clamp(scale, 1, 4), 8, 256);

  // Try IShellItemImageFactory for crisp high-DPI icons on existing paths.
  ComPtr<IShellItemImageFactory> factory;
  if (SUCCEEDED(SHCreateItemFromParsingName(wide_path.c_str(), nullptr,
                                            IID_PPV_ARGS(&factory)))) {
    SIZE requested = {px, px};
    HBITMAP hbitmap = nullptr;
    if (SUCCEEDED(factory->GetImage(requested, SIIGBF_ICONONLY, &hbitmap)) &&
        hbitmap != nullptr) {
      std::vector<uint8_t> png = EncodeHBitmapToPng(hbitmap);
      DeleteObject(hbitmap);
      if (!png.empty()) {
        return png;
      }
    }
  }

  // Fallback to SHGetFileInfoW with SHGFI_USEFILEATTRIBUTES for extension-only
  // or virtual paths.
  const DWORD attrs = (has_is_directory && is_directory)
                          ? FILE_ATTRIBUTE_DIRECTORY
                          : FILE_ATTRIBUTE_NORMAL;
  SHFILEINFOW sfi = {};
  const UINT flags = SHGFI_ICON | SHGFI_USEFILEATTRIBUTES |
                     (px <= 20 ? SHGFI_SMALLICON : SHGFI_LARGEICON);
  if (SHGetFileInfoW(wide_path.c_str(), attrs, &sfi, sizeof(sfi), flags) != 0 &&
      sfi.hIcon != nullptr) {
    std::vector<uint8_t> png = EncodeHIconToPng(sfi.hIcon);
    DestroyIcon(sfi.hIcon);
    return png;
  }
  return {};
}

}  // namespace

IconsBridge::IconsBridge(flutter::PluginRegistrarWindows* registrar) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      registrar->messenger(), kIconsChannelName,
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });
}

IconsBridge::~IconsBridge() {
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
  }
}

void IconsBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  if (method == "isSupported") {
    result->Success(flutter::EncodableValue(true));
    return;
  }
  if (method == "getIconThemeName") {
    result->Success(flutter::EncodableValue(std::string("windows-shell")));
    return;
  }
  if (method == "resolveIcon") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (args == nullptr) {
      result->Success();
      return;
    }
    const std::string name = ExtractString(*args, "name");
    const int size = ExtractInt(*args, "size", 16);
    const int scale = ExtractInt(*args, "scale", 1);
    std::vector<uint8_t> png = ResolveNamedIconPng(name, size, scale);
    if (png.empty()) {
      result->Success();
    } else {
      result->Success(flutter::EncodableValue(png));
    }
    return;
  }
  if (method == "resolveFileIcon") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (args == nullptr) {
      result->Success();
      return;
    }
    const std::string path = ExtractString(*args, "path");
    const int size = ExtractInt(*args, "size", 16);
    const int scale = ExtractInt(*args, "scale", 1);
    bool is_dir = false;
    const bool has_is_dir = HasBool(*args, "isDirectory", &is_dir);
    std::vector<uint8_t> png =
        ResolveFileIconPng(path, is_dir, has_is_dir, size, scale);
    if (png.empty()) {
      result->Success();
    } else {
      result->Success(flutter::EncodableValue(png));
    }
    return;
  }
  result->NotImplemented();
}

}  // namespace libadwaitter
