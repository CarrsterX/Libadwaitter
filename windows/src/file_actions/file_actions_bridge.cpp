#include "file_actions/file_actions_bridge.h"

#include <flutter/standard_method_codec.h>
#include <windows.h>
#include <objbase.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <shobjidl.h>
#include <wrl/client.h>

#include <algorithm>
#include <cctype>
#include <cwctype>
#include <filesystem>
#include <mutex>
#include <set>
#include <string>
#include <unordered_map>
#include <utility>
#include <variant>
#include <vector>

#include "common/win32_system_path.h"
#include "common/win32_utils.h"

namespace libadwaitter {
namespace {

using Microsoft::WRL::ComPtr;

constexpr char kFileActionsChannelName[] = "libadwaitter/file_actions";

std::mutex g_actions_cache_mutex;
std::unordered_map<std::string, std::string> g_discovered_actions_cache;

std::wstring BuildSystem32FilePath(const wchar_t* relative_path) {
  return BuildSystem32Path(relative_path);
}

std::wstring BuildWindowsFilePath(const wchar_t* relative_path) {
  wchar_t win_dir[MAX_PATH] = {};
  const UINT len = ::GetWindowsDirectoryW(win_dir, MAX_PATH);
  if (len == 0 || len >= MAX_PATH) {
    return std::wstring(relative_path != nullptr ? relative_path : L"");
  }
  std::wstring out(win_dir, len);
  if (out.back() != L'\\') {
    out.push_back(L'\\');
  }
  if (relative_path != nullptr) {
    out.append(relative_path);
  }
  return out;
}

class ScopedComInit {
 public:
  ScopedComInit() {
    const HRESULT hr = ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    should_uninit_ = (hr == S_OK || hr == S_FALSE);
  }
  ~ScopedComInit() {
    if (should_uninit_) {
      ::CoUninitialize();
    }
  }

 private:
  bool should_uninit_ = false;
};

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) {
    return L"";
  }
  const int len = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (len <= 0) {
    return L"";
  }
  std::wstring out(static_cast<size_t>(len), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        out.data(), len);
  return out;
}

std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) {
    return "";
  }
  const int len = ::WideCharToMultiByte(
      CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()), nullptr, 0,
      nullptr, nullptr);
  if (len <= 0) {
    return "";
  }
  std::string out(static_cast<size_t>(len), '\0');
  ::WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
                        out.data(), len, nullptr, nullptr);
  return out;
}

