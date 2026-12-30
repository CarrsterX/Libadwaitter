#include "process/process_runner.h"

#include <windows.h>

#include <algorithm>
#include <cstdio>
#include <cwctype>
#include <mutex>
#include <thread>
#include <utility>

#include "common/portal_result.h"

namespace libadwaitter {

namespace {

std::mutex g_process_spawn_mutex;

bool IsBatchExecutable(const std::wstring& exe) {
  std::wstring lower = exe;
  while (!lower.empty() && (lower.back() == L' ' || lower.back() == L'.')) {
    lower.pop_back();
  }
  std::transform(lower.begin(), lower.end(), lower.begin(),
                 [](wchar_t c) { return static_cast<wchar_t>(::towlower(c)); });
  auto ends_with = [&](const wchar_t* suffix) {
    const size_t slen = std::wcslen(suffix);
    return lower.size() >= slen &&
           lower.compare(lower.size() - slen, slen, suffix) == 0;
  };
  return ends_with(L".bat") || ends_with(L".cmd");
}

bool HasBatchShellMetachar(const std::wstring& arg) {
  return arg.find_first_of(L"&|<>^%!\r\n") != std::wstring::npos;
}

std::string SanitizeToValidUtf8(const char* data, size_t len) {
  std::string out;
  out.reserve(len);
  size_t i = 0;
  while (i < len) {
    const uint8_t b0 = static_cast<uint8_t>(data[i]);
    if (b0 < 0x80) {
      out.push_back(static_cast<char>(b0));
      ++i;
      continue;
    }
    size_t seq_len = 0;
    uint32_t cp = 0;
    uint32_t min_cp = 0;
    if ((b0 & 0xE0) == 0xC0) {
      seq_len = 2;
      cp = b0 & 0x1F;
      min_cp = 0x80;
    } else if ((b0 & 0xF0) == 0xE0) {
      seq_len = 3;
      cp = b0 & 0x0F;
      min_cp = 0x800;
    } else if ((b0 & 0xF8) == 0xF0) {
      seq_len = 4;
      cp = b0 & 0x07;
      min_cp = 0x10000;
    } else {
      out.append("\xEF\xBF\xBD");
      ++i;
      continue;
    }
    bool valid = (i + seq_len <= len);
    for (size_t j = 1; valid && j < seq_len; ++j) {
      const uint8_t bj = static_cast<uint8_t>(data[i + j]);
      if ((bj & 0xC0) != 0x80) {
        valid = false;
      } else {
        cp = (cp << 6) | (bj & 0x3F);
      }
    }
    if (!valid || cp < min_cp || cp > 0x10FFFF ||
        (cp >= 0xD800 && cp <= 0xDFFF)) {
      out.append("\xEF\xBF\xBD");
      ++i;
      continue;
    }
    out.append(data + i, seq_len);
    i += seq_len;
  }
  return out;
}

constexpr size_t kMaxCapturedProcessBytes = 1024 * 1024;

void AppendBoundedRaw(std::string* target, const char* data, size_t len) {
  if (target == nullptr || data == nullptr || len == 0) {
    return;
  }
  if (target->size() >= kMaxCapturedProcessBytes) {
    return;
  }
  const size_t remaining = kMaxCapturedProcessBytes - target->size();
  target->append(data, std::min(len, remaining));
}

std::string ReadPipeStreaming(HANDLE pipe,
                              bool is_stderr,
                              const ProcessChunkCallback& on_chunk) {
  std::string out;
  if (pipe == nullptr || pipe == INVALID_HANDLE_VALUE) {
    return out;
  }
  char buf[4096];
  DWORD bytes_read = 0;
  while (::ReadFile(pipe, buf, sizeof(buf), &bytes_read, nullptr) != FALSE &&
         bytes_read > 0) {
    AppendBoundedRaw(&out, buf, static_cast<size_t>(bytes_read));
    if (on_chunk) {
      std::vector<uint8_t> chunk(
          reinterpret_cast<const uint8_t*>(buf),
          reinterpret_cast<const uint8_t*>(buf) + bytes_read);
      on_chunk(is_stderr, chunk);
    }
  }
  return out;
}

std::string FormatWin32ProcessError(const char* prefix, DWORD err) {
  LPWSTR msg_buf = nullptr;
  const DWORD chars = ::FormatMessageW(
      FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM |
          FORMAT_MESSAGE_IGNORE_INSERTS,
      nullptr, err, MAKELANGID(LANG_NEUTRAL, SUBLANG_DEFAULT),
      reinterpret_cast<LPWSTR>(&msg_buf), 0, nullptr);
  std::string details;
  if (chars > 0 && msg_buf != nullptr) {
    std::wstring wide(msg_buf, chars);
    while (!wide.empty() &&
           (wide.back() == L'\r' || wide.back() == L'\n' ||
            wide.back() == L' ')) {
      wide.pop_back();
    }
    details = WideToUtf8(wide);
  }
  if (msg_buf != nullptr) {
    ::LocalFree(msg_buf);
  }
  if (!details.empty()) {
    return std::string(prefix) + " " + details;
  }
  char code_buf[96]{};
  std::snprintf(code_buf, sizeof(code_buf), "%s (error %lu).", prefix,
                static_cast<unsigned long>(err));
  return std::string(code_buf);
}

std::string ConvertCodePageToUtf8(UINT code_page,
                                  DWORD flags,
                                  const char* data,
                                  size_t len) {
  if (data == nullptr || len == 0) {
    return std::string();
  }
  const int wide_len = ::MultiByteToWideChar(
      code_page, flags, data, static_cast<int>(len), nullptr, 0);
  if (wide_len <= 0) {
    return std::string();
  }
  std::wstring wide(static_cast<size_t>(wide_len), L'\0');
  if (::MultiByteToWideChar(code_page, flags, data, static_cast<int>(len),
                            &wide[0], wide_len) <= 0) {
    return std::string();
  }
  return WideToUtf8(wide);
}

}  // namespace

std::wstring QuoteWindowsArg(const std::wstring& arg) {
  if (!arg.empty() &&
      arg.find_first_of(L" \t\n\v\"") == std::wstring::npos) {
    return arg;
  }

  std::wstring out;
  out.reserve(arg.size() + 4);
  out.push_back(L'"');
  for (auto it = arg.begin();; ++it) {
    size_t backslashes = 0;
    while (it != arg.end() && *it == L'\\') {
      ++it;
      ++backslashes;
    }
    if (it == arg.end()) {
      out.append(backslashes * 2, L'\\');
      break;
    } else if (*it == L'"') {
      out.append(backslashes * 2 + 1, L'\\');
      out.push_back(L'"');
    } else {
      out.append(backslashes, L'\\');
      out.push_back(*it);
    }
  }
  out.push_back(L'"');
  return out;
}

std::wstring BuildWindowsCommandLine(
    const std::wstring& executable,
    const std::vector<std::wstring>& arguments) {
  std::wstring cmd = QuoteWindowsArg(executable);
  for (const auto& arg : arguments) {
    cmd.push_back(L' ');
    cmd.append(QuoteWindowsArg(arg));
  }
  return cmd;
}

std::string DecodeConsoleOutputToUtf8(const std::string& raw) {
  if (raw.empty()) {
    return std::string();
  }
  size_t offset = 0;
  if (raw.size() >= 3 && static_cast<unsigned char>(raw[0]) == 0xEF &&
      static_cast<unsigned char>(raw[1]) == 0xBB &&
      static_cast<unsigned char>(raw[2]) == 0xBF) {
    offset = 3;
  }
  if (offset >= raw.size()) {
    return std::string();
  }

  const char* ptr = raw.data() + offset;
  const size_t len = raw.size() - offset;
  if (::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, ptr,
                            static_cast<int>(len), nullptr, 0) > 0) {
    return std::string(ptr, len);
  }

