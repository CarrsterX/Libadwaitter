#include "admin/elevation_service.h"

#include <objbase.h>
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

std::wstring EscapePowerShellSingleQuoted(const std::wstring& input) {
  std::wstring out;
  out.reserve(input.size() + 8);
  for (const wchar_t ch : input) {
    if (ch == L'\'') {
      out.append(L"''");
    } else {
      out.push_back(ch);
    }
  }
  return out;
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

std::wstring CreateUniqueTempFilePath(const wchar_t* tag) {
  wchar_t temp_dir[MAX_PATH]{};
  const DWORD len = ::GetTempPathW(MAX_PATH, temp_dir);
  const std::wstring base_dir =
      (len > 0 && len < MAX_PATH) ? std::wstring(temp_dir, len)
                                  : std::wstring(L".\\");
  const uint64_t seq = g_temp_file_seq.fetch_add(1);
  const DWORD pid = ::GetCurrentProcessId();
  wchar_t file_name[96]{};
  std::swprintf(file_name, 96, L"libadwaitter_uac_%s_%lu_%llu.txt", tag,
                static_cast<unsigned long>(pid),
                static_cast<unsigned long long>(seq));
  return base_dir + std::wstring(file_name);
}

std::string ReadWholeFileAndDelete(const std::wstring& path) {
  std::string raw;
  HANDLE file = ::CreateFileW(path.c_str(), GENERIC_READ,
                              FILE_SHARE_READ | FILE_SHARE_WRITE |
                                  FILE_SHARE_DELETE,
                              nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL,
                              nullptr);
  if (file != INVALID_HANDLE_VALUE) {
    char buf[4096];
    DWORD bytes_read = 0;
    while (::ReadFile(file, buf, sizeof(buf), &bytes_read, nullptr) != FALSE &&
           bytes_read > 0) {
      raw.append(buf, bytes_read);
    }
    ::CloseHandle(file);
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
                                           const std::wstring& err_path) {
  std::wstring script;
  script.reserve(1024);
  script.append(L"$ErrorActionPreference = 'Stop'\n");
  script.append(L"$outPath = '");
  script.append(EscapePowerShellSingleQuoted(out_path));
  script.append(L"'\n$errPath = '");
  script.append(EscapePowerShellSingleQuoted(err_path));
  script.append(L"'\ntry {\n");
  script.append(L"  $psi = [System.Diagnostics.ProcessStartInfo]::new()\n");
  script.append(L"  $psi.FileName = '");
  script.append(EscapePowerShellSingleQuoted(exe_path));
  script.append(L"'\n");
  script.append(L"  $psi.Arguments = '");
  script.append(EscapePowerShellSingleQuoted(joined_args));
  script.append(L"'\n");
  script.append(L"  $psi.UseShellExecute = $false\n");
  script.append(L"  $psi.CreateNoWindow = $true\n");
  script.append(L"  $psi.RedirectStandardOutput = $true\n");
  script.append(L"  $psi.RedirectStandardError = $true\n");
  script.append(L"  $p = [System.Diagnostics.Process]::Start($psi)\n");
  script.append(L"  $errTask = $p.StandardError.ReadToEndAsync()\n");
  script.append(L"  $stdout = $p.StandardOutput.ReadToEnd()\n");
  script.append(L"  $stderr = $errTask.GetAwaiter().GetResult()\n");
  script.append(L"  $p.WaitForExit()\n");
  script.append(L"  $utf8 = [System.Text.UTF8Encoding]::new($false)\n");
  script.append(L"  [System.IO.File]::WriteAllText($outPath, $stdout, $utf8)\n");
  script.append(L"  [System.IO.File]::WriteAllText($errPath, $stderr, $utf8)\n");
  script.append(L"  exit $p.ExitCode\n");
  script.append(L"} catch {\n");
  script.append(L"  $utf8 = [System.Text.UTF8Encoding]::new($false)\n");
  script.append(
      L"  [System.IO.File]::WriteAllText($errPath, $_.Exception.Message, "
      L"$utf8)\n");
  script.append(L"  exit 127\n");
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

    const std::wstring out_path = CreateUniqueTempFilePath(L"out");
    const std::wstring err_path = CreateUniqueTempFilePath(L"err");
    const std::wstring wide_exe = Utf8ToWide(executable);
    const std::wstring joined_args = BuildJoinedArguments(arguments);
    const std::wstring ps_script = BuildElevatedPowerShellScript(
        wide_exe, joined_args, out_path, err_path);
    const std::wstring encoded = Base64EncodeUtf16Le(ps_script);
    const std::wstring ps_exe =
        BuildSystem32Path(L"WindowsPowerShell\\v1.0\\powershell.exe");
    const std::wstring ps_params =
        L"-NoProfile -NonInteractive -WindowStyle Hidden -EncodedCommand " +
        encoded;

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
      ::DeleteFileW(out_path.c_str());
      ::DeleteFileW(err_path.c_str());
      reply = MapShellExecuteFailure(err, false);
    } else {
      DWORD exit_code_dw = static_cast<DWORD>(-1);
      if (sei.hProcess != nullptr) {
        ::WaitForSingleObject(sei.hProcess, INFINITE);
        ::GetExitCodeProcess(sei.hProcess, &exit_code_dw);
        ::CloseHandle(sei.hProcess);
      }
      const int exit_code = static_cast<int>(static_cast<int32_t>(exit_code_dw));
      const std::string stdout_utf8 = ReadWholeFileAndDelete(out_path);
      const std::string stderr_utf8 = ReadWholeFileAndDelete(err_path);

      if (exit_code == 127) {
        const std::string err_msg =
            !stderr_utf8.empty()
                ? stderr_utf8
                : "Authorization failed or executable not found.";
        reply = BuildPortalResult("denied", nullptr, &err_msg);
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