std::string PercentDecodeFileUriUtf8(const std::string& input) {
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
          return "";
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

std::wstring NormalizeWinPath(const std::string& raw) {
  std::string s = raw;
  bool is_uri = false;
  if (s.rfind("file:///", 0) == 0) {
    s = s.substr(8);
    is_uri = true;
  } else if (s.rfind("file://", 0) == 0) {
    s = s.substr(7);
    is_uri = true;
  }
  if (is_uri) {
    s = PercentDecodeFileUriUtf8(s);
    if (s.empty()) return L"";
  }
  for (char& ch : s) {
    if (ch == '/') {
      ch = '\\';
    }
  }
  return Utf8ToWide(s);
}

std::wstring ToLowerWide(std::wstring s) {
  std::transform(s.begin(), s.end(), s.begin(),
                 [](wchar_t c) { return static_cast<wchar_t>(::towlower(c)); });
  return s;
}

std::wstring StripMnemonic(const std::wstring& input) {
  std::wstring out;
  out.reserve(input.size());
  for (size_t i = 0; i < input.size(); ++i) {
    if (input[i] == L'&' && i + 1 < input.size()) {
      if (input[i + 1] == L'&') {
        out.push_back(L'&');
        ++i;
      }
      continue;
    }
    out.push_back(input[i]);
  }
  return out;
}

std::wstring QuoteArg(const std::wstring& arg) {
  if (arg.empty()) {
    return L"\"\"";
  }
  std::wstring out;
  out.reserve(arg.size() + 4);
  out.push_back(L'"');
  size_t backslashes = 0;
  for (wchar_t ch : arg) {
    if (ch == L'\\') {
      ++backslashes;
    } else if (ch == L'"') {
      out.append(backslashes * 2 + 1, L'\\');
      out.push_back(L'"');
      backslashes = 0;
    } else {
      if (backslashes > 0) {
        out.append(backslashes, L'\\');
        backslashes = 0;
      }
      out.push_back(ch);
    }
  }
  if (backslashes > 0) {
    out.append(backslashes * 2, L'\\');
  }
  out.push_back(L'"');
  return out;
}

std::vector<std::string> ExtractStringList(const flutter::EncodableMap& args,
                                           const char* key) {
  std::vector<std::string> result;
  const auto it = args.find(flutter::EncodableValue(key));
  if (it == args.end()) {
    return result;
  }
  const auto* list = std::get_if<flutter::EncodableList>(&it->second);
  if (list == nullptr) {
    return result;
  }
  for (const auto& item : *list) {
    if (const auto* s = std::get_if<std::string>(&item)) {
      if (!s->empty()) {
        result.push_back(*s);
      }
    }
  }
  return result;
}

std::string ExtractString(const flutter::EncodableMap& args, const char* key) {
  const auto it = args.find(flutter::EncodableValue(key));
  if (it == args.end()) {
    return "";
  }
  if (const auto* s = std::get_if<std::string>(&it->second)) {
    return *s;
  }
  return "";
}

bool ExtractBool(const flutter::EncodableMap& args,
                 const char* key,
                 bool fallback = false) {
  const auto it = args.find(flutter::EncodableValue(key));
  if (it == args.end()) {
    return fallback;
  }
  if (const auto* b = std::get_if<bool>(&it->second)) {
    return *b;
  }
  return fallback;
}

std::wstring ReadRegString(HKEY root,
                           const std::wstring& subkey,
                           const wchar_t* value_name) {
  HKEY key = nullptr;
  if (::RegOpenKeyExW(root, subkey.c_str(), 0, KEY_READ, &key) !=
      ERROR_SUCCESS) {
    return L"";
  }
  DWORD type = 0;
  DWORD size = 0;
  const LONG probe =
      ::RegQueryValueExW(key, value_name, nullptr, &type, nullptr, &size);
  if (probe != ERROR_SUCCESS ||
      (type != REG_SZ && type != REG_EXPAND_SZ) || size < sizeof(wchar_t)) {
    ::RegCloseKey(key);
    return L"";
  }
  const size_t wchar_count = (size + sizeof(wchar_t) - 1) / sizeof(wchar_t);
  std::wstring buf(wchar_count, L'\0');
  DWORD buf_bytes = static_cast<DWORD>(buf.size() * sizeof(wchar_t));
  if (::RegQueryValueExW(key, value_name, nullptr, &type,
                         reinterpret_cast<LPBYTE>(buf.data()),
                         &buf_bytes) != ERROR_SUCCESS) {
    ::RegCloseKey(key);
    return L"";
  }
  ::RegCloseKey(key);
  while (!buf.empty() && buf.back() == L'\0') {
    buf.pop_back();
  }
  if (type == REG_EXPAND_SZ && !buf.empty()) {
    const DWORD needed = ::ExpandEnvironmentStringsW(buf.c_str(), nullptr, 0);
    if (needed > 0) {
      std::wstring expanded(needed, L'\0');
      ::ExpandEnvironmentStringsW(buf.c_str(), expanded.data(), needed);
      while (!expanded.empty() && expanded.back() == L'\0') {
        expanded.pop_back();
      }
      return expanded;
    }
  }
  return buf;
}

bool RegValueExists(HKEY root,
                    const std::wstring& subkey,
                    const wchar_t* value_name) {
  HKEY key = nullptr;
  if (::RegOpenKeyExW(root, subkey.c_str(), 0, KEY_READ, &key) !=
      ERROR_SUCCESS) {
    return false;
  }
  const LONG status =
      ::RegQueryValueExW(key, value_name, nullptr, nullptr, nullptr, nullptr);
  ::RegCloseKey(key);
  return status == ERROR_SUCCESS;
}

std::wstring ResolveIndirectString(const std::wstring& value) {
  if (value.empty() || value[0] != L'@') {
    return value;
  }
  wchar_t resolved[512] = {};
  if (SUCCEEDED(::SHLoadIndirectString(value.c_str(), resolved, 512, nullptr)) &&
      resolved[0] != L'\0') {
    return std::wstring(resolved);
  }
  return L"";
}

std::wstring ResolveVerbLabel(HKEY root,
                              const std::wstring& verb_key_path,
                              const std::wstring& fallback_verb) {
  std::wstring label = ReadRegString(root, verb_key_path, L"MUIVerb");
  if (!label.empty() && label[0] == L'@') {
    label = ResolveIndirectString(label);
  }
  if (label.empty()) {
    std::wstring raw_default = ReadRegString(root, verb_key_path, nullptr);
    if (!raw_default.empty() && raw_default[0] == L'@') {
      label = ResolveIndirectString(raw_default);
    } else {
      label = raw_default;
    }
  }
  if (label.empty()) {
    label = fallback_verb;
  }
  return StripMnemonic(label);
}

std::wstring ResolveProgIdForExtension(const std::wstring& ext) {
  if (ext.empty()) {
    return L"";
  }
  std::wstring user_choice = ReadRegString(
      HKEY_CURRENT_USER,
      L"Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\FileExts\\" +
          ext + L"\\UserChoice",
      L"ProgId");
  if (!user_choice.empty()) {
    return user_choice;
  }
  return ReadRegString(HKEY_CLASSES_ROOT, ext, nullptr);
}

std::wstring QueryDefaultHandlerExe(const std::wstring& ext) {
  if (ext.empty()) {
    return L"";
  }
  DWORD len = 0;
  HRESULT hr = ::AssocQueryStringW(ASSOCF_NONE, ASSOCSTR_EXECUTABLE,
                                   ext.c_str(), L"open", nullptr, &len);
  if (FAILED(hr) && len == 0) {
    return L"";
  }
  std::wstring buf(len, L'\0');
  hr = ::AssocQueryStringW(ASSOCF_NONE, ASSOCSTR_EXECUTABLE, ext.c_str(),
                           L"open", buf.data(), &len);
  if (FAILED(hr)) {
    return L"";
  }
  while (!buf.empty() && buf.back() == L'\0') {
    buf.pop_back();
  }
  return ToLowerWide(buf);
}

flutter::EncodableList GetOpenWithAppsImpl(
    const std::vector<std::string>& raw_paths) {
  flutter::EncodableList results;
  if (raw_paths.empty()) {
    return results;
  }

  ScopedComInit com;
  const std::wstring first_path = NormalizeWinPath(raw_paths.front());
  std::error_code ec;
  if (std::filesystem::is_directory(first_path, ec)) {
    return results;
  }

  const std::wstring ext = std::filesystem::path(first_path).extension().wstring();
  if (ext.empty()) {
    return results;
  }

  const std::wstring default_exe = QueryDefaultHandlerExe(ext);
  std::set<std::wstring> seen_ids;

  auto enumerate_with_filter = [&](ASSOC_FILTER filter) {
    ComPtr<IEnumAssocHandlers> enumerator;
    if (FAILED(::SHAssocEnumHandlers(ext.c_str(), filter, &enumerator)) ||
        !enumerator) {
      return;
    }
    IAssocHandler* raw_handler = nullptr;
    ULONG fetched = 0;
    while (enumerator->Next(1, &raw_handler, &fetched) == S_OK && fetched == 1) {
      ComPtr<IAssocHandler> handler;
      handler.Attach(raw_handler);

      LPWSTR id_ptr = nullptr;
      LPWSTR ui_name_ptr = nullptr;
      if (FAILED(handler->GetName(&id_ptr)) || id_ptr == nullptr) {
        if (id_ptr) ::CoTaskMemFree(id_ptr);
        continue;
      }
      std::wstring id(id_ptr);
      ::CoTaskMemFree(id_ptr);

      std::wstring id_lower = ToLowerWide(id);
      if (id_lower.empty() || !seen_ids.insert(id_lower).second) {
        continue;
      }

      std::wstring ui_name;
      if (SUCCEEDED(handler->GetUIName(&ui_name_ptr)) && ui_name_ptr != nullptr) {
        ui_name = ui_name_ptr;
        ::CoTaskMemFree(ui_name_ptr);
      }
      if (ui_name.empty()) {
        ui_name = std::filesystem::path(id).stem().wstring();
      }

      const bool is_default = !default_exe.empty() && id_lower == default_exe;

      flutter::EncodableMap entry;
      entry[flutter::EncodableValue("id")] =
          flutter::EncodableValue(WideToUtf8(id));
      entry[flutter::EncodableValue("name")] =
          flutter::EncodableValue(WideToUtf8(ui_name));
      entry[flutter::EncodableValue("description")] =
          flutter::EncodableValue(std::string());
      entry[flutter::EncodableValue("isDefault")] =
          flutter::EncodableValue(is_default);
      results.push_back(flutter::EncodableValue(entry));
    }
  };

  enumerate_with_filter(ASSOC_FILTER_RECOMMENDED);
  if (results.empty()) {
    enumerate_with_filter(ASSOC_FILTER_NONE);
  }
  return results;
}

bool BuildDataObjectForPaths(const std::vector<std::string>& raw_paths,
                             ComPtr<IDataObject>* out_data_object) {
  if (raw_paths.empty() || out_data_object == nullptr) {
    return false;
  }
  std::vector<PIDLIST_ABSOLUTE> pidls;
  pidls.reserve(raw_paths.size());
  for (const auto& raw : raw_paths) {
    const std::wstring wide = NormalizeWinPath(raw);
    if (wide.empty()) {
      continue;
    }
    PIDLIST_ABSOLUTE pidl = nullptr;
    if (SUCCEEDED(::SHParseDisplayName(wide.c_str(), nullptr, &pidl, 0,
                                       nullptr)) &&
        pidl != nullptr) {
      pidls.push_back(pidl);
    }
  }
  if (pidls.empty()) {
    return false;
  }

  std::vector<PCIDLIST_ABSOLUTE> const_pidls(pidls.begin(), pidls.end());
  ComPtr<IShellItemArray> item_array;
  HRESULT hr = ::SHCreateShellItemArrayFromIDLists(
      static_cast<UINT>(const_pidls.size()), const_pidls.data(), &item_array);
  for (PIDLIST_ABSOLUTE pidl : pidls) {
    ::CoTaskMemFree(pidl);
  }
  if (FAILED(hr) || !item_array) {
    return false;
  }

  return SUCCEEDED(item_array->BindToHandler(
      nullptr, BHID_DataObject, IID_PPV_ARGS(out_data_object->GetAddressOf())));
}

bool OpenWithAppImpl(const std::string& app_id,
                     const std::vector<std::string>& raw_paths) {
  if (app_id.empty() || raw_paths.empty()) {
    return false;
  }
  ScopedComInit com;
  const std::wstring wide_app = Utf8ToWide(app_id);
  const std::wstring target_id_lower = ToLowerWide(wide_app);
  const std::wstring first_path = NormalizeWinPath(raw_paths.front());
  const std::wstring ext =
      std::filesystem::path(first_path).extension().wstring();

  // Official Windows Shell API path: supports both classic Win32 EXEs and
  // modern UWP / Microsoft Store / MSIX packaged apps (AUMIDs).
  if (!ext.empty()) {
    ComPtr<IDataObject> data_object;
    if (BuildDataObjectForPaths(raw_paths, &data_object) && data_object) {
      for (ASSOC_FILTER filter :
           {ASSOC_FILTER_RECOMMENDED, ASSOC_FILTER_NONE}) {
        ComPtr<IEnumAssocHandlers> enumerator;
        if (FAILED(::SHAssocEnumHandlers(ext.c_str(), filter, &enumerator)) ||
            !enumerator) {
          continue;
        }
        IAssocHandler* raw_handler = nullptr;
        ULONG fetched = 0;
        while (enumerator->Next(1, &raw_handler, &fetched) == S_OK &&
               fetched == 1) {
          ComPtr<IAssocHandler> handler;
          handler.Attach(raw_handler);
          LPWSTR id_ptr = nullptr;
          if (FAILED(handler->GetName(&id_ptr)) || id_ptr == nullptr) {
            if (id_ptr) ::CoTaskMemFree(id_ptr);
            continue;
          }
          const std::wstring id_lower = ToLowerWide(std::wstring(id_ptr));
          ::CoTaskMemFree(id_ptr);
          if (id_lower == target_id_lower) {
            if (SUCCEEDED(handler->Invoke(data_object.Get()))) {
              return true;
            }
            break;
          }
        }
      }
    }
  }

  // Fallback for classic Win32 executable paths.
  std::wstring params;
  for (size_t i = 0; i < raw_paths.size(); ++i) {
    if (i > 0) {
      params.push_back(L' ');
    }
    params += QuoteArg(NormalizeWinPath(raw_paths[i]));
  }
  const INT_PTR rc = reinterpret_cast<INT_PTR>(::ShellExecuteW(
      nullptr, L"open", wide_app.c_str(), params.c_str(), nullptr,
      SW_SHOWNORMAL));
  return rc > 32;
}

void AppendRegistryVerbs(HKEY root,
                         const std::wstring& shell_subkey,
                         const std::string& group,
                         std::set<std::string>& seen_ids,
                         flutter::EncodableList& out,
                         int depth = 0) {
  if (depth > 2) {
    return;
  }
  HKEY shell_key = nullptr;
  if (::RegOpenKeyExW(root, shell_subkey.c_str(), 0,
                      KEY_ENUMERATE_SUB_KEYS | KEY_READ,
                      &shell_key) != ERROR_SUCCESS) {
    return;
  }

  DWORD index = 0;
  wchar_t verb_name[256];
  while (true) {
    DWORD name_len = 256;
    const LONG status = ::RegEnumKeyExW(shell_key, index++, verb_name, &name_len,
                                        nullptr, nullptr, nullptr, nullptr);
    if (status != ERROR_SUCCESS) {
      break;
    }

    const std::wstring verb(verb_name, name_len);
    const std::wstring verb_lower = ToLowerWide(verb);
    if (depth == 0 &&
        (verb_lower == L"open" || verb_lower == L"opennewprocess" ||
         verb_lower == L"openas" || verb_lower == L"opennewwindow" ||
         verb_lower == L"edit" || verb_lower == L"print" ||
         verb_lower == L"printto" || verb_lower == L"explore" ||
         verb_lower == L"find" || verb_lower == L"properties" ||
         verb_lower == L"runas" || verb_lower == L"runasuser")) {
      continue;
    }

    const std::wstring verb_key_path = shell_subkey + L"\\" + verb;
    if (RegValueExists(root, verb_key_path, L"LegacyDisable") ||
        RegValueExists(root, verb_key_path, L"ProgrammaticAccessOnly")) {
      continue;
    }

    const bool is_set_wallpaper = (verb_lower == L"setdesktopwallpaper");
    const std::wstring cmd_key_path = verb_key_path + L"\\command";
    // Skip verbs that rely on COM DelegateExecute / DropTarget (their default
    // command is often a placeholder like Explorer.exe), except
    // setdesktopwallpaper which we execute natively via SystemParametersInfoW.
    if (!is_set_wallpaper &&
        (RegValueExists(root, cmd_key_path, L"DelegateExecute") ||
         RegValueExists(root, cmd_key_path, L"DropTarget"))) {
      continue;
    }

    const std::wstring label = ResolveVerbLabel(root, verb_key_path, verb);
    if (label.empty()) {
      continue;
    }

    // Check for cascading submenus via ExtendedSubCommandsKey or nested \shell
    const std::wstring ext_sub_key =
        ReadRegString(root, verb_key_path, L"ExtendedSubCommandsKey");
    if (!ext_sub_key.empty()) {
      const std::string sub_group =
          group.empty() ? WideToUtf8(label) : group;
      AppendRegistryVerbs(HKEY_CLASSES_ROOT, ext_sub_key + L"\\shell",
                          sub_group, seen_ids, out, depth + 1);
      continue;
    }

    // Check for CommandStore SubCommands list (semicolon-separated)
    const std::wstring sub_commands =
        ReadRegString(root, verb_key_path, L"SubCommands");
    if (!sub_commands.empty()) {
      const std::string sub_group =
          group.empty() ? WideToUtf8(label) : group;
      size_t start = 0;
      while (start < sub_commands.size()) {
        size_t semi = sub_commands.find(L';', start);
        std::wstring token = sub_commands.substr(
            start, semi == std::wstring::npos ? std::wstring::npos
                                              : semi - start);
        while (!token.empty() && token.front() == L' ') {
          token.erase(token.begin());
        }
        while (!token.empty() && token.back() == L' ') {
          token.pop_back();
        }
        if (!token.empty()) {
          const std::wstring store_key =
              L"SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Explorer\\"
              L"CommandStore\\shell\\" +
              token;
          const std::wstring cmd =
              ReadRegString(HKEY_LOCAL_MACHINE, store_key + L"\\command",
                            nullptr);
          if (!cmd.empty()) {
            const std::wstring sub_label =
                ResolveVerbLabel(HKEY_LOCAL_MACHINE, store_key, token);
            const std::string sub_id =
                "winverb:cmdstore:" + WideToUtf8(ToLowerWide(token));
            if (!sub_label.empty() && seen_ids.insert(sub_id).second) {
              flutter::EncodableMap entry;
              entry[flutter::EncodableValue("id")] =
                  flutter::EncodableValue(sub_id);
              entry[flutter::EncodableValue("label")] =
                  flutter::EncodableValue(WideToUtf8(sub_label));
              entry[flutter::EncodableValue("source")] =
                  flutter::EncodableValue(std::string("system"));
              entry[flutter::EncodableValue("group")] =
                  flutter::EncodableValue(sub_group);
              entry[flutter::EncodableValue("command")] =
                  flutter::EncodableValue(WideToUtf8(cmd));
              out.push_back(flutter::EncodableValue(entry));
            }
          }
        }
        if (semi == std::wstring::npos) {
          break;
        }
        start = semi + 1;
      }
      continue;
    }

    const std::wstring command =
        is_set_wallpaper ? std::wstring(L"builtin:setdesktopwallpaper")
                         : ReadRegString(root, cmd_key_path, nullptr);
    if (command.empty()) {
      continue;
    }

    const std::string id =
        "winverb:" + WideToUtf8(ToLowerWide(verb_key_path));
    if (!seen_ids.insert(id).second) {
      continue;
    }

    flutter::EncodableMap entry;
    entry[flutter::EncodableValue("id")] = flutter::EncodableValue(id);
    entry[flutter::EncodableValue("label")] =
        flutter::EncodableValue(WideToUtf8(label));
    entry[flutter::EncodableValue("source")] =
        flutter::EncodableValue(std::string("system"));
    entry[flutter::EncodableValue("group")] = flutter::EncodableValue(group);
    entry[flutter::EncodableValue("command")] =
        flutter::EncodableValue(WideToUtf8(command));
    out.push_back(flutter::EncodableValue(entry));
  }

  ::RegCloseKey(shell_key);
}

flutter::EncodableList GetSystemActionsImpl(
    const std::vector<std::string>& raw_paths,
    bool is_background) {
  flutter::EncodableList results;
  std::set<std::string> seen_ids;

  if (is_background) {
    AppendRegistryVerbs(HKEY_CURRENT_USER,
                        L"Software\\Classes\\Directory\\Background\\shell", "",
                        seen_ids, results);
    AppendRegistryVerbs(HKEY_CLASSES_ROOT, L"Directory\\Background\\shell", "",
                        seen_ids, results);
    return results;
  }

  if (raw_paths.empty()) {
    return results;
  }

  const std::wstring first_path = NormalizeWinPath(raw_paths.front());
  std::error_code ec;
  const bool is_dir = std::filesystem::is_directory(first_path, ec);

  if (is_dir) {
    AppendRegistryVerbs(HKEY_CURRENT_USER,
                        L"Software\\Classes\\Directory\\shell", "", seen_ids,
                        results);
    AppendRegistryVerbs(HKEY_CLASSES_ROOT, L"Directory\\shell", "", seen_ids,
                        results);
  } else {
    const std::wstring ext =
        ToLowerWide(std::filesystem::path(first_path).extension().wstring());
    if (!ext.empty()) {
      const std::wstring prog_id = ResolveProgIdForExtension(ext);
      if (!prog_id.empty()) {
        AppendRegistryVerbs(HKEY_CURRENT_USER,
                            L"Software\\Classes\\" + prog_id + L"\\shell", "",
                            seen_ids, results);
        AppendRegistryVerbs(HKEY_CLASSES_ROOT, prog_id + L"\\shell", "",
                            seen_ids, results);
      }
      AppendRegistryVerbs(HKEY_CURRENT_USER,
                          L"Software\\Classes\\SystemFileAssociations\\" + ext +
                              L"\\shell",
                          "", seen_ids, results);
      AppendRegistryVerbs(HKEY_CLASSES_ROOT,
                          L"SystemFileAssociations\\" + ext + L"\\shell", "",
                          seen_ids, results);
    }
    AppendRegistryVerbs(HKEY_CURRENT_USER, L"Software\\Classes\\*\\shell", "",
                        seen_ids, results);
    AppendRegistryVerbs(HKEY_CLASSES_ROOT, L"*\\shell", "", seen_ids, results);
  }

  AppendRegistryVerbs(HKEY_CURRENT_USER,
                      L"Software\\Classes\\AllFilesystemObjects\\shell", "",
                      seen_ids, results);
  AppendRegistryVerbs(HKEY_CLASSES_ROOT, L"AllFilesystemObjects\\shell", "",
                      seen_ids, results);

  {
    std::lock_guard<std::mutex> lock(g_actions_cache_mutex);
    if (g_discovered_actions_cache.size() > 2048) {
      g_discovered_actions_cache.clear();
    }
    for (const auto& item : results) {
      const auto* map = std::get_if<flutter::EncodableMap>(&item);
      if (map == nullptr) continue;
      const std::string id = ExtractString(*map, "id");
      const std::string cmd = ExtractString(*map, "command");
      if (!id.empty() && !cmd.empty()) {
        g_discovered_actions_cache[id] = cmd;
      }
    }
  }
  return results;
}

std::wstring ExpandCommandTemplate(const std::wstring& tmpl,
                                   const std::wstring& target,
                                   const std::wstring& cwd) {
  std::wstring out;
  out.reserve(tmpl.size() + target.size() + 16);
  bool replaced = false;
  for (size_t i = 0; i < tmpl.size(); ++i) {
    // Handle quoted placeholder tokens like "%1", "%L", "%V", "%W" by
    // unwrapping the outer quotes and applying proper Win32 argument quoting
    // (escaping embedded quotes and trailing backslashes such as C:\).
    if (tmpl[i] == L'"' && i + 3 < tmpl.size() && tmpl[i + 1] == L'%' &&
        tmpl[i + 3] == L'"') {
      const wchar_t next = tmpl[i + 2];
      if (next == L'1' || next == L'L' || next == L'l') {
        out += QuoteArg(target);
        replaced = true;
        i += 3;
        continue;
      }
      if (next == L'V' || next == L'v' || next == L'W' || next == L'w') {
        out += QuoteArg(cwd.empty() ? target : cwd);
        replaced = true;
        i += 3;
        continue;
      }
    }
    if (tmpl[i] == L'%' && i + 1 < tmpl.size()) {
      const wchar_t next = tmpl[i + 1];
      if (next == L'1' || next == L'L' || next == L'l') {
        out += QuoteArg(target);
        replaced = true;
        ++i;
        continue;
      }
      if (next == L'V' || next == L'v' || next == L'W' || next == L'w') {
        out += QuoteArg(cwd.empty() ? target : cwd);
        replaced = true;
        ++i;
        continue;
      }
      if (next == L'%') {
        out.push_back(L'%');
        ++i;
        continue;
      }
    }
    out.push_back(tmpl[i]);
  }
  if (!replaced && !target.empty()) {
    out.push_back(L' ');
    out += QuoteArg(target);
  }
  return out;
}

bool RunCommandLine(std::wstring cmd_line,
                    const std::wstring& cwd,
                    const wchar_t* application_name = nullptr) {
  STARTUPINFOW si = {};
  si.cb = sizeof(si);
  si.dwFlags = STARTF_USESHOWWINDOW;
  si.wShowWindow = SW_SHOWNORMAL;
  PROCESS_INFORMATION pi = {};
  const wchar_t* cwd_ptr = cwd.empty() ? nullptr : cwd.c_str();
  if (::CreateProcessW(application_name, cmd_line.data(), nullptr, nullptr,
                       FALSE, CREATE_NEW_CONSOLE, nullptr, cwd_ptr, &si, &pi)) {
    ::CloseHandle(pi.hThread);
    ::CloseHandle(pi.hProcess);
    return true;
  }
  return false;
}

bool RunSystemActionImpl(const std::string& id,
                         const std::vector<std::string>& raw_paths,
                         const std::string& raw_cwd) {
  if (id.empty()) {
    return false;
  }

  std::string trusted_command;
  {
    std::lock_guard<std::mutex> lock(g_actions_cache_mutex);
    const auto it = g_discovered_actions_cache.find(id);
    if (it == g_discovered_actions_cache.end()) {
      return false;
    }
    trusted_command = it->second;
  }
  if (trusted_command.empty()) {
    return false;
  }

  const std::wstring cwd =
      raw_cwd.empty() ? L"" : NormalizeWinPath(raw_cwd);
  const std::wstring target =
      raw_paths.empty() ? cwd : NormalizeWinPath(raw_paths.front());

  if (trusted_command == "builtin:setdesktopwallpaper") {
    if (target.empty()) {
      return false;
    }
    return ::SystemParametersInfoW(
               SPI_SETDESKWALLPAPER, 0,
               const_cast<wchar_t*>(target.c_str()),
               SPIF_UPDATEINIFILE | SPIF_SENDCHANGE) != FALSE;
  }

  const std::wstring command = Utf8ToWide(trusted_command);
  std::wstring effective_cwd = cwd;
  if (effective_cwd.empty() && !target.empty()) {
    std::error_code ec;
    if (std::filesystem::is_directory(target, ec)) {
      effective_cwd = target;
    } else {
      effective_cwd = std::filesystem::path(target).parent_path().wstring();
    }
  }

  const std::wstring expanded =
      ExpandCommandTemplate(command, target, effective_cwd);
  return RunCommandLine(expanded, effective_cwd);
}

std::wstring LowerExt(const std::wstring& path) {
  std::wstring ext = std::filesystem::path(path).extension().wstring();
  for (wchar_t& ch : ext) {
    ch = static_cast<wchar_t>(::towlower(ch));
  }
  return ext;
}

bool IsExecutableFileImpl(const std::string& raw_path) {
  if (raw_path.empty()) {
    return false;
  }
  const std::wstring path = NormalizeWinPath(raw_path);
  std::error_code ec;
  if (path.empty() || !std::filesystem::exists(path, ec) ||
      std::filesystem::is_directory(path, ec)) {
    return false;
  }
  const std::wstring ext = LowerExt(path);
  const wchar_t* kExecExts[] = {
      L".exe", L".com", L".bat", L".cmd", L".msi",
      L".ps1", L".vbs", L".js",  L".wsf", L".msc",
      L".scr",
  };
  for (const wchar_t* cand : kExecExts) {
    if (ext == cand) {
      return true;
    }
  }
  return false;
}

bool RunExecutableFileImpl(const std::string& raw_path,
                           bool in_terminal,
                           bool as_admin) {
  if (!IsExecutableFileImpl(raw_path)) {
    return false;
  }
  const std::wstring path = NormalizeWinPath(raw_path);
  const std::wstring dir = std::filesystem::path(path).parent_path().wstring();
  const std::wstring ext = LowerExt(path);
  const wchar_t* verb = as_admin ? L"runas" : L"open";

  if (!in_terminal) {
    if (ext == L".ps1") {
      const std::wstring ps_exe =
          BuildSystem32FilePath(L"WindowsPowerShell\\v1.0\\powershell.exe");
      if (ps_exe.empty()) {
        return false;
      }
      const std::wstring params =
          L"-ExecutionPolicy Bypass -File " + QuoteArg(path);
      if (as_admin) {
        const INT_PTR rc = reinterpret_cast<INT_PTR>(::ShellExecuteW(
            nullptr, L"runas", ps_exe.c_str(), params.c_str(),
            dir.empty() ? nullptr : dir.c_str(), SW_SHOWNORMAL));
        return rc > 32;
      }
      std::wstring ps_cmd = QuoteArg(ps_exe) + L" " + params;
      return RunCommandLine(ps_cmd, dir, ps_exe.c_str());
    }
    const INT_PTR rc = reinterpret_cast<INT_PTR>(::ShellExecuteW(
        nullptr, verb, path.c_str(), nullptr,
        dir.empty() ? nullptr : dir.c_str(), SW_SHOWNORMAL));
    return rc > 32;
  }

  wchar_t local_app_data[MAX_PATH] = {};
  const bool has_local_app_data =
      ::GetEnvironmentVariableW(L"LOCALAPPDATA", local_app_data, MAX_PATH) > 0;
  std::error_code ec;
  const std::wstring wt_path =
      has_local_app_data
          ? (std::wstring(local_app_data) + L"\\Microsoft\\WindowsApps\\wt.exe")
          : L"";
  const bool has_wt =
      !as_admin && !wt_path.empty() && std::filesystem::exists(wt_path, ec);

  if (ext == L".ps1") {
    const std::wstring ps_exe =
        BuildSystem32FilePath(L"WindowsPowerShell\\v1.0\\powershell.exe");
    if (ps_exe.empty()) {
      return false;
    }
    const std::wstring ps_args =
        L"-NoExit -ExecutionPolicy Bypass -File " + QuoteArg(path);
    if (as_admin) {
      const INT_PTR rc = reinterpret_cast<INT_PTR>(::ShellExecuteW(
          nullptr, L"runas", ps_exe.c_str(), ps_args.c_str(),
          dir.empty() ? nullptr : dir.c_str(), SW_SHOWNORMAL));
      return rc > 32;
    }
    if (has_wt) {
      const std::wstring params =
          L"-d " + QuoteArg(dir) + L" -- " + QuoteArg(ps_exe) + L" " + ps_args;
      const INT_PTR rc = reinterpret_cast<INT_PTR>(::ShellExecuteW(
          nullptr, L"open", wt_path.c_str(), params.c_str(),
          dir.empty() ? nullptr : dir.c_str(), SW_SHOWNORMAL));
      if (rc > 32) {
        return true;
      }
    }
    std::wstring ps_cmd = QuoteArg(ps_exe) + L" " + ps_args;
    return RunCommandLine(ps_cmd, dir, ps_exe.c_str());
  }

  const std::wstring cmd_exe = BuildSystem32FilePath(L"cmd.exe");
  if (cmd_exe.empty()) {
    return false;
  }
  // Reject cmd.exe metacharacters when invoking `/K` directly to prevent
  // `%VAR%`, `&`, `^`, or newline expansion inside file paths.
  if (path.find_first_of(L"&|<>^%!\r\n") != std::wstring::npos) {
    return false;
  }
  if (as_admin) {
    const std::wstring cmd_args = L"/K " + QuoteArg(path);
    const INT_PTR rc = reinterpret_cast<INT_PTR>(::ShellExecuteW(
        nullptr, L"runas", cmd_exe.c_str(), cmd_args.c_str(),
        dir.empty() ? nullptr : dir.c_str(), SW_SHOWNORMAL));
    return rc > 32;
  }
  if (has_wt) {
    const std::wstring params = L"-d " + QuoteArg(dir) + L" -- " +
                                QuoteArg(cmd_exe) + L" /K " + QuoteArg(path);
    const INT_PTR rc = reinterpret_cast<INT_PTR>(::ShellExecuteW(
        nullptr, L"open", wt_path.c_str(), params.c_str(),
        dir.empty() ? nullptr : dir.c_str(), SW_SHOWNORMAL));
    if (rc > 32) {
      return true;
    }
  }
  std::wstring cmd = QuoteArg(cmd_exe) + L" /K " + QuoteArg(path);
  return RunCommandLine(cmd, dir, cmd_exe.c_str());
}

bool OpenInTerminalImpl(const std::string& raw_path) {
  if (raw_path.empty()) {
    return false;
  }
  const std::wstring raw_dir = NormalizeWinPath(raw_path);
  std::error_code ec;
  const std::wstring dir =
      std::filesystem::is_directory(raw_dir, ec)
          ? raw_dir
          : std::filesystem::path(raw_dir).parent_path().wstring();
  if (dir.empty()) {
    return false;
  }

  // 1. Prefer Windows Terminal (wt.exe) resolved exclusively from trusted
  //    system/LocalAppData locations so an untrusted wt.exe inside `dir`
  //    cannot be hijacked via binary planting.
  wchar_t local_app_data[MAX_PATH] = {};
  if (::GetEnvironmentVariableW(L"LOCALAPPDATA", local_app_data, MAX_PATH) >
      0) {
    const std::wstring wt_path =
        std::wstring(local_app_data) + L"\\Microsoft\\WindowsApps\\wt.exe";
    if (std::filesystem::exists(wt_path, ec)) {
      const std::wstring params = L"-d " + QuoteArg(dir);
      const INT_PTR rc = reinterpret_cast<INT_PTR>(::ShellExecuteW(
          nullptr, L"open", wt_path.c_str(), params.c_str(), dir.c_str(),
          SW_SHOWNORMAL));
      if (rc > 32) {
        return true;
      }
    }
  }

  // 2. Fallback to PowerShell using its absolute System32 path and setting the
  //    working directory via CreateProcessW's lpCurrentDirectory (zero string
  //    interpolation into PowerShell syntax).
  {
    const std::wstring ps_exe =
        BuildSystem32FilePath(L"WindowsPowerShell\\v1.0\\powershell.exe");
    std::wstring ps_cmd = QuoteArg(ps_exe) + L" -NoExit";
    if (RunCommandLine(ps_cmd, dir, ps_exe.c_str())) {
      return true;
    }
  }

  // 3. Final fallback to cmd.exe using its absolute System32 path and
  //    lpCurrentDirectory (no `cd /d` expansion of %ENV%).
  const std::wstring cmd_exe = BuildSystem32FilePath(L"cmd.exe");
  std::wstring cmd = QuoteArg(cmd_exe) + L" /K";
  return RunCommandLine(cmd, dir, cmd_exe.c_str());
}

bool RevealInFileManagerImpl(const std::string& raw_path) {
  if (raw_path.empty()) {
    return false;
  }
  const std::wstring target = NormalizeWinPath(raw_path);
  std::error_code ec;
  const bool is_dir = std::filesystem::is_directory(target, ec);
  if (!is_dir) {
    ScopedComInit com;
    PIDLIST_ABSOLUTE pidl = ::ILCreateFromPathW(target.c_str());
    if (pidl != nullptr) {
      const HRESULT hr = ::SHOpenFolderAndSelectItems(pidl, 0, nullptr, 0);
      ::ILFree(pidl);
      if (SUCCEEDED(hr)) {
        return true;
      }
    }
  }
  const std::wstring explorer_exe = BuildWindowsFilePath(L"explorer.exe");
  const std::wstring params =
      is_dir ? QuoteArg(target) : (L"/select," + QuoteArg(target));
  const INT_PTR rc = reinterpret_cast<INT_PTR>(::ShellExecuteW(
      nullptr, L"open", explorer_exe.c_str(), params.c_str(), nullptr,
      SW_SHOWNORMAL));
  return rc > 32;
}

std::string CreateShortcutImpl(const std::string& raw_target,
                               const std::string& raw_dest_dir) {
  if (raw_target.empty()) {
    return "";
  }
  ScopedComInit com;
  const std::filesystem::path target_path(NormalizeWinPath(raw_target));
  std::error_code ec;
  if (!std::filesystem::exists(target_path, ec)) {
    return "";
  }

  const bool is_dir = std::filesystem::is_directory(target_path, ec);
  std::filesystem::path dest_dir = raw_dest_dir.empty()
                                       ? target_path.parent_path()
                                       : std::filesystem::path(
                                             NormalizeWinPath(raw_dest_dir));
  if (dest_dir.empty()) {
    return "";
  }

  const std::wstring base_name = target_path.filename().wstring().empty()
                                     ? L"Shortcut"
                                     : target_path.filename().wstring();
  std::filesystem::path link_path = dest_dir / (base_name + L".lnk");
  int suffix = 2;
  while (std::filesystem::exists(link_path, ec) && suffix < 1000) {
    link_path = dest_dir /
                (base_name + L" (" + std::to_wstring(suffix++) + L").lnk");
  }

  ComPtr<IShellLinkW> shell_link;
  HRESULT hr = ::CoCreateInstance(CLSID_ShellLink, nullptr,
                                  CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(&shell_link));
  if (FAILED(hr) || !shell_link) {
    return "";
  }

  shell_link->SetPath(target_path.wstring().c_str());
  const std::wstring working_dir =
      is_dir ? target_path.wstring() : target_path.parent_path().wstring();
  if (!working_dir.empty()) {
    shell_link->SetWorkingDirectory(working_dir.c_str());
  }

  ComPtr<IPersistFile> persist_file;
  hr = shell_link.As(&persist_file);
  if (FAILED(hr) || !persist_file) {
    return "";
  }

  hr = persist_file->Save(link_path.wstring().c_str(), TRUE);
  if (FAILED(hr)) {
    return "";
  }
  return WideToUtf8(link_path.wstring());
}

}  // namespace

