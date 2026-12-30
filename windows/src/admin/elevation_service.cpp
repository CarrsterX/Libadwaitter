#include "admin/elevation_service.h"

#include <objbase.h>
#include <sddl.h>
#include <shellapi.h>

#include <algorithm>
#include <cstdio>
#include <cstring>
#include <string>
#include <thread>
#include <utility>

#include "common/portal_result.h"
#include "common/win32_system_path.h"
#include "process/process_runner.h"

namespace libadwaitter {

namespace {

constexpr size_t kMaxCapturedElevatedBytes = 1024 * 1024;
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

std::string FormatWin32ErrorCode(const char* prefix, DWORD err) {
  char buf[128]{};
  std::snprintf(buf, sizeof(buf), "%s (error %lu).", prefix,
                static_cast<unsigned long>(err));
  return std::string(buf);
}

std::string Base64EncodeUtf16LeAscii(const std::wstring& text) {
  static constexpr char kTable[] =
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  const auto* bytes = reinterpret_cast<const uint8_t*>(text.data());
  const size_t len = text.size() * sizeof(wchar_t);
  std::string out;
  out.reserve(((len + 2) / 3) * 4);

  for (size_t i = 0; i < len; i += 3) {
    const uint32_t b0 = bytes[i];
    const uint32_t b1 = (i + 1 < len) ? bytes[i + 1] : 0;
    const uint32_t b2 = (i + 2 < len) ? bytes[i + 2] : 0;
    const uint32_t triple = (b0 << 16) | (b1 << 8) | b2;

    out.push_back(kTable[(triple >> 18) & 0x3F]);
    out.push_back(kTable[(triple >> 12) & 0x3F]);
    out.push_back((i + 1 < len) ? kTable[(triple >> 6) & 0x3F] : '=');
    out.push_back((i + 2 < len) ? kTable[triple & 0x3F] : '=');
  }
  return out;
}

std::wstring Base64EncodeUtf16Le(const std::wstring& text) {
  const std::string ascii = Base64EncodeUtf16LeAscii(text);
  return std::wstring(ascii.begin(), ascii.end());
}

struct SecureTempSession {
  std::wstring dir_path;
  std::wstring out_path;
  std::wstring err_path;
  std::wstring ok_path;
  std::wstring args_path;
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
  if (len == 0 || len >= MAX_PATH) {
    if (out_error != nullptr) {
      *out_error = "Failed to resolve temporary directory for UAC session.";
    }
    return false;
  }
  const std::wstring base_dir(temp_dir, len);

