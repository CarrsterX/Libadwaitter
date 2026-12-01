#ifndef LIBADWAITTER_COMMON_PORTAL_RESULT_H_
#define LIBADWAITTER_COMMON_PORTAL_RESULT_H_

#include <flutter/encodable_value.h>
#include <windows.h>

#include <string>

namespace libadwaitter {

/// Builds a standardized `AdwPortalResult` map for `libadwaitter/portal`.
inline flutter::EncodableMap BuildPortalResult(
    const char* status,
    const flutter::EncodableValue* value = nullptr,
    const std::string* error_message = nullptr) {
  flutter::EncodableMap map;
  map[flutter::EncodableValue("status")] = flutter::EncodableValue(status);
  if (value != nullptr) {
    map[flutter::EncodableValue("value")] = *value;
  }
  if (error_message != nullptr && !error_message->empty()) {
    map[flutter::EncodableValue("errorMessage")] =
        flutter::EncodableValue(*error_message);
  }
  return map;
}

/// Converts a UTF-8 std::string to a UTF-16 std::wstring.
inline std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) {
    return std::wstring();
  }
  const int required = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (required <= 0) {
    return std::wstring();
  }
  std::wstring wide(static_cast<size_t>(required), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        &wide[0], required);
  return wide;
}

/// Converts a UTF-16 std::wstring to a UTF-8 std::string.
inline std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) {
    return std::string();
  }
  const int required = ::WideCharToMultiByte(
      CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()), nullptr, 0,
      nullptr, nullptr);
  if (required <= 0) {
    return std::string();
  }
  std::string utf8(static_cast<size_t>(required), '\0');
  ::WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
                        &utf8[0], required, nullptr, nullptr);
  return utf8;
}

}  // namespace libadwaitter

#endif  // LIBADWAITTER_COMMON_PORTAL_RESULT_H_