FileActionsBridge::FileActionsBridge(
    flutter::PluginRegistrarWindows* registrar)
    : registrar_(registrar) {
  if (registrar_ == nullptr) {
    return;
  }
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      registrar_->messenger(), kFileActionsChannelName,
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });
}

FileActionsBridge::~FileActionsBridge() {
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
  }
}

void FileActionsBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());

  if (method == "getOpenWithApps") {
    if (args == nullptr) {
      result->Success(flutter::EncodableValue(flutter::EncodableList()));
      return;
    }
    const auto paths = ExtractStringList(*args, "paths");
    result->Success(flutter::EncodableValue(GetOpenWithAppsImpl(paths)));
    return;
  }

  if (method == "openWithApp") {
    if (args == nullptr) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    const std::string app_id = ExtractString(*args, "appId");
    const auto paths = ExtractStringList(*args, "paths");
    result->Success(flutter::EncodableValue(OpenWithAppImpl(app_id, paths)));
    return;
  }

  if (method == "showOpenWithDialog") {
    if (args == nullptr) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    const auto paths = ExtractStringList(*args, "paths");
    if (paths.empty()) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    const std::wstring target = NormalizeWinPath(paths.front());
    if (target.empty()) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    HWND hwnd = nullptr;
    if (registrar_ != nullptr && registrar_->GetView() != nullptr) {
      hwnd = GetTopLevelWindowForView(registrar_->GetView()->GetNativeWindow());
    }
    OPENASINFO info = {};
    info.pcszFile = target.c_str();
    info.pcszClass = nullptr;
    info.oaifInFlags = OAIF_ALLOW_REGISTRATION | OAIF_EXEC;
    const HRESULT hr = ::SHOpenWithDialog(hwnd, &info);
    // HRESULT_FROM_WIN32(ERROR_CANCELLED) means user closed dialog cleanly.
    const bool ok = SUCCEEDED(hr) || hr == HRESULT_FROM_WIN32(ERROR_CANCELLED);
    result->Success(flutter::EncodableValue(ok));
    return;
  }

  if (method == "getSystemActions") {
    if (args == nullptr) {
      result->Success(flutter::EncodableValue(flutter::EncodableList()));
      return;
    }
    const auto paths = ExtractStringList(*args, "paths");
    const bool is_background = ExtractBool(*args, "isBackground", false);
    result->Success(
        flutter::EncodableValue(GetSystemActionsImpl(paths, is_background)));
    return;
  }

  if (method == "runSystemAction") {
    if (args == nullptr) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    const std::string id = ExtractString(*args, "id");
    const auto paths = ExtractStringList(*args, "paths");
    const std::string cwd = ExtractString(*args, "currentDirectory");
    result->Success(
        flutter::EncodableValue(RunSystemActionImpl(id, paths, cwd)));
    return;
  }

  if (method == "isExecutable") {
    if (args == nullptr) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    const std::string path = ExtractString(*args, "path");
    result->Success(flutter::EncodableValue(IsExecutableFileImpl(path)));
    return;
  }

  if (method == "runExecutable") {
    if (args == nullptr) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    const std::string path = ExtractString(*args, "path");
    const bool in_terminal = ExtractBool(*args, "inTerminal", false);
    const bool as_admin = ExtractBool(*args, "asAdmin", false);
    result->Success(flutter::EncodableValue(
        RunExecutableFileImpl(path, in_terminal, as_admin)));
    return;
  }

  if (method == "openInTerminal") {
    if (args == nullptr) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    const std::string path = ExtractString(*args, "path");
    result->Success(flutter::EncodableValue(OpenInTerminalImpl(path)));
    return;
  }

  if (method == "revealInFileManager") {
    if (args == nullptr) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    const std::string path = ExtractString(*args, "path");
    result->Success(flutter::EncodableValue(RevealInFileManagerImpl(path)));
    return;
  }

  if (method == "createShortcut") {
    if (args == nullptr) {
      result->Success();
      return;
    }
    const std::string path = ExtractString(*args, "path");
    const std::string dest_dir = ExtractString(*args, "destinationDir");
    const std::string created = CreateShortcutImpl(path, dest_dir);
    if (created.empty()) {
      result->Success();
    } else {
      result->Success(flutter::EncodableValue(created));
    }
    return;
  }

  result->NotImplemented();
}

}  // namespace libadwaitter
