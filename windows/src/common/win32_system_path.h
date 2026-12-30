#ifndef LIBADWAITTER_COMMON_WIN32_SYSTEM_PATH_H_
#define LIBADWAITTER_COMMON_WIN32_SYSTEM_PATH_H_

#include <windows.h>

#include <string>

namespace libadwaitter {

/// Builds an absolute path inside the Windows System32 directory.
///
/// Returns an empty string if `GetSystemDirectoryW` fails so callers never
/// fall back to a relative `$PATH` lookup.
inline std::wstring BuildSystem32Path(const wchar_t* relative_path) {
  wchar_t sys_dir[MAX_PATH]{};
  const UINT len = ::GetSystemDirectoryW(sys_dir, MAX_PATH);
  if (len == 0 || len >= MAX_PATH) {
    return std::wstring();
  }
  std::wstring out(sys_dir, len);
  if (out.back() != L'\\') {
    out.push_back(L'\\');
  }
  if (relative_path != nullptr) {
    out.append(relative_path);
  }
  return out;
}

}  // namespace libadwaitter

#endif  // LIBADWAITTER_COMMON_WIN32_SYSTEM_PATH_H_
