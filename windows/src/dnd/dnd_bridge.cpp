#include "dnd/dnd_bridge.h"

#include <commctrl.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shobjidl.h>

#include <algorithm>
#include <atomic>
#include <cstring>
#include <cwchar>
#include <string>
#include <utility>
#include <variant>
#include <vector>

#include "common/portal_result.h"
#include "common/win32_utils.h"

namespace libadwaitter {

namespace {

constexpr char kDndChannelName[] = "libadwaitter/dnd";
constexpr UINT_PTR kDropTargetSubclassId = 0x4C41444Eu;

std::string WideBufferToUtf8(const wchar_t* wide, size_t max_chars) {
  if (wide == nullptr || max_chars == 0) {
    return std::string();
  }
  const size_t len = wcsnlen(wide, max_chars);
  if (len == 0) {
    return std::string();
  }
  return WideToUtf8(std::wstring(wide, len));
}

std::string AnsiBufferToUtf8(const char* ansi, size_t max_chars) {
  if (ansi == nullptr || max_chars == 0) {
    return std::string();
  }
  const size_t len = strnlen(ansi, max_chars);
  if (len == 0) {
    return std::string();
  }
  const int wide_len = ::MultiByteToWideChar(
      CP_ACP, 0, ansi, static_cast<int>(len), nullptr, 0);
  if (wide_len <= 0) {
    return std::string();
  }
  std::wstring wide(static_cast<size_t>(wide_len), L'\0');
  ::MultiByteToWideChar(CP_ACP, 0, ansi, static_cast<int>(len), &wide[0],
                        wide_len);
  return WideToUtf8(wide);
}

std::string PercentDecodeDragUriUtf8(const std::string& input) {
  std::string out;
  out.reserve(input.size());
  auto hex_val = [](char c) -> int {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
  };
  for (size_t i = 0; i < input.size(); ++i) {
    if (input[i] == '%' && i + 2 < input.size()) {
      const int hi = hex_val(input[i + 1]);
      const int lo = hex_val(input[i + 2]);
      if (hi >= 0 && lo >= 0) {
        const unsigned char byte = static_cast<unsigned char>((hi << 4) | lo);
        if (byte == 0) {
          return std::string();
        }
        out.push_back(static_cast<char>(byte));
        i += 2;
        continue;
      }
    }
    out.push_back(input[i]);
  }
  return out;
}

std::wstring NormalizeDragFilePath(const std::string& raw_utf8) {
  if (raw_utf8.empty()) {
    return std::wstring();
  }

  std::string normalized_utf8 = raw_utf8;
  bool is_unc_uri = false;
  if (normalized_utf8.size() >= 8 &&
      _strnicmp(normalized_utf8.c_str(), "file:///", 8) == 0) {
    normalized_utf8 = PercentDecodeDragUriUtf8(normalized_utf8.substr(8));
  } else if (normalized_utf8.size() >= 7 &&
             _strnicmp(normalized_utf8.c_str(), "file://", 7) == 0) {
    normalized_utf8 = PercentDecodeDragUriUtf8(normalized_utf8.substr(7));
    is_unc_uri = true;
  }
  if (normalized_utf8.empty()) {
    return std::wstring();
  }

  std::wstring wide = Utf8ToWide(normalized_utf8);
  if (wide.empty()) {
    return std::wstring();
  }
  if (is_unc_uri) {
    wide = L"\\\\" + wide;
  }

  std::replace(wide.begin(), wide.end(), L'/', L'\\');
  if (wide.empty()) {
    return std::wstring();
  }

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

bool DataObjectSupportsFormats(IDataObject* data_object) {
  if (data_object == nullptr) {
    return false;
  }
  const CLIPFORMAT kFormats[] = {CF_HDROP, CF_UNICODETEXT, CF_TEXT};
  for (const CLIPFORMAT fmt : kFormats) {
    FORMATETC fe{};
    fe.cfFormat = fmt;
    fe.dwAspect = DVASPECT_CONTENT;
    fe.lindex = -1;
    fe.tymed = TYMED_HGLOBAL;
    if (data_object->QueryGetData(&fe) == S_OK) {
      return true;
    }
  }
  return false;
}

void ExtractDropPayload(IDataObject* data_object,
                        std::vector<std::string>* out_files,
                        std::string* out_text) {
  if (data_object == nullptr) {
    return;
  }

  FORMATETC hdrop_fe{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  STGMEDIUM hdrop_med{};
  if (SUCCEEDED(data_object->GetData(&hdrop_fe, &hdrop_med))) {
    if (hdrop_med.tymed == TYMED_HGLOBAL && hdrop_med.hGlobal != nullptr) {
      // DragQueryFileW expects the HGLOBAL handle directly cast to HDROP,
      // NOT the pointer returned by GlobalLock().
      auto hdrop = reinterpret_cast<HDROP>(hdrop_med.hGlobal);
      const UINT count = ::DragQueryFileW(hdrop, 0xFFFFFFFFu, nullptr, 0);
      out_files->reserve(count);
      for (UINT i = 0; i < count; ++i) {
        const UINT chars = ::DragQueryFileW(hdrop, i, nullptr, 0);
        if (chars > 0) {
          std::wstring path(static_cast<size_t>(chars) + 1, L'\0');
          if (::DragQueryFileW(hdrop, i, &path[0], chars + 1) > 0) {
            path.resize(chars);
            std::string utf8 = WideToUtf8(path);
            if (!utf8.empty()) {
              out_files->push_back(std::move(utf8));
            }
          }
        }
      }
    }
    ::ReleaseStgMedium(&hdrop_med);
  }

  if (!out_files->empty()) {
    return;
  }

  FORMATETC uni_fe{CF_UNICODETEXT, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  STGMEDIUM uni_med{};
  if (SUCCEEDED(data_object->GetData(&uni_fe, &uni_med))) {
    if (uni_med.tymed == TYMED_HGLOBAL && uni_med.hGlobal != nullptr) {
      const size_t bytes = ::GlobalSize(uni_med.hGlobal);
      const auto* ptr = static_cast<const wchar_t*>(::GlobalLock(uni_med.hGlobal));
      if (ptr != nullptr) {
        if (bytes >= sizeof(wchar_t)) {
          *out_text = WideBufferToUtf8(ptr, bytes / sizeof(wchar_t));
        }
        ::GlobalUnlock(uni_med.hGlobal);
      }
    }
    ::ReleaseStgMedium(&uni_med);
  }

  if (!out_text->empty()) {
    return;
  }

  FORMATETC ansi_fe{CF_TEXT, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  STGMEDIUM ansi_med{};
  if (SUCCEEDED(data_object->GetData(&ansi_fe, &ansi_med))) {
    if (ansi_med.tymed == TYMED_HGLOBAL && ansi_med.hGlobal != nullptr) {
      const size_t bytes = ::GlobalSize(ansi_med.hGlobal);
      const auto* ptr = static_cast<const char*>(::GlobalLock(ansi_med.hGlobal));
      if (ptr != nullptr) {
        if (bytes > 0) {
          *out_text = AnsiBufferToUtf8(ptr, bytes);
        }
        ::GlobalUnlock(ansi_med.hGlobal);
      }
    }
    ::ReleaseStgMedium(&ansi_med);
  }
}

bool DuplicateStgMedium(const FORMATETC& fmt,
                        const STGMEDIUM& src,
                        STGMEDIUM* dst) {
  if (dst == nullptr) {
    return false;
  }
  ZeroMemory(dst, sizeof(*dst));
  dst->tymed = src.tymed;
  // Leave pUnkForRelease null for newly duplicated HGLOBAL/GDI handles so
  // ReleaseStgMedium frees the duplicate instead of leaking it.

  switch (src.tymed) {
    case TYMED_HGLOBAL: {
      if (src.hGlobal == nullptr) {
        return false;
      }
      HANDLE dup = ::OleDuplicateData(src.hGlobal, fmt.cfFormat,
                                      GMEM_MOVEABLE | GMEM_ZEROINIT);
      if (dup == nullptr) {
        const SIZE_T size = ::GlobalSize(src.hGlobal);
        HGLOBAL copy = ::GlobalAlloc(GMEM_MOVEABLE, size);
        if (copy == nullptr) {
          return false;
        }
        void* src_ptr = ::GlobalLock(src.hGlobal);
        void* dst_ptr = ::GlobalLock(copy);
        if (src_ptr != nullptr && dst_ptr != nullptr && size > 0) {
          std::memcpy(dst_ptr, src_ptr, size);
        }
        if (src_ptr != nullptr) ::GlobalUnlock(src.hGlobal);
        if (dst_ptr != nullptr) ::GlobalUnlock(copy);
        dup = copy;
      }
      dst->hGlobal = static_cast<HGLOBAL>(dup);
      return dst->hGlobal != nullptr;
    }
    case TYMED_ISTREAM:
      dst->pstm = src.pstm;
      if (dst->pstm != nullptr) {
        dst->pstm->AddRef();
      }
      return dst->pstm != nullptr;
    case TYMED_GDI:
      dst->hBitmap = static_cast<HBITMAP>(
          ::OleDuplicateData(src.hBitmap, fmt.cfFormat, 0));
      return dst->hBitmap != nullptr;
    default:
      return false;
  }
}

/// COM IDropTarget forwarding external drag events into DndBridge.
class DropTargetImpl final : public IDropTarget {
 public:
  explicit DropTargetImpl(std::shared_ptr<DndBridge::DropCallbackState> state)
      : state_(std::move(state)) {}

  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid,
                                           void** ppv_object) override {
    if (ppv_object == nullptr) {
      return E_POINTER;
    }
    if (riid == IID_IUnknown || riid == IID_IDropTarget) {
      *ppv_object = static_cast<IDropTarget*>(this);
      AddRef();
      return S_OK;
    }
    *ppv_object = nullptr;
    return E_NOINTERFACE;
  }

  ULONG STDMETHODCALLTYPE AddRef() override {
    return ++ref_count_;
  }

  ULONG STDMETHODCALLTYPE Release() override {
    const ULONG count = --ref_count_;
    if (count == 0) {
      delete this;
    }
    return count;
  }

  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* data_obj,
                                      DWORD key_state,
                                      POINTL pt,
                                      DWORD* effect) override {
    if (effect == nullptr) {
      return E_INVALIDARG;
    }
    accept_current_drag_ = DataObjectSupportsFormats(data_obj);
    *effect = accept_current_drag_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;

    if (!helper_attempted_) {
      helper_attempted_ = true;
      ::CoCreateInstance(CLSID_DragDropHelper, nullptr, CLSCTX_INPROC_SERVER,
                         IID_PPV_ARGS(&helper_));
    }

    if (helper_ && data_obj != nullptr && state_ && state_->owner != nullptr) {
      POINT screen_pt{pt.x, pt.y};
      helper_->DragEnter(state_->target_hwnd, data_obj, &screen_pt, *effect);
    }

    if (accept_current_drag_ && state_ && state_->owner != nullptr) {
      state_->owner->NotifyDropEvent("enter", pt, nullptr, nullptr,
                                     state_->target_hwnd);
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragOver(DWORD key_state,
                                     POINTL pt,
                                     DWORD* effect) override {
    if (effect == nullptr) {
      return E_INVALIDARG;
    }
    *effect = accept_current_drag_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;

    if (helper_) {
      POINT screen_pt{pt.x, pt.y};
      helper_->DragOver(&screen_pt, *effect);
    }

    if (accept_current_drag_ && state_ && state_->owner != nullptr) {
      state_->owner->NotifyDropEvent("update", pt, nullptr, nullptr,
                                     state_->target_hwnd);
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragLeave() override {
    if (helper_) {
      helper_->DragLeave();
    }
    const bool was_active = accept_current_drag_;
    accept_current_drag_ = false;
    if (was_active && state_ && state_->owner != nullptr) {
      POINTL pt{0, 0};
      state_->owner->NotifyDropEvent("leave", pt, nullptr, nullptr,
                                     state_->target_hwnd);
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE Drop(IDataObject* data_obj,
                                 DWORD key_state,
                                 POINTL pt,
                                 DWORD* effect) override {
    if (effect == nullptr) {
      return E_INVALIDARG;
    }
    const bool accept = accept_current_drag_ && DataObjectSupportsFormats(data_obj);
    accept_current_drag_ = false;
    *effect = accept ? DROPEFFECT_COPY : DROPEFFECT_NONE;

    if (helper_ && data_obj != nullptr) {
      POINT screen_pt{pt.x, pt.y};
      helper_->Drop(data_obj, &screen_pt, *effect);
    }

    if (accept && state_ && state_->owner != nullptr) {
      std::vector<std::string> files;
      std::string text;
      ExtractDropPayload(data_obj, &files, &text);
      if (!files.empty() || !text.empty()) {
        state_->owner->NotifyDropEvent("drop", pt, &files, &text,
                                       state_->target_hwnd);
      } else {
        state_->owner->NotifyDropEvent("leave", pt, nullptr, nullptr,
                                       state_->target_hwnd);
      }
    } else if (state_ && state_->owner != nullptr) {
      state_->owner->NotifyDropEvent("leave", pt, nullptr, nullptr,
                                     state_->target_hwnd);
    }
    return S_OK;
  }

 private:
  ~DropTargetImpl() = default;

  std::atomic<ULONG> ref_count_{1};
  std::shared_ptr<DndBridge::DropCallbackState> state_;
  Microsoft::WRL::ComPtr<IDropTargetHelper> helper_;
  bool helper_attempted_ = false;
  bool accept_current_drag_ = false;
};

/// COM IDataObject carrying CF_HDROP, CF_UNICODETEXT, CF_TEXT, and shell data.
class DragDataObject final : public IDataObject {
 public:
  explicit DragDataObject(DndBridge::PendingDragPayload payload)
      : payload_(std::move(payload)) {
    if (!payload_.files.empty()) {
      formats_.push_back(
          FORMATETC{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL});
    }
    if (!payload_.text.empty()) {
      formats_.push_back(FORMATETC{CF_UNICODETEXT, nullptr, DVASPECT_CONTENT,
                                   -1, TYMED_HGLOBAL});
      formats_.push_back(
          FORMATETC{CF_TEXT, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL});
    }
  }

  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid,
                                           void** ppv_object) override {
    if (ppv_object == nullptr) {
      return E_POINTER;
    }
    if (riid == IID_IUnknown || riid == IID_IDataObject) {
      *ppv_object = static_cast<IDataObject*>(this);
      AddRef();
      return S_OK;
    }
    *ppv_object = nullptr;
    return E_NOINTERFACE;
  }

  ULONG STDMETHODCALLTYPE AddRef() override {
    return ++ref_count_;
  }

  ULONG STDMETHODCALLTYPE Release() override {
    const ULONG count = --ref_count_;
    if (count == 0) {
      delete this;
    }
    return count;
  }

  HRESULT STDMETHODCALLTYPE GetData(FORMATETC* format_in,
                                    STGMEDIUM* medium) override {
    if (format_in == nullptr || medium == nullptr) {
      return E_INVALIDARG;
    }
    ZeroMemory(medium, sizeof(*medium));

    if (format_in->dwAspect == DVASPECT_CONTENT &&
        (format_in->tymed & TYMED_HGLOBAL) != 0) {
      if (format_in->cfFormat == CF_HDROP && !payload_.files.empty()) {
        return RenderDropFiles(medium);
      }
      if (format_in->cfFormat == CF_UNICODETEXT && !payload_.text.empty()) {
        return RenderUnicodeText(medium);
      }
      if (format_in->cfFormat == CF_TEXT && !payload_.text.empty()) {
        return RenderAnsiText(medium);
      }
    }

    for (const auto& entry : stored_entries_) {
      if (entry.format.cfFormat == format_in->cfFormat &&
          entry.format.dwAspect == format_in->dwAspect &&
          (entry.format.tymed & format_in->tymed) != 0) {
        return DuplicateStgMedium(entry.format, entry.medium, medium)
                   ? S_OK
                   : E_OUTOFMEMORY;
      }
    }

    return DV_E_FORMATETC;
  }

  HRESULT STDMETHODCALLTYPE GetDataHere(FORMATETC* format,
                                        STGMEDIUM* medium) override {
    return E_NOTIMPL;
  }

  HRESULT STDMETHODCALLTYPE QueryGetData(FORMATETC* format) override {
    if (format == nullptr) {
      return E_INVALIDARG;
    }
    if (format->dwAspect == DVASPECT_CONTENT &&
        (format->tymed & TYMED_HGLOBAL) != 0) {
      if ((format->cfFormat == CF_HDROP && !payload_.files.empty()) ||
          (format->cfFormat == CF_UNICODETEXT && !payload_.text.empty()) ||
          (format->cfFormat == CF_TEXT && !payload_.text.empty())) {
        return S_OK;
      }
    }
    for (const auto& entry : stored_entries_) {
      if (entry.format.cfFormat == format->cfFormat &&
          entry.format.dwAspect == format->dwAspect &&
          (entry.format.tymed & format->tymed) != 0) {
        return S_OK;
      }
    }
    return DV_E_FORMATETC;
  }

  HRESULT STDMETHODCALLTYPE GetCanonicalFormatEtc(FORMATETC* format_in,
                                                  FORMATETC* format_out) override {
    if (format_out == nullptr) {
      return E_INVALIDARG;
    }
    if (format_in != nullptr) {
      *format_out = *format_in;
    }
    format_out->ptd = nullptr;
    return DATA_S_SAMEFORMATETC;
  }

  HRESULT STDMETHODCALLTYPE SetData(FORMATETC* format,
                                    STGMEDIUM* medium,
                                    BOOL release) override {
    if (format == nullptr || medium == nullptr) {
      return E_INVALIDARG;
    }
    StoredEntry next;
    next.format = *format;
    next.format.ptd = nullptr;
    if (release) {
      next.medium = *medium;
    } else if (!DuplicateStgMedium(next.format, *medium, &next.medium)) {
      return E_OUTOFMEMORY;
    }

    for (auto& existing : stored_entries_) {
      if (existing.format.cfFormat == next.format.cfFormat &&
          existing.format.dwAspect == next.format.dwAspect) {
        ::ReleaseStgMedium(&existing.medium);
        existing = std::move(next);
        return S_OK;
      }
    }
    stored_entries_.push_back(std::move(next));
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE EnumFormatEtc(
      DWORD direction,
      IEnumFORMATETC** enum_format_etc) override {
    if (enum_format_etc == nullptr) {
      return E_INVALIDARG;
    }
    if (direction != DATADIR_GET) {
      *enum_format_etc = nullptr;
      return E_NOTIMPL;
    }
    return ::SHCreateStdEnumFmtEtc(static_cast<UINT>(formats_.size()),
                                   formats_.data(), enum_format_etc);
  }

  HRESULT STDMETHODCALLTYPE DAdvise(FORMATETC* format,
                                    DWORD advf,
                                    IAdviseSink* adv_sink,
                                    DWORD* connection) override {
    return OLE_E_ADVISENOTSUPPORTED;
  }

  HRESULT STDMETHODCALLTYPE DUnadvise(DWORD connection) override {
    return OLE_E_ADVISENOTSUPPORTED;
  }

  HRESULT STDMETHODCALLTYPE EnumDAdvise(IEnumSTATDATA** enum_advise) override {
    return OLE_E_ADVISENOTSUPPORTED;
  }

 private:
  struct StoredEntry {
    FORMATETC format{};
    STGMEDIUM medium{};
  };

  ~DragDataObject() {
    for (auto& entry : stored_entries_) {
      ::ReleaseStgMedium(&entry.medium);
    }
  }

  HRESULT RenderDropFiles(STGMEDIUM* medium) const {
    size_t total_chars = 1;  // Trailing double-null terminator.
    for (const auto& path : payload_.files) {
      total_chars += path.size() + 1;
    }
    const SIZE_T bytes =
        sizeof(DROPFILES) + total_chars * sizeof(wchar_t);
    HGLOBAL mem = ::GlobalAlloc(GMEM_MOVEABLE | GMEM_ZEROINIT, bytes);
    if (mem == nullptr) {
      return E_OUTOFMEMORY;
    }
    void* raw = ::GlobalLock(mem);
    if (raw == nullptr) {
      ::GlobalFree(mem);
      return E_OUTOFMEMORY;
    }

    auto* df = static_cast<DROPFILES*>(raw);
    df->pFiles = sizeof(DROPFILES);
    df->fWide = TRUE;

    auto* dst = reinterpret_cast<wchar_t*>(
        static_cast<uint8_t*>(raw) + sizeof(DROPFILES));
    for (const auto& path : payload_.files) {
      const size_t copy_len = path.size();
      std::wmemcpy(dst, path.c_str(), copy_len);
      dst += copy_len;
      *dst++ = L'\0';
    }
    *dst = L'\0';

    ::GlobalUnlock(mem);
    medium->tymed = TYMED_HGLOBAL;
    medium->hGlobal = mem;
    return S_OK;
  }

  HRESULT RenderUnicodeText(STGMEDIUM* medium) const {
    const std::wstring wide = Utf8ToWide(payload_.text);
    const SIZE_T bytes = (wide.size() + 1) * sizeof(wchar_t);
    HGLOBAL mem = ::GlobalAlloc(GMEM_MOVEABLE | GMEM_ZEROINIT, bytes);
    if (mem == nullptr) {
      return E_OUTOFMEMORY;
    }
    auto* dst = static_cast<wchar_t*>(::GlobalLock(mem));
    if (dst == nullptr) {
      ::GlobalFree(mem);
      return E_OUTOFMEMORY;
    }
    if (!wide.empty()) {
      std::wmemcpy(dst, wide.c_str(), wide.size());
    }
    dst[wide.size()] = L'\0';
    ::GlobalUnlock(mem);
    medium->tymed = TYMED_HGLOBAL;
    medium->hGlobal = mem;
    return S_OK;
  }

  HRESULT RenderAnsiText(STGMEDIUM* medium) const {
    const std::wstring wide = Utf8ToWide(payload_.text);
    const int needed = ::WideCharToMultiByte(
        CP_ACP, 0, wide.c_str(), static_cast<int>(wide.size()), nullptr, 0,
        nullptr, nullptr);
    const SIZE_T bytes = static_cast<SIZE_T>(needed > 0 ? needed : 0) + 1;
    HGLOBAL mem = ::GlobalAlloc(GMEM_MOVEABLE | GMEM_ZEROINIT, bytes);
    if (mem == nullptr) {
      return E_OUTOFMEMORY;
    }
    auto* dst = static_cast<char*>(::GlobalLock(mem));
    if (dst == nullptr) {
      ::GlobalFree(mem);
      return E_OUTOFMEMORY;
    }
    if (needed > 0) {
      ::WideCharToMultiByte(CP_ACP, 0, wide.c_str(),
                            static_cast<int>(wide.size()), dst, needed,
                            nullptr, nullptr);
      dst[needed] = '\0';
    } else {
      dst[0] = '\0';
    }
    ::GlobalUnlock(mem);
    medium->tymed = TYMED_HGLOBAL;
    medium->hGlobal = mem;
    return S_OK;
  }

  std::atomic<ULONG> ref_count_{1};
  DndBridge::PendingDragPayload payload_;
  std::vector<FORMATETC> formats_;
  std::vector<StoredEntry> stored_entries_;
};

/// COM IDropSource controlling cancellation and cursor feedback during Drag Out.
class DragDropSource final : public IDropSource {
 public:
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid,
                                           void** ppv_object) override {
    if (ppv_object == nullptr) {
      return E_POINTER;
    }
    if (riid == IID_IUnknown || riid == IID_IDropSource) {
      *ppv_object = static_cast<IDropSource*>(this);
      AddRef();
      return S_OK;
    }
    *ppv_object = nullptr;
    return E_NOINTERFACE;
  }

  ULONG STDMETHODCALLTYPE AddRef() override {
    return ++ref_count_;
  }

  ULONG STDMETHODCALLTYPE Release() override {
    const ULONG count = --ref_count_;
    if (count == 0) {
      delete this;
    }
    return count;
  }

  HRESULT STDMETHODCALLTYPE QueryContinueDrag(BOOL escape_pressed,
                                              DWORD key_state) override {
    if (escape_pressed) {
      return DRAGDROP_S_CANCEL;
    }
    if ((key_state & MK_LBUTTON) == 0) {
      return DRAGDROP_S_DROP;
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE GiveFeedback(DWORD effect) override {
    return DRAGDROP_S_USEDEFAULTCURSORS;
  }

 private:
  ~DragDropSource() = default;

  std::atomic<ULONG> ref_count_{1};
};

void AttachShellDragPreview(IDataObject* data_object,
                            const DndBridge::PendingDragPayload& payload) {
  if (data_object == nullptr || payload.files.empty()) {
    return;
  }
  Microsoft::WRL::ComPtr<IDragSourceHelper> drag_source_helper;
  if (FAILED(::CoCreateInstance(CLSID_DragDropHelper, nullptr,
                                CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&drag_source_helper))) ||
      !drag_source_helper) {
    return;
  }

  const DWORD file_attrs = ::GetFileAttributesW(payload.files[0].c_str());
  const DWORD sh_attrs = (file_attrs != INVALID_FILE_ATTRIBUTES &&
                          (file_attrs & FILE_ATTRIBUTE_DIRECTORY) != 0)
                             ? FILE_ATTRIBUTE_DIRECTORY
                             : FILE_ATTRIBUTE_NORMAL;

  SHFILEINFOW sfi{};
  if (::SHGetFileInfoW(payload.files[0].c_str(), sh_attrs, &sfi,
                       sizeof(sfi),
                       SHGFI_ICON | SHGFI_LARGEICON | SHGFI_USEFILEATTRIBUTES) ==
          0 ||
      sfi.hIcon == nullptr) {
    return;
  }

  const bool is_multi = payload.files.size() > 1;
  const int kDragPreviewSize = is_multi ? 56 : 48;
  constexpr int kIconSize = 32;
  const COLORREF kColorKey = RGB(255, 0, 255);

  HDC screen_dc = ::GetDC(nullptr);
  HDC mem_dc = ::CreateCompatibleDC(screen_dc);
  HBITMAP bitmap =
      ::CreateCompatibleBitmap(screen_dc, kDragPreviewSize, kDragPreviewSize);
  if (screen_dc != nullptr) {
    ::ReleaseDC(nullptr, screen_dc);
  }

  if (mem_dc != nullptr && bitmap != nullptr) {
    HGDIOBJ prev_bmp = ::SelectObject(mem_dc, bitmap);
    HBRUSH bg_brush = ::CreateSolidBrush(kColorKey);
    RECT fill_rc{0, 0, kDragPreviewSize, kDragPreviewSize};
    ::FillRect(mem_dc, &fill_rc, bg_brush);
    ::DeleteObject(bg_brush);

    if (is_multi) {
      ::DrawIconEx(mem_dc, 12, 12, sfi.hIcon, kIconSize, kIconSize, 0, nullptr,
                   DI_NORMAL);
      ::DrawIconEx(mem_dc, 6, 6, sfi.hIcon, kIconSize, kIconSize, 0, nullptr,
                   DI_NORMAL);

      wchar_t count_buf[16];
      if (payload.files.size() > 99) {
        swprintf_s(count_buf, L"99+");
      } else {
        swprintf_s(count_buf, L"%zu", payload.files.size());
      }

      HBRUSH badge_brush = ::CreateSolidBrush(RGB(53, 132, 228));
      HPEN badge_pen = ::CreatePen(PS_SOLID, 1, RGB(255, 255, 255));
      HGDIOBJ prev_brush = ::SelectObject(mem_dc, badge_brush);
      HGDIOBJ prev_pen = ::SelectObject(mem_dc, badge_pen);
      RECT badge_rc{kDragPreviewSize - 24, kDragPreviewSize - 20,
                    kDragPreviewSize - 2, kDragPreviewSize - 2};
      ::RoundRect(mem_dc, badge_rc.left, badge_rc.top, badge_rc.right,
                  badge_rc.bottom, 18, 18);
      ::SelectObject(mem_dc, prev_brush);
      ::SelectObject(mem_dc, prev_pen);
      ::DeleteObject(badge_brush);
      ::DeleteObject(badge_pen);

      HFONT font = ::CreateFontW(13, 0, 0, 0, FW_BOLD, FALSE, FALSE, FALSE,
                                 DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
                                 CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
                                 DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
      HGDIOBJ prev_font = ::SelectObject(mem_dc, font);
      ::SetBkMode(mem_dc, TRANSPARENT);
      ::SetTextColor(mem_dc, RGB(255, 255, 255));
      ::DrawTextW(mem_dc, count_buf, -1, &badge_rc,
                  DT_CENTER | DT_VCENTER | DT_SINGLELINE);
      ::SelectObject(mem_dc, prev_font);
      ::DeleteObject(font);
    } else {
      const int offset = (kDragPreviewSize - kIconSize) / 2;
      ::DrawIconEx(mem_dc, offset, offset, sfi.hIcon, kIconSize, kIconSize, 0,
                   nullptr, DI_NORMAL);
    }
    ::SelectObject(mem_dc, prev_bmp);
    ::DeleteDC(mem_dc);

    SHDRAGIMAGE drag_image{};
    drag_image.sizeDragImage = SIZE{kDragPreviewSize, kDragPreviewSize};
    drag_image.ptOffset =
        POINT{kDragPreviewSize / 2, kDragPreviewSize / 2};
    drag_image.hbmpDragImage = bitmap;
    drag_image.crColorKey = kColorKey;

    if (FAILED(drag_source_helper->InitializeFromBitmap(&drag_image,
                                                          data_object))) {
      ::DeleteObject(bitmap);
    }
  } else {
    if (mem_dc != nullptr) {
      ::DeleteDC(mem_dc);
    }
    if (bitmap != nullptr) {
      ::DeleteObject(bitmap);
    }
  }

  ::DestroyIcon(sfi.hIcon);
}

}  // namespace

DndBridge::DndBridge(flutter::PluginRegistrarWindows* registrar)
    : registrar_(registrar) {
  if (registrar_ == nullptr) {
    return;
  }

  if (registrar_->GetView() != nullptr) {
    view_hwnd_ = registrar_->GetView()->GetNativeWindow();
  }

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      registrar_->messenger(), kDndChannelName,
      &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });

  window_proc_id_ = registrar_->RegisterTopLevelWindowProcDelegate(
      [this](HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
        return HandleWindowProc(hwnd, message, wparam, lparam);
      });

  ResolveWindows();
}

DndBridge::~DndBridge() {
  if (alive_) {
    alive_->store(false);
  }
  RevokeDropTarget();

  if (registrar_ != nullptr && window_proc_id_ != -1) {
    registrar_->UnregisterTopLevelWindowProcDelegate(window_proc_id_);
    window_proc_id_ = -1;
  }
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }
  if (ole_initialized_) {
    ::OleUninitialize();
    ole_initialized_ = false;
  }
}

void DndBridge::ResolveWindows() {
  if (top_level_hwnd_ != nullptr && ::IsWindow(top_level_hwnd_)) {
    return;
  }
  top_level_hwnd_ = GetTopLevelWindowForView(view_hwnd_);
}

void DndBridge::InitializeOleAndDropTarget() {
  if (dnd_initialized_) {
    return;
  }
  dnd_initialized_ = true;
  const HRESULT ole_hr = ::OleInitialize(nullptr);
  ole_initialized_ = (ole_hr == S_OK || ole_hr == S_FALSE);
  ResolveWindows();
  EnsureDropTargetRegistered();
}

// static
LRESULT CALLBACK DndBridge::DropTargetSubclassProc(HWND hwnd,
                                                   UINT message,
                                                   WPARAM wparam,
                                                   LPARAM lparam,
                                                   UINT_PTR uIdSubclass,
                                                   DWORD_PTR dwRefData) {
  auto* self = reinterpret_cast<DndBridge*>(dwRefData);
  if (message == WM_DESTROY || message == WM_NCDESTROY) {
    ::RemoveWindowSubclass(hwnd, DropTargetSubclassProc, uIdSubclass);
    if (self != nullptr) {
      self->RevokeDropTargetForWindow(hwnd);
    }
  }
  return ::DefSubclassProc(hwnd, message, wparam, lparam);
}

bool DndBridge::RegisterDropTargetForWindow(HWND target) {
  if (target == nullptr || !::IsWindow(target)) {
    return false;
  }
  for (const auto& existing : drop_targets_) {
    if (existing.hwnd == target) {
      return true;
    }
  }
  auto state = std::make_shared<DropCallbackState>();
  state->owner = this;
  state->target_hwnd = target;
  Microsoft::WRL::ComPtr<IDropTarget> drop_target;
  drop_target.Attach(new DropTargetImpl(state));
  const HRESULT hr = ::RegisterDragDrop(target, drop_target.Get());
  if (SUCCEEDED(hr)) {
    RegisteredDropTarget entry;
    entry.hwnd = target;
    entry.state = std::move(state);
    entry.target = std::move(drop_target);
    entry.subclass_attached =
        ::SetWindowSubclass(target, DropTargetSubclassProc,
                            kDropTargetSubclassId,
                            reinterpret_cast<DWORD_PTR>(this)) != FALSE;
    drop_targets_.push_back(std::move(entry));
    return true;
  }
  state->owner = nullptr;
  return false;
}

void DndBridge::RevokeDropTargetForWindow(HWND target) {
  if (target == nullptr) {
    return;
  }
  for (auto it = drop_targets_.begin(); it != drop_targets_.end(); ++it) {
    if (it->hwnd == target) {
      if (it->state) {
        it->state->owner = nullptr;
      }
      if (it->subclass_attached && ::IsWindow(target)) {
        ::RemoveWindowSubclass(target, DropTargetSubclassProc,
                               kDropTargetSubclassId);
      }
      if (::IsWindow(target)) {
        ::RevokeDragDrop(target);
      }
      it->target.Reset();
      drop_targets_.erase(it);
      return;
    }
  }
}

void DndBridge::EnsureDropTargetRegistered() {
  // Prune any destroyed windows.
  for (auto it = drop_targets_.begin(); it != drop_targets_.end();) {
    if (it->hwnd == nullptr || !::IsWindow(it->hwnd)) {
      if (it->state) {
        it->state->owner = nullptr;
      }
      it->target.Reset();
      it = drop_targets_.erase(it);
    } else {
      ++it;
    }
  }

  // Register the primary Flutter view (falling back to top-level window).
  if (!RegisterDropTargetForWindow(view_hwnd_)) {
    RegisterDropTargetForWindow(top_level_hwnd_);
  }

  // Discover and register any secondary Flutter windows on this thread.
  wchar_t view_class[128]{};
  if (view_hwnd_ != nullptr && ::IsWindow(view_hwnd_)) {
    ::GetClassNameW(view_hwnd_, view_class, 128);
  }
  if (view_class[0] == L'\0') {
    return;
  }

  struct EnumCtx {
    DndBridge* self;
    const wchar_t* view_class;
  } ctx{this, view_class};

  ::EnumThreadWindows(
      ::GetCurrentThreadId(),
      [](HWND hwnd, LPARAM lparam) -> BOOL {
        auto* c = reinterpret_cast<EnumCtx*>(lparam);
        if (hwnd == nullptr || !::IsWindow(hwnd)) {
          return TRUE;
        }
        struct ChildCtx {
          DndBridge* self;
          const wchar_t* view_class;
          bool found_child;
        } child_ctx{c->self, c->view_class, false};

        ::EnumChildWindows(
            hwnd,
            [](HWND child, LPARAM clparam) -> BOOL {
              auto* cc = reinterpret_cast<ChildCtx*>(clparam);
              wchar_t cls[128]{};
              if (::GetClassNameW(child, cls, 128) > 0 &&
                  std::wcscmp(cls, cc->view_class) == 0) {
                cc->found_child = true;
                cc->self->RegisterDropTargetForWindow(child);
              }
              return TRUE;
            },
            reinterpret_cast<LPARAM>(&child_ctx));
        return TRUE;
      },
      reinterpret_cast<LPARAM>(&ctx));
}

HWND DndBridge::ResolveActiveSourceView() const {
  const DWORD thread_id = ::GetCurrentThreadId();
  POINT cursor_pt{};
  if (::GetCursorPos(&cursor_pt)) {
    HWND under_cursor = ::WindowFromPoint(cursor_pt);
    if (under_cursor != nullptr && ::IsWindow(under_cursor) &&
        ::GetWindowThreadProcessId(under_cursor, nullptr) == thread_id) {
      return under_cursor;
    }
  }
  HWND active = ::GetActiveWindow();
  if (active != nullptr && ::IsWindow(active) &&
      ::GetWindowThreadProcessId(active, nullptr) == thread_id) {
    return active;
  }
  if (view_hwnd_ != nullptr && ::IsWindow(view_hwnd_)) {
    return view_hwnd_;
  }
  return top_level_hwnd_;
}

void DndBridge::RevokeDropTarget() {
  for (auto& entry : drop_targets_) {
    if (entry.state) {
      entry.state->owner = nullptr;
    }
    if (entry.hwnd != nullptr && ::IsWindow(entry.hwnd)) {
      if (entry.subclass_attached) {
        ::RemoveWindowSubclass(entry.hwnd, DropTargetSubclassProc,
                               kDropTargetSubclassId);
      }
      ::RevokeDragDrop(entry.hwnd);
    }
    entry.target.Reset();
  }
  drop_targets_.clear();
}

void DndBridge::NotifyDropEvent(const char* type,
                                POINTL screen_pt,
                                const std::vector<std::string>* files,
                                const std::string* text,
                                HWND target_hwnd) {
  if (!channel_ || type == nullptr) {
    return;
  }

  HWND coord_hwnd = (target_hwnd != nullptr && ::IsWindow(target_hwnd))
                        ? target_hwnd
                        : ((view_hwnd_ != nullptr && ::IsWindow(view_hwnd_))
                               ? view_hwnd_
                               : top_level_hwnd_);
  double logical_x = 0.0;
  double logical_y = 0.0;
  if (coord_hwnd != nullptr && std::strcmp(type, "leave") != 0) {
    POINT client_pt{screen_pt.x, screen_pt.y};
    ::ScreenToClient(coord_hwnd, &client_pt);
    const double scale =
        static_cast<double>(GetDpiForWindowSafe(coord_hwnd)) / 96.0;
    logical_x = static_cast<double>(client_pt.x) / scale;
    logical_y = static_cast<double>(client_pt.y) / scale;
  }

  flutter::EncodableMap map;
  map[flutter::EncodableValue("type")] = flutter::EncodableValue(type);
  if (std::strcmp(type, "leave") != 0) {
    map[flutter::EncodableValue("x")] = flutter::EncodableValue(logical_x);
    map[flutter::EncodableValue("y")] = flutter::EncodableValue(logical_y);
  }
  if (files != nullptr && !files->empty()) {
    flutter::EncodableList list;
    list.reserve(files->size());
    for (const auto& f : *files) {
      list.emplace_back(f);
    }
    map[flutter::EncodableValue("files")] =
        flutter::EncodableValue(std::move(list));
  }
  if (text != nullptr && !text->empty()) {
    map[flutter::EncodableValue("text")] = flutter::EncodableValue(*text);
  }

  channel_->InvokeMethod("onDropEvent",
                         std::make_unique<flutter::EncodableValue>(map));
}

void DndBridge::ExecutePendingDrag() {
  if (drag_in_progress_ || !pending_drag_.has_value()) {
    return;
  }
  PendingDragPayload payload = std::move(*pending_drag_);
  pending_drag_.reset();

  if (payload.files.empty() && payload.text.empty()) {
    return;
  }

  drag_in_progress_ = true;
  EnsureDropTargetRegistered();
  HWND drag_hwnd = ResolveActiveSourceView();
  ::ReleaseCapture();
  if (drag_hwnd != nullptr && ::IsWindow(drag_hwnd)) {
    ::SendMessageW(drag_hwnd, WM_CANCELMODE, 0, 0);
  }

  const PendingDragPayload preview_payload = payload;
  Microsoft::WRL::ComPtr<IDataObject> data_object;
  data_object.Attach(new DragDataObject(std::move(payload)));
  AttachShellDragPreview(data_object.Get(), preview_payload);

  Microsoft::WRL::ComPtr<IDropSource> drop_source;
  drop_source.Attach(new DragDropSource());

  auto alive = alive_;
  DWORD effect = DROPEFFECT_NONE;
  ::DoDragDrop(data_object.Get(), drop_source.Get(), DROPEFFECT_COPY, &effect);

  // Release any lingering left-button press state inside the Flutter view.
  if (drag_hwnd != nullptr && ::IsWindow(drag_hwnd)) {
    POINT cursor_pt{};
    if (::GetCursorPos(&cursor_pt)) {
      ::ScreenToClient(drag_hwnd, &cursor_pt);
      ::PostMessageW(drag_hwnd, WM_LBUTTONUP, 0,
                     MAKELPARAM(static_cast<int16_t>(cursor_pt.x),
                                static_cast<int16_t>(cursor_pt.y)));
    }
  }
  if (alive && alive->load()) {
    drag_in_progress_ = false;
  }
}

std::optional<LRESULT> DndBridge::HandleWindowProc(HWND hwnd,
                                                    UINT message,
                                                    WPARAM wparam,
                                                    LPARAM lparam) {
  if (hwnd != nullptr && ::IsWindow(hwnd) && top_level_hwnd_ != hwnd) {
    top_level_hwnd_ = hwnd;
    if (dnd_initialized_) {
      EnsureDropTargetRegistered();
    }
  }

  if (message == WM_SHOWWINDOW && wparam == TRUE && !dnd_initialized_ &&
      !dnd_init_posted_ && hwnd != nullptr && ::IsWindow(hwnd)) {
    dnd_init_posted_ = true;
    ::PostMessageW(hwnd, kInitDndMessage, 0, 0);
  }

  if (message == kInitDndMessage) {
    InitializeOleAndDropTarget();
    return 0;
  }

  if (message == kStartDragMessage) {
    ExecutePendingDrag();
    return 0;
  }

  if (message == WM_DESTROY && hwnd == top_level_hwnd_) {
    RevokeDropTarget();
    top_level_hwnd_ = nullptr;
  }

  return std::nullopt;
}

void DndBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  InitializeOleAndDropTarget();
  ResolveWindows();
  EnsureDropTargetRegistered();

  if (call.method_name() == "setClipboardFiles") {
    std::vector<std::wstring> wide_files;
    bool is_cut = false;
    if (const auto* map =
            std::get_if<flutter::EncodableMap>(call.arguments())) {
      const auto files_it = map->find(flutter::EncodableValue("files"));
      if (files_it != map->end()) {
        if (const auto* list =
                std::get_if<flutter::EncodableList>(&files_it->second)) {
          for (const auto& item : *list) {
            if (const auto* s = std::get_if<std::string>(&item)) {
              std::wstring w = NormalizeDragFilePath(*s);
              if (!w.empty()) wide_files.push_back(std::move(w));
            }
          }
        }
      }
      const auto cut_it = map->find(flutter::EncodableValue("isCut"));
      if (cut_it != map->end()) {
        if (const auto* b = std::get_if<bool>(&cut_it->second)) {
          is_cut = *b;
        }
      }
    }
    bool ok = false;
    if (!wide_files.empty() && ::OpenClipboard(top_level_hwnd_)) {
      ::EmptyClipboard();
      size_t total_chars = 1;
      for (const auto& f : wide_files) total_chars += f.size() + 1;
      const size_t bytes = sizeof(DROPFILES) + total_chars * sizeof(wchar_t);
      HGLOBAL hdrop = ::GlobalAlloc(GHND | GMEM_SHARE, bytes);
      if (hdrop != nullptr) {
        auto* df = static_cast<DROPFILES*>(::GlobalLock(hdrop));
        if (df != nullptr) {
          df->pFiles = sizeof(DROPFILES);
          df->fWide = TRUE;
          auto* dst = reinterpret_cast<wchar_t*>(
              reinterpret_cast<char*>(df) + sizeof(DROPFILES));
          for (const auto& f : wide_files) {
            std::memcpy(dst, f.c_str(), (f.size() + 1) * sizeof(wchar_t));
            dst += f.size() + 1;
          }
          *dst = L'\0';
          ::GlobalUnlock(hdrop);
          ok = (::SetClipboardData(CF_HDROP, hdrop) != nullptr);
        }
        if (!ok) ::GlobalFree(hdrop);
      }
      if (ok) {
        const UINT fmt = ::RegisterClipboardFormatW(CFSTR_PREFERREDDROPEFFECT);
        HGLOBAL heffect = ::GlobalAlloc(GHND | GMEM_SHARE, sizeof(DWORD));
        if (heffect != nullptr) {
          auto* eff = static_cast<DWORD*>(::GlobalLock(heffect));
          if (eff != nullptr) {
            *eff = is_cut ? DROPEFFECT_MOVE : DROPEFFECT_COPY;
            ::GlobalUnlock(heffect);
            if (::SetClipboardData(fmt, heffect) == nullptr) {
              ::GlobalFree(heffect);
            }
          } else {
            ::GlobalFree(heffect);
          }
        }
      }
      ::CloseClipboard();
    }
    result->Success(flutter::EncodableValue(ok));
    return;
  }

  if (call.method_name() == "getClipboardFiles") {
    flutter::EncodableList files;
    bool is_cut = false;
    if (::OpenClipboard(top_level_hwnd_)) {
      HANDLE hdrop = ::GetClipboardData(CF_HDROP);
      if (hdrop != nullptr) {
        const UINT count = ::DragQueryFileW(
            static_cast<HDROP>(hdrop), 0xFFFFFFFF, nullptr, 0);
        for (UINT i = 0; i < count; ++i) {
          const UINT chars = ::DragQueryFileW(
              static_cast<HDROP>(hdrop), i, nullptr, 0);
          if (chars > 0) {
            std::wstring buf(chars + 1, L'\0');
            if (::DragQueryFileW(static_cast<HDROP>(hdrop), i, &buf[0],
                                 chars + 1) > 0) {
              buf.resize(chars);
              files.push_back(flutter::EncodableValue(WideToUtf8(buf)));
            }
          }
        }
        const UINT fmt = ::RegisterClipboardFormatW(CFSTR_PREFERREDDROPEFFECT);
        HANDLE heffect = ::GetClipboardData(fmt);
        if (heffect != nullptr && ::GlobalSize(heffect) >= sizeof(DWORD)) {
          auto* eff = static_cast<const DWORD*>(::GlobalLock(heffect));
          if (eff != nullptr) {
            is_cut = ((*eff) & DROPEFFECT_MOVE) != 0;
            ::GlobalUnlock(heffect);
          }
        }
      }
      ::CloseClipboard();
    }
    flutter::EncodableMap map;
    map[flutter::EncodableValue("files")] = flutter::EncodableValue(files);
    map[flutter::EncodableValue("isCut")] = flutter::EncodableValue(is_cut);
    result->Success(flutter::EncodableValue(map));
    return;
  }

  if (call.method_name() != "startDrag") {
    result->NotImplemented();
    return;
  }

  if (drag_in_progress_ || top_level_hwnd_ == nullptr ||
      !::IsWindow(top_level_hwnd_)) {
    result->Success(flutter::EncodableValue(false));
    return;
  }

  PendingDragPayload payload;
  if (const auto* map =
          std::get_if<flutter::EncodableMap>(call.arguments())) {
    const auto files_it = map->find(flutter::EncodableValue("files"));
    if (files_it != map->end()) {
      if (const auto* list =
              std::get_if<flutter::EncodableList>(&files_it->second)) {
        for (const auto& item : *list) {
          if (const auto* raw = std::get_if<std::string>(&item)) {
            std::wstring normalized = NormalizeDragFilePath(*raw);
            if (!normalized.empty()) {
              payload.files.push_back(std::move(normalized));
            }
          }
        }
      }
    }
  }
  TryGetStringArg(call.arguments(), "text", &payload.text);

  if (payload.files.empty() && payload.text.empty()) {
    result->Success(flutter::EncodableValue(false));
    return;
  }

  EnsureDropTargetRegistered();
  pending_drag_ = std::move(payload);
  result->Success(flutter::EncodableValue(true));
  ::PostMessageW(top_level_hwnd_, kStartDragMessage, 0, 0);
}

}  // namespace libadwaitter
