#include "admin/elevation_service.h"

#include <objbase.h>
#include <sddl.h>
#include <shellapi.h>

#include <cstdio>
#include <cstring>
#include <string>
#include <thread>
#include <utility>

#include "common/portal_result.h"
#include "process/process_runner.h"

namespace libadwaitter {

namespace {

std::atomic<uint64_t> g_temp_file_seq{1};

bool IsProcessElevated() {
  HANDLE token = nullptr;
  if (::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token) ==
      FALSE) {
    return false;
  }
  TOKEN_ELEVATION elevation{};
  DWORD size = sizeof(elevation);
  const BOOL ok = ::GetTokenInformation(token, TokenElevation, &elevation,
                                        size, &size);
  ::CloseHandle(token);
  return ok != FALSE && elevation.TokenIsElevated != 0;
}

std::wstring BuildSystem32Path(const wchar_t* relative_path) {
  wchar_t sys_dir[MAX_PATH]{};
  const UINT len = ::GetSystemDirectoryW(sys_dir, MAX_PATH);
  if (len == 0 || len >= MAX_PATH) {
    return std::wstring(relative_path != nullptr ? relative_path : L"");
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

std::string FormatWin32ErrorCode(const char* prefix, DWORD err) {
  char buf[128]{};
  std::snprintf(buf, sizeof(buf), "%s (error %lu).", prefix,
                static_cast<unsigned long>(err));
  return std::string(buf);
}

std::wstring Base64EncodeUtf16Le(const std::wstring& text) {
  static constexpr wchar_t kTable[] =
      L"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  const auto* bytes = reinterpret_cast<const uint8_t*>(text.data());
  const size_t len = text.size() * sizeof(wchar_t);
  std::wstring out;
  out.reserve(((len + 2) / 3) * 4);

  for (size_t i = 0; i < len; i += 3) {
    const uint32_t b0 = bytes[i];
    const uint32_t b1 = (i + 1 < len) ? bytes[i + 1] : 0;
    const uint32_t b2 = (i + 2 < len) ? bytes[i + 2] : 0;
    const uint32_t triple = (b0 << 16) | (b1 << 8) | b2;

    out.push_back(kTable[(triple >> 18) & 0x3F]);
    out.push_back(kTable[(triple >> 12) & 0x3F]);
    out.push_back((i + 1 < len) ? kTable[(triple >> 6) & 0x3F] : L'=');
    out.push_back((i + 2 < len) ? kTable[triple & 0x3F] : L'=');
  }
  return out;
}

struct SecureTempSession {
  std::wstring dir_path;
  std::wstring out_path;
  std::wstring err_path;
  std::wstring ok_path;
  std::wstring script_path;
};

bool IsReparsePointPath(const std::wstring& path) {
  const DWORD attrs = ::GetFileAttributesW(path.c_str());
  return attrs != INVALID_FILE_ATTRIBUTES &&
         (attrs & FILE_ATTRIBUTE_REPARSE_POINT) != 0;
}

bool CreateSecureTempFile(const std::wstring& path,
                          SECURITY_ATTRIBUTES* sa,
                          const std::string* initial_bytes = nullptr) {
  HANDLE file = ::CreateFileW(
      path.c_str(), GENERIC_WRITE, 0, sa, CREATE_NEW,
      FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return false;
  }
  bool ok = true;
  if (initial_bytes != nullptr && !initial_bytes->empty()) {
    DWORD written = 0;
    ok = ::WriteFile(file, initial_bytes->data(),
                     static_cast<DWORD>(initial_bytes->size()), &written,
                     nullptr) != FALSE &&
         written == static_cast<DWORD>(initial_bytes->size());
  }
  ::CloseHandle(file);
  if (!ok) {
    ::DeleteFileW(path.c_str());
  }
  return ok;
}

bool CreateSecureTempSession(SecureTempSession* out_session,
                             std::string* out_error) {
  if (out_session == nullptr) return false;
  wchar_t temp_dir[MAX_PATH]{};
  const DWORD len = ::GetTempPathW(MAX_PATH, temp_dir);
  const std::wstring base_dir =
      (len > 0 && len < MAX_PATH) ? std::wstring(temp_dir, len)
                                  : std::wstring(L".\\");

  GUID guid{};
  wchar_t guid_str[64]{};
  if (SUCCEEDED(::CoCreateGuid(&guid)) &&
      ::StringFromGUID2(guid, guid_str, 64) > 0) {
    // Strip braces from GUID string for a clean directory name.
    std::wstring g(guid_str);
    if (!g.empty() && g.front() == L'{') g.erase(g.begin());
    if (!g.empty() && g.back() == L'}') g.pop_back();
    out_session->dir_path = base_dir + L"libadwaitter_uac_" + g;
  } else {
    const uint64_t seq = g_temp_file_seq.fetch_add(1);
    const DWORD pid = ::GetCurrentProcessId();
    wchar_t dir_name[96]{};
    std::swprintf(dir_name, 96, L"libadwaitter_uac_%lu_%llu_%llu",
                  static_cast<unsigned long>(pid),
                  static_cast<unsigned long long>(::GetTickCount64()),
                  static_cast<unsigned long long>(seq));
    out_session->dir_path = base_dir + std::wstring(dir_name);
  }

  // Restrict the private temp directory strictly to Owner, Built-in
  // Administrators, and SYSTEM (protected DACL, no inheritance from %TEMP%).
  PSECURITY_DESCRIPTOR sd = nullptr;
  SECURITY_ATTRIBUTES sa{};
  sa.nLength = sizeof(sa);
  sa.bInheritHandle = FALSE;
  if (::ConvertStringSecurityDescriptorToSecurityDescriptorW(
          L"D:P(A;OICI;FA;;;OW)(A;OICI;FA;;;BA)(A;OICI;FA;;;SY)",
          SDDL_REVISION_1, &sd, nullptr) == FALSE) {
    if (out_error != nullptr) {
      *out_error = FormatWin32ErrorCode(
          "Failed to build secure ACL for UAC temp directory",
          ::GetLastError());
    }
    return false;
  }
  sa.lpSecurityDescriptor = sd;

  const BOOL dir_ok = ::CreateDirectoryW(out_session->dir_path.c_str(), &sa);
  if (dir_ok == FALSE || IsReparsePointPath(out_session->dir_path)) {
    const DWORD err = ::GetLastError();
    ::LocalFree(sd);
    if (out_error != nullptr) {
      *out_error = FormatWin32ErrorCode(
          "Failed to create private UAC temp directory", err);
    }
    return false;
  }

  out_session->out_path = out_session->dir_path + L"\\out.txt";
  out_session->err_path = out_session->dir_path + L"\\err.txt";
  out_session->ok_path = out_session->dir_path + L"\\started.flag";
  out_session->script_path = out_session->dir_path + L"\\run.ps1";

  const bool files_ok =
      CreateSecureTempFile(out_session->out_path, &sa) &&
      CreateSecureTempFile(out_session->err_path, &sa);
  ::LocalFree(sd);
  if (!files_ok) {
    ::DeleteFileW(out_session->out_path.c_str());
    ::DeleteFileW(out_session->err_path.c_str());
    ::RemoveDirectoryW(out_session->dir_path.c_str());
    if (out_error != nullptr) {
      *out_error = "Failed to initialize private UAC output files.";
    }
    return false;
  }
  return true;
}

void CleanupSecureTempSession(const SecureTempSession& session) {
  if (!session.out_path.empty()) ::DeleteFileW(session.out_path.c_str());
  if (!session.err_path.empty()) ::DeleteFileW(session.err_path.c_str());
  if (!session.ok_path.empty()) ::DeleteFileW(session.ok_path.c_str());
  if (!session.script_path.empty()) ::DeleteFileW(session.script_path.c_str());
  if (!session.dir_path.empty()) ::RemoveDirectoryW(session.dir_path.c_str());
}

std::string ReadWholeFileAndDelete(const std::wstring& path) {
  std::string raw;
  if (!IsReparsePointPath(path)) {
    HANDLE file = ::CreateFileW(
        path.c_str(), GENERIC_READ,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr,
        OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OPEN_REPARSE_POINT,
        nullptr);
    if (file != INVALID_HANDLE_VALUE) {
      char buf[4096];
      DWORD bytes_read = 0;
      while (::ReadFile(file, buf, sizeof(buf), &bytes_read, nullptr) !=
                 FALSE &&
             bytes_read > 0) {
        raw.append(buf, bytes_read);
      }
      ::CloseHandle(file);
    }
  }
  ::DeleteFileW(path.c_str());
  return DecodeConsoleOutputToUtf8(raw);
}

flutter::EncodableMap BuildCommandResultMap(int exit_code,
                                            const std::string& stdout_utf8,
                                            const std::string& stderr_utf8) {
  flutter::EncodableMap val;
  val[flutter::EncodableValue("exitCode")] =
      flutter::EncodableValue(static_cast<int64_t>(exit_code));
  val[flutter::EncodableValue("stdout")] =
      flutter::EncodableValue(stdout_utf8);
  val[flutter::EncodableValue("stderr")] =
      flutter::EncodableValue(stderr_utf8);
  const flutter::EncodableValue wrapped(std::move(val));
  return BuildPortalResult("granted", &wrapped);
}

void PostTaskCompletion(const std::shared_ptr<ElevationService::SharedState>& state,
                        uint64_t request_id,
                        flutter::EncodableMap reply) {
  if (!state || !state->alive.load()) {
    return;
  }
  {
    std::lock_guard<std::mutex> lock(state->mutex);
    state->completed.push_back(
        ElevationService::CompletedPortalTask{request_id, std::move(reply)});
  }
  HWND hwnd = state->notify_hwnd.load();
  if (state->alive.load() && hwnd != nullptr && ::IsWindow(hwnd)) {
    ::PostMessageW(hwnd, ElevationService::kAdminTaskCompleteMessage, 0, 0);
  }
}

std::wstring BuildJoinedArguments(const std::vector<std::string>& arguments) {
  std::wstring joined;
  for (size_t i = 0; i < arguments.size(); ++i) {
    if (i > 0) {
      joined.push_back(L' ');
    }
    joined.append(QuoteWindowsArg(Utf8ToWide(arguments[i])));
  }
  return joined;
}

std::wstring BuildElevatedPowerShellScript(const std::wstring& exe_path,
                                           const std::wstring& joined_args,
                                           const std::wstring& out_path,
                                           const std::wstring& err_path,
                                           const std::wstring& ok_path) {
  // Pass all dynamic strings Base64-encoded (strictly ASCII [A-Za-z0-9+/=])
  // so no ASCII or Unicode PowerShell quote delimiter (U+0027, U+2018-U+201B)
  // can ever break out of string literals in the elevated PowerShell parser.
  const std::wstring out_b64 = Base64EncodeUtf16Le(out_path);
  const std::wstring err_b64 = Base64EncodeUtf16Le(err_path);
  const std::wstring ok_b64 = Base64EncodeUtf16Le(ok_path);
  const std::wstring exe_b64 = Base64EncodeUtf16Le(exe_path);
  const std::wstring args_b64 = Base64EncodeUtf16Le(joined_args);

  std::wstring script;
  script.reserve(1280 + out_b64.size() + err_b64.size() + ok_b64.size() +
                 exe_b64.size() + args_b64.size());
  script.append(L"$ErrorActionPreference = 'Stop'\n");
  script.append(
      L"$dec = { param([string]$s) "
      L"[System.Text.Encoding]::Unicode.GetString("
      L"[System.Convert]::FromBase64String($s)) }\n");
  script.append(
      L"$safeWrite = { param([string]$path, [string]$text) "
      L"$attr = [System.IO.File]::GetAttributes($path); "
      L"if (($attr -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { "
      L"throw 'Refusing to write to reparse point' }; "
      L"$utf8 = [System.Text.UTF8Encoding]::new($false); "
      L"$bytes = $utf8.GetBytes($text); "
      L"$fs = [System.IO.File]::Open($path, [System.IO.FileMode]::Truncate, "
      L"[System.IO.FileAccess]::Write, [System.IO.FileShare]::None); "
      L"try { $fs.Write($bytes, 0, $bytes.Length) } finally { $fs.Dispose() } "
      L"}\n");
  script.append(L"$outPath = & $dec '");
  script.append(out_b64);
  script.append(L"'\n$errPath = & $dec '");
  script.append(err_b64);
  script.append(L"'\n$okPath = & $dec '");
  script.append(ok_b64);
  script.append(L"'\ntry {\n");
  script.append(L"  $psi = [System.Diagnostics.ProcessStartInfo]::new()\n");
  script.append(L"  $psi.FileName = & $dec '");
  script.append(exe_b64);
  script.append(L"'\n");
  script.append(L"  $psi.Arguments = & $dec '");
  script.append(args_b64);
  script.append(L"'\n");
  script.append(L"  $psi.UseShellExecute = $false\n");
  script.append(L"  $psi.CreateNoWindow = $true\n");
  script.append(L"  $psi.RedirectStandardOutput = $true\n");
  script.append(L"  $psi.RedirectStandardError = $true\n");
  script.append(L"  $p = [System.Diagnostics.Process]::Start($psi)\n");
  script.append(
      L"  [System.IO.File]::WriteAllText($okPath, '1', "
      L"[System.Text.UTF8Encoding]::new($false))\n");
  script.append(L"  $errTask = $p.StandardError.ReadToEndAsync()\n");
  script.append(L"  $stdout = $p.StandardOutput.ReadToEnd()\n");
  script.append(L"  $stderr = $errTask.GetAwaiter().GetResult()\n");
  script.append(L"  $p.WaitForExit()\n");
  script.append(L"  & $safeWrite $outPath $stdout\n");
  script.append(L"  & $safeWrite $errPath $stderr\n");
  script.append(L"  exit $p.ExitCode\n");
  script.append(L"} catch {\n");
  script.append(L"  & $safeWrite $errPath $_.Exception.Message\n");
  script.append(L"  exit 1\n");
  script.append(L"}\n");
  return script;
}

flutter::EncodableMap MapShellExecuteFailure(DWORD err,
                                              bool allow_bool_false_value) {
  const flutter::EncodableValue false_val(false);
  const flutter::EncodableValue* val_ptr =
      allow_bool_false_value ? &false_val : nullptr;

  if (err == ERROR_CANCELLED) {
    const std::string msg = "Administrator prompt dismissed by user.";
    return BuildPortalResult("cancelled", val_ptr, &msg);
  }
  if (err == ERROR_ACCESS_DENIED) {
    const std::string msg = "Administrator authorization denied.";
    return BuildPortalResult("denied", val_ptr, &msg);
  }
  const std::string msg =
      FormatWin32ErrorCode("Failed to request Windows UAC elevation", err);
  return BuildPortalResult("error", nullptr, &msg);
}

}  // namespace

ElevationService::ElevationService()
    : shared_state_(std::make_shared<SharedState>()) {}

ElevationService::~ElevationService() {
  if (shared_state_) {
    shared_state_->alive.store(false);
    shared_state_->notify_hwnd.store(nullptr);
    std::lock_guard<std::mutex> lock(shared_state_->mutex);
    shared_state_->completed.clear();
  }
  for (auto& kv : pending_results_) {
    if (kv.second) {
      kv.second->Success(
          flutter::EncodableValue(BuildPortalResult("cancelled")));
    }
  }
  pending_results_.clear();
}

void ElevationService::SetNotifyWindow(HWND hwnd) {
  if (!shared_state_) {
    return;
  }
  shared_state_->notify_hwnd.store(hwnd);
  if (hwnd != nullptr && ::IsWindow(hwnd)) {
    bool has_completed = false;
    {
      std::lock_guard<std::mutex> lock(shared_state_->mutex);
      has_completed = !shared_state_->completed.empty();
    }
    if (has_completed) {
      ::PostMessageW(hwnd, kAdminTaskCompleteMessage, 0, 0);
    }
  }
}

uint64_t ElevationService::TrackPendingResult(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const uint64_t request_id = next_request_id_++;
  pending_results_.emplace(request_id, std::move(result));
  return request_id;
}

void ElevationService::DispatchCompletedTasks() {
  if (!shared_state_) {
    return;
  }
  std::vector<CompletedPortalTask> ready;
  {
    std::lock_guard<std::mutex> lock(shared_state_->mutex);
    ready.swap(shared_state_->completed);
  }
  for (auto& task : ready) {
    const auto it = pending_results_.find(task.request_id);
    if (it != pending_results_.end()) {
      if (it->second) {
        it->second->Success(flutter::EncodableValue(std::move(task.reply)));
      }
      pending_results_.erase(it);
    }
  }
}

void ElevationService::RequestAdminAuthorization(
    HWND parent_hwnd,
    bool allow_user_interaction,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (!result) {
    return;
  }

  if (IsProcessElevated()) {
    const flutter::EncodableValue granted_val(true);
    result->Success(
        flutter::EncodableValue(BuildPortalResult("granted", &granted_val)));
    return;
  }

  if (!allow_user_interaction) {
    const flutter::EncodableValue denied_val(false);
    const std::string msg =
        "Process is not running with elevated administrator privileges.";
    result->Success(flutter::EncodableValue(
        BuildPortalResult("denied", &denied_val, &msg)));
    return;
  }

  const uint64_t request_id = TrackPendingResult(std::move(result));
  auto state = shared_state_;
  std::thread([state, request_id, parent_hwnd]() {
    const HRESULT com_hr = ::CoInitializeEx(
        nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
    const bool com_init = (com_hr == S_OK || com_hr == S_FALSE);

    const std::wstring cmd_path = BuildSystem32Path(L"cmd.exe");
    SHELLEXECUTEINFOW sei{};
    sei.cbSize = sizeof(sei);
    sei.fMask = SEE_MASK_NOCLOSEPROCESS | SEE_MASK_NOASYNC;
    sei.hwnd = (parent_hwnd != nullptr && ::IsWindow(parent_hwnd))
                   ? parent_hwnd
                   : nullptr;
    sei.lpVerb = L"runas";
    sei.lpFile = cmd_path.c_str();
    sei.lpParameters = L"/c exit 0";
    sei.nShow = SW_HIDE;

    flutter::EncodableMap reply;
    if (::ShellExecuteExW(&sei) != FALSE) {
      if (sei.hProcess != nullptr) {
        ::WaitForSingleObject(sei.hProcess, INFINITE);
        ::CloseHandle(sei.hProcess);
      }
      const flutter::EncodableValue granted_val(true);
      reply = BuildPortalResult("granted", &granted_val);
    } else {
      reply = MapShellExecuteFailure(::GetLastError(), true);
    }

    if (com_init) {
      ::CoUninitialize();
    }
    PostTaskCompletion(state, request_id, std::move(reply));
  }).detach();
}

void ElevationService::RunElevated(
    HWND parent_hwnd,
    const std::string& executable,
    const std::vector<std::string>& arguments,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (!result) {
    return;
  }
  if (executable.empty()) {
    const std::string msg = "Missing executable argument.";
    result->Success(
        flutter::EncodableValue(BuildPortalResult("error", nullptr, &msg)));
    return;
  }

  const uint64_t request_id = TrackPendingResult(std::move(result));
  auto state = shared_state_;
  std::thread([state, request_id, parent_hwnd, executable, arguments]() {
    if (IsProcessElevated()) {
      const ProcessRunResult run_res =
          RunProcessSync(executable, arguments, std::string(), false);
      flutter::EncodableMap reply =
          run_res.ok
              ? BuildCommandResultMap(run_res.exit_code, run_res.stdout_utf8,
                                      run_res.stderr_utf8)
              : BuildPortalResult("error", nullptr, &run_res.error_message);
      PostTaskCompletion(state, request_id, std::move(reply));
      return;
    }

    const HRESULT com_hr = ::CoInitializeEx(
        nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
    const bool com_init = (com_hr == S_OK || com_hr == S_FALSE);

    SecureTempSession temp_session;
    std::string temp_err;
    if (!CreateSecureTempSession(&temp_session, &temp_err)) {
      if (com_init) {
        ::CoUninitialize();
      }
      PostTaskCompletion(state, request_id,
                         BuildPortalResult("error", nullptr, &temp_err));
      return;
    }

    const std::wstring wide_exe = Utf8ToWide(executable);
    const std::wstring joined_args = BuildJoinedArguments(arguments);
    const std::wstring ps_script = BuildElevatedPowerShellScript(
        wide_exe, joined_args, temp_session.out_path, temp_session.err_path,
        temp_session.ok_path);
    const std::wstring encoded = Base64EncodeUtf16Le(ps_script);
    const std::wstring ps_exe =
        BuildSystem32Path(L"WindowsPowerShell\\v1.0\\powershell.exe");

    std::wstring ps_params =
        L"-NoProfile -NonInteractive -WindowStyle Hidden -EncodedCommand " +
        encoded;
    // Stay safely below Windows command-line limits (~32 KB) by falling back
    // to a UTF-8 script inside the ACL-protected private temp directory.
    if (ps_params.size() > 24000) {
      const std::string utf8_script = "\xEF\xBB\xBF" + WideToUtf8(ps_script);
      if (!CreateSecureTempFile(temp_session.script_path, nullptr,
                                &utf8_script)) {
        CleanupSecureTempSession(temp_session);
        if (com_init) {
          ::CoUninitialize();
        }
        const std::string err_msg =
            "Failed to write elevated PowerShell script file.";
        PostTaskCompletion(state, request_id,
                           BuildPortalResult("error", nullptr, &err_msg));
        return;
      }
      ps_params =
          L"-NoProfile -NonInteractive -WindowStyle Hidden "
          L"-ExecutionPolicy Bypass -File " +
          QuoteWindowsArg(temp_session.script_path);
    }

    SHELLEXECUTEINFOW sei{};
    sei.cbSize = sizeof(sei);
    sei.fMask = SEE_MASK_NOCLOSEPROCESS | SEE_MASK_NOASYNC;
    sei.hwnd = (parent_hwnd != nullptr && ::IsWindow(parent_hwnd))
                   ? parent_hwnd
                   : nullptr;
    sei.lpVerb = L"runas";
    sei.lpFile = ps_exe.c_str();
    sei.lpParameters = ps_params.c_str();
    sei.nShow = SW_HIDE;

    flutter::EncodableMap reply;
    if (::ShellExecuteExW(&sei) == FALSE) {
      const DWORD err = ::GetLastError();
      CleanupSecureTempSession(temp_session);
      reply = MapShellExecuteFailure(err, false);
    } else {
      DWORD exit_code_dw = static_cast<DWORD>(-1);
      if (sei.hProcess != nullptr) {
        ::WaitForSingleObject(sei.hProcess, INFINITE);
        ::GetExitCodeProcess(sei.hProcess, &exit_code_dw);
        ::CloseHandle(sei.hProcess);
      }
      const bool process_started =
          ::GetFileAttributesW(temp_session.ok_path.c_str()) !=
          INVALID_FILE_ATTRIBUTES;
      const int exit_code = static_cast<int>(static_cast<int32_t>(exit_code_dw));
      const std::string stdout_utf8 =
          ReadWholeFileAndDelete(temp_session.out_path);
      const std::string stderr_utf8 =
          ReadWholeFileAndDelete(temp_session.err_path);
      CleanupSecureTempSession(temp_session);

      if (!process_started) {
        const std::string err_msg =
            !stderr_utf8.empty()
                ? stderr_utf8
                : "Failed to start elevated executable.";
        reply = BuildPortalResult("error", nullptr, &err_msg);
      } else {
        reply = BuildCommandResultMap(exit_code, stdout_utf8, stderr_utf8);
      }
    }

    if (com_init) {
      ::CoUninitialize();
    }
    PostTaskCompletion(state, request_id, std::move(reply));
  }).detach();
}

void ElevationService::RunCommand(
    const std::string& executable,
    const std::vector<std::string>& arguments,
    const std::string& working_directory,
    bool detached,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (!result) {
    return;
  }
  if (executable.empty()) {
    const std::string msg = "Missing executable argument.";
    result->Success(
        flutter::EncodableValue(BuildPortalResult("error", nullptr, &msg)));
    return;
  }

  if (detached) {
    const ProcessRunResult run_res =
        RunProcessSync(executable, arguments, working_directory, true);
    if (run_res.ok) {
      result->Success(flutter::EncodableValue(
          BuildCommandResultMap(0, std::string(), std::string())));
    } else {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &run_res.error_message)));
    }
    return;
  }

  const uint64_t request_id = TrackPendingResult(std::move(result));
  auto state = shared_state_;
  std::thread([state, request_id, executable, arguments, working_directory]() {
    const ProcessRunResult run_res =
        RunProcessSync(executable, arguments, working_directory, false);
    flutter::EncodableMap reply =
        run_res.ok
            ? BuildCommandResultMap(run_res.exit_code, run_res.stdout_utf8,
                                    run_res.stderr_utf8)
            : BuildPortalResult("error", nullptr, &run_res.error_message);
    PostTaskCompletion(state, request_id, std::move(reply));
  }).detach();
}

}  // namespace libadwaitter