  std::string converted = ConvertCodePageToUtf8(::GetOEMCP(), 0, ptr, len);
  if (!converted.empty()) {
    return converted;
  }
  converted = ConvertCodePageToUtf8(CP_ACP, 0, ptr, len);
  if (!converted.empty()) {
    return converted;
  }
  return SanitizeToValidUtf8(ptr, len);
}

bool IsWindowsBatchExecutable(const std::wstring& exe) {
  return IsBatchExecutable(exe);
}

bool IsWindowsAbsolutePath(const std::wstring& path) {
  if (path.size() >= 3) {
    const wchar_t c0 = path[0];
    const bool is_drive =
        (c0 >= L'A' && c0 <= L'Z') || (c0 >= L'a' && c0 <= L'z');
    if (is_drive && path[1] == L':' &&
        (path[2] == L'\\' || path[2] == L'/')) {
      return true;
    }
  }
  return (path.size() >= 2 &&
          ((path[0] == L'\\' && path[1] == L'\\') ||
           (path[0] == L'/' && path[1] == L'/')));
}

bool HasWindowsControlChars(const std::string& text) {
  for (char c : text) {
    const unsigned char ch = static_cast<unsigned char>(c);
    if (ch < 0x20 || ch == 0x7f) {
      return true;
    }
  }
  return false;
}