  GUID guid{};
  wchar_t guid_str[64]{};
  if (SUCCEEDED(::CoCreateGuid(&guid)) &&
      ::StringFromGUID2(guid, guid_str, 64) > 0) {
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

  out_session->out_path = out_session->dir_path + L"\\out.bin";
  out_session->err_path = out_session->dir_path + L"\\err.bin";
  out_session->ok_path = out_session->dir_path + L"\\started.flag";
  out_session->args_path = out_session->dir_path + L"\\args.dat";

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
  if (!session.args_path.empty()) ::DeleteFileW(session.args_path.c_str());
  if (!session.dir_path.empty()) ::RemoveDirectoryW(session.dir_path.c_str());
}

void AppendBoundedElevatedRaw(std::string* target,
                              const uint8_t* data,
                              size_t len) {
  if (target == nullptr || data == nullptr || len == 0) {
    return;
  }
  if (target->size() >= kMaxCapturedElevatedBytes) {
    return;
  }
  const size_t remaining = kMaxCapturedElevatedBytes - target->size();
  target->append(reinterpret_cast<const char*>(data),
                 std::min(len, remaining));
}

void PostProcessEvent(
    const std::shared_ptr<ElevationService::SharedState>& state,
    flutter::EncodableMap event) {
  if (!state || !state->alive.load()) {
    return;
  }
  {
    std::lock_guard<std::mutex> lock(state->mutex);
    state->process_events.push_back(std::move(event));
  }
  HWND hwnd = state->notify_hwnd.load();
  if (state->alive.load() && hwnd != nullptr && ::IsWindow(hwnd)) {
    ::PostMessageW(hwnd, ElevationService::kProcessEventMessage, 0, 0);
  }
}

void PostStreamChunkEvent(
    const std::shared_ptr<ElevationService::SharedState>& state,
    const std::string& id,
    bool is_stderr,
    const std::vector<uint8_t>& chunk) {
  if (chunk.empty()) {
    return;
  }
  flutter::EncodableMap event;
  event[flutter::EncodableValue("id")] = flutter::EncodableValue(id);
  event[flutter::EncodableValue("type")] =
      flutter::EncodableValue(is_stderr ? "stderr" : "stdout");
  event[flutter::EncodableValue("data")] = flutter::EncodableValue(chunk);
  PostProcessEvent(state, std::move(event));
}

void PostDoneEvent(const std::shared_ptr<ElevationService::SharedState>& state,
                   const std::string& id,
                   const char* status,
                   bool include_value,
                   int exit_code,
                   const std::string& stdout_utf8,
                   const std::string& stderr_utf8,
                   const std::string* error_message) {
  flutter::EncodableMap event;
  event[flutter::EncodableValue("id")] = flutter::EncodableValue(id);
  event[flutter::EncodableValue("type")] = flutter::EncodableValue("done");
  event[flutter::EncodableValue("status")] = flutter::EncodableValue(status);
  if (include_value) {
    flutter::EncodableMap val;
    val[flutter::EncodableValue("exitCode")] =
        flutter::EncodableValue(static_cast<int64_t>(exit_code));
    val[flutter::EncodableValue("stdout")] =
        flutter::EncodableValue(stdout_utf8);
    val[flutter::EncodableValue("stderr")] =
        flutter::EncodableValue(stderr_utf8);
    event[flutter::EncodableValue("value")] =
        flutter::EncodableValue(std::move(val));
  }
  if (error_message != nullptr && !error_message->empty()) {
    event[flutter::EncodableValue("errorMessage")] =
        flutter::EncodableValue(*error_message);
  }
  PostProcessEvent(state, std::move(event));
}

void TailFileBytes(const std::wstring& path,
                   uint64_t* offset,
                   bool is_stderr,
                   const std::string& id,
                   const std::shared_ptr<ElevationService::SharedState>& state,
                   std::string* captured_raw) {
  if (offset == nullptr || IsReparsePointPath(path)) {
    return;
  }
  HANDLE file = ::CreateFileW(
      path.c_str(), GENERIC_READ,
      FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr,
      OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OPEN_REPARSE_POINT,
      nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return;
  }
  LARGE_INTEGER li{};
  li.QuadPart = static_cast<LONGLONG>(*offset);
  if (::SetFilePointerEx(file, li, nullptr, FILE_BEGIN) == FALSE) {
    ::CloseHandle(file);
    return;
  }
  uint8_t buf[4096];
  DWORD bytes_read = 0;
  while (::ReadFile(file, buf, sizeof(buf), &bytes_read, nullptr) != FALSE &&
         bytes_read > 0) {
    *offset += static_cast<uint64_t>(bytes_read);
    AppendBoundedElevatedRaw(captured_raw, buf, static_cast<size_t>(bytes_read));
    std::vector<uint8_t> chunk(buf, buf + bytes_read);
    PostStreamChunkEvent(state, id, is_stderr, chunk);
  }
  ::CloseHandle(file);
}

void PostTaskCompletion(
    const std::shared_ptr<ElevationService::SharedState>& state,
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

// Builds a fixed-size PowerShell wrapper script (never written to disk) that
// reads strictly Base64-encoded UTF-16LE data (`exe` and `args`) from
// [args_path] and streams raw stdout/stderr bytes directly into [out_path] and
// [err_path] with FileShare.ReadWrite so the parent process can tail them live
// without PowerShell 5.1 OEM/ACP encoding corruption.
std::wstring BuildElevatedPowerShellScript(const std::wstring& args_path,
                                           const std::wstring& out_path,
                                           const std::wstring& err_path,
                                           const std::wstring& ok_path) {
  const std::wstring args_b64 = Base64EncodeUtf16Le(args_path);
  const std::wstring out_b64 = Base64EncodeUtf16Le(out_path);
  const std::wstring err_b64 = Base64EncodeUtf16Le(err_path);
  const std::wstring ok_b64 = Base64EncodeUtf16Le(ok_path);

  std::wstring script;
  script.reserve(2048 + args_b64.size() + out_b64.size() + err_b64.size() +
                 ok_b64.size());
  script.append(L"$ErrorActionPreference = 'Stop'\n");
  script.append(
      L"$dec = { param([string]$s) "
      L"[System.Text.Encoding]::Unicode.GetString("
      L"[System.Convert]::FromBase64String($s)) }\n");
  script.append(
      L"$checkNoReparse = { param([string]$p) "
      L"$a = [System.IO.File]::GetAttributes($p); "
      L"if (($a -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { "
      L"throw 'Refusing reparse point' } }\n");
  script.append(
      L"$writeErr = { param([string]$p, [string]$t) "
      L"& $checkNoReparse $p; "
      L"$b = [System.Text.UTF8Encoding]::new($false).GetBytes($t); "
      L"$fs = [System.IO.File]::Open($p, [System.IO.FileMode]::OpenOrCreate, "
      L"[System.IO.FileAccess]::Write, [System.IO.FileShare]::ReadWrite); "
      L"try { $fs.Seek(0, [System.IO.SeekOrigin]::End) | Out-Null; "
      L"$fs.Write($b, 0, $b.Length); $fs.Flush() } finally { $fs.Dispose() } "
      L"}\n");
  script.append(L"$argsPath = & $dec '");
  script.append(args_b64);
  script.append(L"'\n$outPath = & $dec '");
  script.append(out_b64);
  script.append(L"'\n$errPath = & $dec '");
  script.append(err_b64);
  script.append(L"'\n$okPath = & $dec '");
  script.append(ok_b64);
  script.append(L"'\ntry {\n");
  script.append(L"  & $checkNoReparse $argsPath\n");
  script.append(
      L"  $lines = [System.IO.File]::ReadAllLines($argsPath, "
      L"[System.Text.Encoding]::ASCII)\n");
  script.append(L"  $psi = [System.Diagnostics.ProcessStartInfo]::new()\n");
  script.append(L"  $psi.FileName = & $dec $lines[0]\n");
  script.append(
      L"  $psi.Arguments = if ($lines.Length -gt 1) { & $dec $lines[1] } "
      L"else { '' }\n");
  script.append(L"  $psi.UseShellExecute = $false\n");
  script.append(L"  $psi.CreateNoWindow = $true\n");
  script.append(L"  $psi.RedirectStandardOutput = $true\n");
  script.append(L"  $psi.RedirectStandardError = $true\n");
  script.append(L"  $p = [System.Diagnostics.Process]::Start($psi)\n");
  script.append(
      L"  [System.IO.File]::WriteAllText($okPath, '1', "
      L"[System.Text.UTF8Encoding]::new($false))\n");
  script.append(L"  & $checkNoReparse $outPath\n");
  script.append(L"  & $checkNoReparse $errPath\n");
  script.append(
      L"  $errPs = [powershell]::Create().AddScript({ "
      L"param($s, $dst) "
      L"$fs = [System.IO.File]::Open($dst, [System.IO.FileMode]::OpenOrCreate, "
      L"[System.IO.FileAccess]::Write, [System.IO.FileShare]::ReadWrite); "
      L"try { $buf = New-Object byte[] 4096; "
      L"while (($n = $s.Read($buf, 0, $buf.Length)) -gt 0) { "
      L"$fs.Write($buf, 0, $n); $fs.Flush() } } "
      L"finally { $fs.Dispose() } "
      L"}).AddArgument($p.StandardError.BaseStream).AddArgument($errPath)\n");
  script.append(L"  $errAsync = $errPs.BeginInvoke()\n");
  script.append(
      L"  $outFs = [System.IO.File]::Open($outPath, "
      L"[System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::Write, "
      L"[System.IO.FileShare]::ReadWrite)\n");
  script.append(
      L"  try { $outBuf = New-Object byte[] 4096; "
      L"while (($n = $p.StandardOutput.BaseStream.Read($outBuf, 0, "
      L"$outBuf.Length)) -gt 0) { $outFs.Write($outBuf, 0, $n); $outFs.Flush() } "
      L"} finally { $outFs.Dispose() }\n");
  script.append(L"  $errPs.EndInvoke($errAsync) | Out-Null\n");
  script.append(L"  $errPs.Dispose()\n");
  script.append(L"  $p.WaitForExit()\n");
  script.append(L"  exit $p.ExitCode\n");
  script.append(L"} catch {\n");
  script.append(L"  & $writeErr $errPath $_.Exception.Message\n");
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

std::string ValidateElevatedRequest(const std::string& executable,
                                    const std::vector<std::string>& arguments) {
  if (executable.empty()) {
    return "Missing executable argument.";
  }
  if (executable.find('\0') != std::string::npos) {
    return "Executable contains invalid NUL byte.";
  }
  if (HasWindowsControlChars(executable)) {
    return "Executable contains invalid control characters.";
  }
  const std::wstring wide_exe = Utf8ToWide(executable);
  if (wide_exe.empty() || !IsWindowsAbsolutePath(wide_exe)) {
    return "Elevated executable path must be an absolute path on Windows.";
  }
  if (IsWindowsBatchExecutable(wide_exe)) {
    return "Refusing to run batch scripts (.bat/.cmd) with elevation.";
  }
  for (const auto& arg : arguments) {
    if (arg.find('\0') != std::string::npos) {
      return "Command argument contains invalid NUL byte.";
    }
  }
  return std::string();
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
    shared_state_->process_events.clear();
  }
  {
    std::lock_guard<std::mutex> lock(active_mutex_);
    for (auto& kv : active_processes_) {
      if (kv.second) {
        kv.second->cancelled.store(true);
      }
    }
    active_processes_.clear();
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
    bool has_events = false;
    {
      std::lock_guard<std::mutex> lock(shared_state_->mutex);
      has_completed = !shared_state_->completed.empty();
      has_events = !shared_state_->process_events.empty();
    }
    if (has_completed) {
      ::PostMessageW(hwnd, kAdminTaskCompleteMessage, 0, 0);
    }
    if (has_events) {
      ::PostMessageW(hwnd, kProcessEventMessage, 0, 0);
    }
  }
}

uint64_t ElevationService::TrackPendingResult(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const uint64_t request_id = next_request_id_++;
  pending_results_.emplace(request_id, std::move(result));
  return request_id;
}

std::string ElevationService::AllocateProcessId() {
  return "proc_" + std::to_string(next_process_id_++);
}

std::shared_ptr<ElevationService::ActiveProcessControl>
ElevationService::RegisterActiveProcess(const std::string& id) {
  auto ctrl = std::make_shared<ActiveProcessControl>();
  std::lock_guard<std::mutex> lock(active_mutex_);
  active_processes_.emplace(id, ctrl);
  return ctrl;
}

void ElevationService::UnregisterActiveProcess(const std::string& id) {
  std::lock_guard<std::mutex> lock(active_mutex_);
  active_processes_.erase(id);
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

void ElevationService::DispatchProcessEvents(
    flutter::MethodChannel<flutter::EncodableValue>* channel) {
  if (!shared_state_ || channel == nullptr) {
    return;
  }
  std::vector<flutter::EncodableMap> events;
  {
    std::lock_guard<std::mutex> lock(shared_state_->mutex);
    events.swap(shared_state_->process_events);
  }
  for (auto& ev : events) {
    channel->InvokeMethod(
        "onProcessEvent",
        std::make_unique<flutter::EncodableValue>(std::move(ev)));
  }
}

void ElevationService::CheckElevationSupport(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (!result) {
    return;
  }
  const std::wstring ps_exe =
      BuildSystem32Path(L"WindowsPowerShell\\v1.0\\powershell.exe");
  if (ps_exe.empty() ||
      ::GetFileAttributesW(ps_exe.c_str()) == INVALID_FILE_ATTRIBUTES) {
    const std::string msg =
        "Windows PowerShell was not found in System32; UAC elevation bridge is "
        "unavailable.";
    const flutter::EncodableValue false_val(false);
    result->Success(flutter::EncodableValue(
        BuildPortalResult("unsupported", &false_val, &msg)));
    return;
  }
  const flutter::EncodableValue true_val(true);
  result->Success(
      flutter::EncodableValue(BuildPortalResult("granted", &true_val)));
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

  const std::wstring cmd_path = BuildSystem32Path(L"cmd.exe");
  if (cmd_path.empty()) {
    const std::string msg =
        "Failed to resolve System32 path for cmd.exe.";
    result->Success(
        flutter::EncodableValue(BuildPortalResult("error", nullptr, &msg)));
    return;
  }

  const uint64_t request_id = TrackPendingResult(std::move(result));
  auto state = shared_state_;
  std::thread([state, request_id, parent_hwnd, cmd_path]() {
    const HRESULT com_hr = ::CoInitializeEx(
        nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
    const bool com_init = (com_hr == S_OK || com_hr == S_FALSE);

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
      DWORD exit_code = 0;
      if (sei.hProcess != nullptr) {
        ::WaitForSingleObject(sei.hProcess, INFINITE);
        ::GetExitCodeProcess(sei.hProcess, &exit_code);
        ::CloseHandle(sei.hProcess);
      }
      if (exit_code == 0) {
        const flutter::EncodableValue granted_val(true);
        reply = BuildPortalResult("granted", &granted_val);
      } else {
        const std::string msg =
            "Elevated authorization probe exited with non-zero code.";
        const flutter::EncodableValue false_val(false);
        reply = BuildPortalResult("error", &false_val, &msg);
      }
    } else {
      reply = MapShellExecuteFailure(::GetLastError(), true);
    }

    if (com_init) {
      ::CoUninitialize();
    }
    PostTaskCompletion(state, request_id, std::move(reply));
  }).detach();
}

void ElevationService::StartElevated(
    HWND parent_hwnd,
    const std::string& executable,
    const std::vector<std::string>& arguments,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (!result) {
    return;
  }
  const std::string validation_err =
      ValidateElevatedRequest(executable, arguments);
  if (!validation_err.empty()) {
    result->Success(flutter::EncodableValue(
        BuildPortalResult("error", nullptr, &validation_err)));
    return;
  }

  const std::wstring ps_exe =
      BuildSystem32Path(L"WindowsPowerShell\\v1.0\\powershell.exe");
  if (ps_exe.empty() ||
      ::GetFileAttributesW(ps_exe.c_str()) == INVALID_FILE_ATTRIBUTES) {
    const std::string msg =
        "Windows PowerShell was not found in System32; UAC elevation bridge is "
        "unavailable.";
    result->Success(flutter::EncodableValue(
        BuildPortalResult("unsupported", nullptr, &msg)));
    return;
  }

  const std::string id = AllocateProcessId();
  const flutter::EncodableValue id_val(id);
  result->Success(
      flutter::EncodableValue(BuildPortalResult("granted", &id_val)));

  auto state = shared_state_;
  auto ctrl = RegisterActiveProcess(id);

  std::thread([this, state, ctrl, id, parent_hwnd, executable, arguments,
               ps_exe]() {
    if (IsProcessElevated()) {
      const ProcessRunResult run_res = RunProcessStreaming(
          executable, arguments, std::string(), false,
          [ctrl](HANDLE h) {
            std::lock_guard<std::mutex> lock(ctrl->handle_mutex);
            ctrl->process_handle = h;
          },
          [state, id](bool is_stderr, const std::vector<uint8_t>& chunk) {
            PostStreamChunkEvent(state, id, is_stderr, chunk);
          });
      const bool cancelled = ctrl->cancelled.load();
      UnregisterActiveProcess(id);
      if (!run_res.ok) {
        PostDoneEvent(state, id, "error", false, -1, std::string(),
                      std::string(), &run_res.error_message);
      } else if (cancelled) {
        const std::string msg = "Process cancelled by caller.";
        PostDoneEvent(state, id, "cancelled", true, run_res.exit_code,
                      run_res.stdout_utf8, run_res.stderr_utf8, &msg);
      } else {
        PostDoneEvent(state, id, "granted", true, run_res.exit_code,
                      run_res.stdout_utf8, run_res.stderr_utf8, nullptr);
      }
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
      UnregisterActiveProcess(id);
      PostDoneEvent(state, id, "error", false, -1, std::string(), std::string(),
                    &temp_err);
      return;
    }

    const std::wstring wide_exe = Utf8ToWide(executable);
    const std::wstring joined_args = BuildJoinedArguments(arguments);
    const std::string args_payload =
        Base64EncodeUtf16LeAscii(wide_exe) + "\n" +
        Base64EncodeUtf16LeAscii(joined_args) + "\n";
    if (!CreateSecureTempFile(temp_session.args_path, nullptr, &args_payload)) {
      CleanupSecureTempSession(temp_session);
      if (com_init) {
        ::CoUninitialize();
      }
      UnregisterActiveProcess(id);
      const std::string err_msg =
          "Failed to write private UAC argument data file.";
      PostDoneEvent(state, id, "error", false, -1, std::string(), std::string(),
                    &err_msg);
      return;
    }

    const std::wstring ps_script = BuildElevatedPowerShellScript(
        temp_session.args_path, temp_session.out_path, temp_session.err_path,
        temp_session.ok_path);
    const std::wstring encoded = Base64EncodeUtf16Le(ps_script);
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

    if (::ShellExecuteExW(&sei) == FALSE) {
      const DWORD err = ::GetLastError();
      CleanupSecureTempSession(temp_session);
      if (com_init) {
        ::CoUninitialize();
      }
      UnregisterActiveProcess(id);
      if (err == ERROR_CANCELLED) {
        const std::string msg = "Administrator prompt dismissed by user.";
        PostDoneEvent(state, id, "cancelled", false, -1, std::string(),
                      std::string(), &msg);
      } else if (err == ERROR_ACCESS_DENIED) {
        const std::string msg = "Administrator authorization denied.";
        PostDoneEvent(state, id, "denied", false, -1, std::string(),
                      std::string(), &msg);
      } else {
        const std::string msg = FormatWin32ErrorCode(
            "Failed to request Windows UAC elevation", err);
        PostDoneEvent(state, id, "error", false, -1, std::string(),
                      std::string(), &msg);
      }
      return;
    }

    uint64_t out_offset = 0;
    uint64_t err_offset = 0;
    std::string out_raw;
    std::string err_raw;
    DWORD exit_code_dw = static_cast<DWORD>(-1);

    if (sei.hProcess != nullptr) {
      {
        std::lock_guard<std::mutex> lock(ctrl->handle_mutex);
        ctrl->process_handle = sei.hProcess;
      }
      while (::WaitForSingleObject(sei.hProcess, 50) == WAIT_TIMEOUT) {
        TailFileBytes(temp_session.out_path, &out_offset, false, id, state,
                      &out_raw);
        TailFileBytes(temp_session.err_path, &err_offset, true, id, state,
                      &err_raw);
      }
      ::GetExitCodeProcess(sei.hProcess, &exit_code_dw);
      {
        std::lock_guard<std::mutex> lock(ctrl->handle_mutex);
        ctrl->process_handle = nullptr;
      }
      ::CloseHandle(sei.hProcess);
    }

    TailFileBytes(temp_session.out_path, &out_offset, false, id, state,
                  &out_raw);
    TailFileBytes(temp_session.err_path, &err_offset, true, id, state,
                  &err_raw);

    const bool process_started =
        ::GetFileAttributesW(temp_session.ok_path.c_str()) !=
        INVALID_FILE_ATTRIBUTES;
    CleanupSecureTempSession(temp_session);

    const int exit_code = static_cast<int>(static_cast<int32_t>(exit_code_dw));
    const std::string stdout_utf8 = DecodeConsoleOutputToUtf8(out_raw);
    const std::string stderr_utf8 = DecodeConsoleOutputToUtf8(err_raw);
    const bool cancelled = ctrl->cancelled.load();

    if (com_init) {
      ::CoUninitialize();
    }
    UnregisterActiveProcess(id);

    if (cancelled) {
      const std::string msg = "Process cancelled by caller.";
      PostDoneEvent(state, id, "cancelled", process_started, exit_code,
                    stdout_utf8, stderr_utf8, &msg);
    } else if (!process_started) {
      const std::string err_msg =
          !stderr_utf8.empty() ? stderr_utf8
                               : "Failed to start elevated executable.";
      PostDoneEvent(state, id, "error", true, exit_code, stdout_utf8,
                    stderr_utf8, &err_msg);
    } else {
      PostDoneEvent(state, id, "granted", true, exit_code, stdout_utf8,
                    stderr_utf8, nullptr);
    }
  }).detach();
}

void ElevationService::StartCommand(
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
  if (executable.find('\0') != std::string::npos ||
      working_directory.find('\0') != std::string::npos ||
      HasWindowsControlChars(executable)) {
    const std::string msg = "Executable or working directory is invalid.";
    result->Success(
        flutter::EncodableValue(BuildPortalResult("error", nullptr, &msg)));
    return;
  }
  for (const auto& arg : arguments) {
    if (arg.find('\0') != std::string::npos) {
      const std::string msg = "Command argument contains invalid NUL byte.";
      result->Success(
          flutter::EncodableValue(BuildPortalResult("error", nullptr, &msg)));
      return;
    }
  }

  const std::string id = AllocateProcessId();
  if (detached) {
    const ProcessRunResult run_res =
        RunProcessSync(executable, arguments, working_directory, true);
    if (run_res.ok) {
      const flutter::EncodableValue id_val(id);
      result->Success(
          flutter::EncodableValue(BuildPortalResult("granted", &id_val)));
      PostDoneEvent(shared_state_, id, "granted", true, 0, std::string(),
                    std::string(), nullptr);
    } else {
      result->Success(flutter::EncodableValue(
          BuildPortalResult("error", nullptr, &run_res.error_message)));
    }
    return;
  }

  const flutter::EncodableValue id_val(id);
  result->Success(
      flutter::EncodableValue(BuildPortalResult("granted", &id_val)));

  auto state = shared_state_;
  auto ctrl = RegisterActiveProcess(id);

  std::thread([this, state, ctrl, id, executable, arguments,
               working_directory]() {
    const ProcessRunResult run_res = RunProcessStreaming(
        executable, arguments, working_directory, false,
        [ctrl](HANDLE h) {
          std::lock_guard<std::mutex> lock(ctrl->handle_mutex);
          ctrl->process_handle = h;
        },
        [state, id](bool is_stderr, const std::vector<uint8_t>& chunk) {
          PostStreamChunkEvent(state, id, is_stderr, chunk);
        });
    const bool cancelled = ctrl->cancelled.load();
    UnregisterActiveProcess(id);
    if (!run_res.ok) {
      PostDoneEvent(state, id, "error", false, -1, std::string(), std::string(),
                    &run_res.error_message);
    } else if (cancelled) {
      const std::string msg = "Process cancelled by caller.";
      PostDoneEvent(state, id, "cancelled", true, run_res.exit_code,
                    run_res.stdout_utf8, run_res.stderr_utf8, &msg);
    } else {
      PostDoneEvent(state, id, "granted", true, run_res.exit_code,
                    run_res.stdout_utf8, run_res.stderr_utf8, nullptr);
    }
  }).detach();
}

bool ElevationService::CancelProcess(const std::string& id) {
  if (id.empty()) {
    return false;
  }
  std::shared_ptr<ActiveProcessControl> ctrl;
  {
    std::lock_guard<std::mutex> lock(active_mutex_);
    const auto it = active_processes_.find(id);
    if (it == active_processes_.end()) {
      return false;
    }
    ctrl = it->second;
  }
  if (!ctrl) {
    return false;
  }
  ctrl->cancelled.store(true);
  std::lock_guard<std::mutex> lock(ctrl->handle_mutex);
  if (ctrl->process_handle != nullptr) {
    return ::TerminateProcess(ctrl->process_handle, 1) != FALSE;
  }
  return false;
}

}  // namespace libadwaitter
