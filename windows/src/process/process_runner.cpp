#include "process/process_runner.h"

#include <windows.h>

#include <cstdio>
#include <thread>
#include <utility>

#include "common/portal_result.h"

namespace libadwaitter {

namespace {

std::string ReadPipeToString(HANDLE pipe) {
  std::string out;
  if (pipe == nullptr || pipe == INVALID_HANDLE_VALUE) {
    return out;
  }
  char buf[4096];
  DWORD bytes_read = 0;
  while (::ReadFile(pipe, buf, sizeof(buf), &bytes_read, nullptr) != FALSE &&
         bytes_read > 0) {
    out.append(buf, bytes_read);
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
  return std::string(ptr, len);
}

ProcessRunResult RunProcessSync(const std::string& executable,
                                const std::vector<std::string>& arguments,
                                const std::string& working_directory,
                                bool detached) {
  ProcessRunResult result;
  const std::wstring wide_exe = Utf8ToWide(executable);
  if (wide_exe.empty()) {
    result.error_message = "Missing executable argument.";
    return result;
  }

  std::vector<std::wstring> wide_args;
  wide_args.reserve(arguments.size());
  for (const auto& arg : arguments) {
    wide_args.push_back(Utf8ToWide(arg));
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

  STARTUPINFOW si{};
  si.cb = sizeof(si);
  PROCESS_INFORMATION pi{};

  if (detached) {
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

  SECURITY_ATTRIBUTES sa{};
  sa.nLength = sizeof(sa);
  sa.bInheritHandle = TRUE;

  HANDLE stdout_read = nullptr;
  HANDLE stdout_write = nullptr;
  HANDLE stderr_read = nullptr;
  HANDLE stderr_write = nullptr;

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

  si.dwFlags = STARTF_USESTDHANDLES;
  si.hStdOutput = stdout_write;
  si.hStdError = stderr_write;
  si.hStdInput = nullptr;

  const BOOL created = ::CreateProcessW(
      nullptr, cmd_buf.data(), nullptr, nullptr, TRUE, CREATE_NO_WINDOW,
      nullptr, cwd_ptr, &si, &pi);
  const DWORD create_err = created == FALSE ? ::GetLastError() : ERROR_SUCCESS;

  ::CloseHandle(stdout_write);
  ::CloseHandle(stderr_write);

  if (created == FALSE) {
    ::CloseHandle(stdout_read);
    ::CloseHandle(stderr_read);
    result.error_message =
        FormatWin32ProcessError("Failed to launch command.", create_err);
    return result;
  }

  std::string raw_stderr;
  std::thread stderr_thread([stderr_read, &raw_stderr]() {
    raw_stderr = ReadPipeToString(stderr_read);
  });
  const std::string raw_stdout = ReadPipeToString(stdout_read);
  stderr_thread.join();

  ::WaitForSingleObject(pi.hProcess, INFINITE);
  DWORD exit_code = static_cast<DWORD>(-1);
  ::GetExitCodeProcess(pi.hProcess, &exit_code);

  ::CloseHandle(stdout_read);
  ::CloseHandle(stderr_read);
  ::CloseHandle(pi.hThread);
  ::CloseHandle(pi.hProcess);

  result.ok = true;
  result.exit_code = static_cast<int>(static_cast<int32_t>(exit_code));
  result.stdout_utf8 = DecodeConsoleOutputToUtf8(raw_stdout);
  result.stderr_utf8 = DecodeConsoleOutputToUtf8(raw_stderr);
  return result;
}

}  // namespace libadwaitter