ProcessRunResult RunProcessStreaming(const std::string& executable,
                                     const std::vector<std::string>& arguments,
                                     const std::string& working_directory,
                                     bool detached,
                                     const ProcessStartedCallback& on_started,
                                     const ProcessChunkCallback& on_chunk) {
  ProcessRunResult result;
  if (executable.find('\0') != std::string::npos ||
      working_directory.find('\0') != std::string::npos) {
    result.error_message = "Arguments contain invalid NUL byte.";
    return result;
  }
  if (HasWindowsControlChars(executable)) {
    result.error_message = "Executable contains invalid control characters.";
    return result;
  }
  const std::wstring wide_exe = Utf8ToWide(executable);
  if (wide_exe.empty()) {
    result.error_message = "Missing executable argument.";
    return result;
  }

  const bool is_batch = IsBatchExecutable(wide_exe);
  std::vector<std::wstring> wide_args;
  wide_args.reserve(arguments.size());
  for (const auto& arg : arguments) {
    if (arg.find('\0') != std::string::npos) {
      result.error_message = "Command argument contains invalid NUL byte.";
      return result;
    }
    std::wstring warg = Utf8ToWide(arg);
    if (is_batch && HasBatchShellMetachar(warg)) {
      result.error_message =
          "Refusing shell metacharacters in batch script argument.";
      return result;
    }
    wide_args.push_back(std::move(warg));
  }
  std::wstring cmd_line = BuildWindowsCommandLine(wide_exe, wide_args);
  std::vector<wchar_t> cmd_buf(cmd_line.begin(), cmd_line.end());
  cmd_buf.push_back(L'\0');

  std::wstring wide_cwd;
  LPCWSTR cwd_ptr = nullptr;
  if (!working_directory.empty()) {
    wide_cwd = Utf8ToWide(working_directory);
    if (!wide_cwd.empty()) {
      cwd_ptr = wide_cwd.c_str();
    }
  }

  PROCESS_INFORMATION pi{};

  if (detached) {
    STARTUPINFOW si{};
    si.cb = sizeof(si);
    if (::CreateProcessW(nullptr, cmd_buf.data(), nullptr, nullptr, FALSE, 0,
                         nullptr, cwd_ptr, &si, &pi) == FALSE) {
      result.error_message = FormatWin32ProcessError(
          "Failed to launch command.", ::GetLastError());
      return result;
    }
    ::CloseHandle(pi.hThread);
    ::CloseHandle(pi.hProcess);
    result.ok = true;
    result.exit_code = 0;
    return result;
  }

  HANDLE stdout_read = nullptr;
  HANDLE stdout_write = nullptr;
  HANDLE stderr_read = nullptr;
  HANDLE stderr_write = nullptr;
  BOOL created = FALSE;
  DWORD create_err = ERROR_SUCCESS;

  {
    // Serialize pipe creation + inheritable handle-list spawn so concurrent
    // RunProcessSync calls never cross-inherit each other's pipe write ends.
    std::lock_guard<std::mutex> spawn_lock(g_process_spawn_mutex);

    SECURITY_ATTRIBUTES sa{};
    sa.nLength = sizeof(sa);
    sa.bInheritHandle = TRUE;

    if (::CreatePipe(&stdout_read, &stdout_write, &sa, 0) == FALSE ||
        ::CreatePipe(&stderr_read, &stderr_write, &sa, 0) == FALSE) {
      const DWORD err = ::GetLastError();
      if (stdout_read != nullptr) ::CloseHandle(stdout_read);
      if (stdout_write != nullptr) ::CloseHandle(stdout_write);
      if (stderr_read != nullptr) ::CloseHandle(stderr_read);
      if (stderr_write != nullptr) ::CloseHandle(stderr_write);
      result.error_message =
          FormatWin32ProcessError("Failed to create process pipes.", err);
      return result;
    }

    ::SetHandleInformation(stdout_read, HANDLE_FLAG_INHERIT, 0);
    ::SetHandleInformation(stderr_read, HANDLE_FLAG_INHERIT, 0);

    STARTUPINFOEXW siex{};
    siex.StartupInfo.cb = sizeof(STARTUPINFOEXW);
    siex.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
    siex.StartupInfo.hStdOutput = stdout_write;
    siex.StartupInfo.hStdError = stderr_write;
    siex.StartupInfo.hStdInput = nullptr;

    HANDLE inherit_handles[2] = {stdout_write, stderr_write};
    SIZE_T attr_size = 0;
    ::InitializeProcThreadAttributeList(nullptr, 1, 0, &attr_size);
    std::vector<BYTE> attr_buf(attr_size);
    LPPROC_THREAD_ATTRIBUTE_LIST attr_list = nullptr;
    DWORD creation_flags = CREATE_NO_WINDOW;
    if (attr_size > 0) {
      auto* candidate =
          reinterpret_cast<LPPROC_THREAD_ATTRIBUTE_LIST>(attr_buf.data());
      if (::InitializeProcThreadAttributeList(candidate, 1, 0, &attr_size) !=
          FALSE) {
        if (::UpdateProcThreadAttribute(
                candidate, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST,
                inherit_handles, sizeof(inherit_handles), nullptr,
                nullptr) != FALSE) {
          attr_list = candidate;
          siex.lpAttributeList = attr_list;
          creation_flags |= EXTENDED_STARTUPINFO_PRESENT;
        } else {
          ::DeleteProcThreadAttributeList(candidate);
        }
      }
    }

    created = ::CreateProcessW(
        nullptr, cmd_buf.data(), nullptr, nullptr, TRUE, creation_flags,
        nullptr, cwd_ptr, &siex.StartupInfo, &pi);
    create_err = created == FALSE ? ::GetLastError() : ERROR_SUCCESS;

    if (attr_list != nullptr) {
      ::DeleteProcThreadAttributeList(attr_list);
    }
    ::CloseHandle(stdout_write);
    ::CloseHandle(stderr_write);
  }

  if (created == FALSE) {
    ::CloseHandle(stdout_read);
    ::CloseHandle(stderr_read);
    result.error_message =
        FormatWin32ProcessError("Failed to launch command.", create_err);
    return result;
  }

  if (on_started) {
    on_started(pi.hProcess);
  }

  std::string raw_stderr;
  std::thread stderr_thread([stderr_read, &raw_stderr, &on_chunk]() {
    raw_stderr = ReadPipeStreaming(stderr_read, true, on_chunk);
  });
  const std::string raw_stdout =
      ReadPipeStreaming(stdout_read, false, on_chunk);
  stderr_thread.join();

  ::WaitForSingleObject(pi.hProcess, INFINITE);
  DWORD exit_code = static_cast<DWORD>(-1);
  ::GetExitCodeProcess(pi.hProcess, &exit_code);

  if (on_started) {
    on_started(nullptr);
  }

  ::CloseHandle(stdout_read);
  ::CloseHandle(stderr_read);
  ::CloseHandle(pi.hThread);
  ::CloseHandle(pi.hProcess);

  result.ok = true;
  result.process_started = true;
  result.exit_code = static_cast<int>(static_cast<int32_t>(exit_code));
  result.stdout_utf8 = DecodeConsoleOutputToUtf8(raw_stdout);
  result.stderr_utf8 = DecodeConsoleOutputToUtf8(raw_stderr);
  return result;
}

ProcessRunResult RunProcessSync(const std::string& executable,
                                const std::vector<std::string>& arguments,
                                const std::string& working_directory,
                                bool detached) {
  return RunProcessStreaming(executable, arguments, working_directory, detached,
                             nullptr, nullptr);
}

}  // namespace libadwaitter
