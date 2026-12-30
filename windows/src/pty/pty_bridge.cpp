#include "pty/pty_bridge.h"

#include <algorithm>
#include <cstdint>
#include <cwctype>
#include <string>
#include <utility>
#include <vector>

#include "common/win32_utils.h"
#include "process/process_runner.h"

namespace libadwaitter {

namespace {

constexpr char kPtyChannelName[] = "com.carrster.libadwaitter/pty";
constexpr size_t kMaxPtyWriteQueueBytes = 4 * 1024 * 1024;

using CreatePseudoConsoleFn = HRESULT(WINAPI*)(COORD, HANDLE, HANDLE, DWORD,
                                               HPCON*);
using ResizePseudoConsoleFn = HRESULT(WINAPI*)(HPCON, COORD);
using ClosePseudoConsoleFn = void(WINAPI*)(HPCON);

struct ConPtyApi {
  CreatePseudoConsoleFn create = nullptr;
  ResizePseudoConsoleFn resize = nullptr;
  ClosePseudoConsoleFn close = nullptr;
  bool available = false;
};

const ConPtyApi& GetConPtyApi() {
  static const ConPtyApi api = []() {
    ConPtyApi res;
    HMODULE kernel32 = ::GetModuleHandleW(L"kernel32.dll");
    if (kernel32 != nullptr) {
      res.create = reinterpret_cast<CreatePseudoConsoleFn>(
          ::GetProcAddress(kernel32, "CreatePseudoConsole"));
      res.resize = reinterpret_cast<ResizePseudoConsoleFn>(
          ::GetProcAddress(kernel32, "ResizePseudoConsole"));
      res.close = reinterpret_cast<ClosePseudoConsoleFn>(
          ::GetProcAddress(kernel32, "ClosePseudoConsole"));
      res.available =
          res.create != nullptr && res.resize != nullptr && res.close != nullptr;
    }
    return res;
  }();
  return api;
}

SHORT ClampPtyCoord(int value, SHORT fallback) {
  if (value <= 0) return fallback;
  return static_cast<SHORT>(std::clamp(value, 1, 32767));
}

struct WideCaseInsensitiveLess {
  bool operator()(const std::wstring& a, const std::wstring& b) const {
    const size_t n = std::min(a.size(), b.size());
    for (size_t i = 0; i < n; ++i) {
      const wchar_t ca = static_cast<wchar_t>(::towupper(a[i]));
      const wchar_t cb = static_cast<wchar_t>(::towupper(b[i]));
      if (ca != cb) return ca < cb;
    }
    return a.size() < b.size();
  }
};

void PushPtyEvent(const std::shared_ptr<PtyBridge::EventSharedState>& state,
                  PtyBridge::PtyEvent event) {
  if (!state || !state->alive.load()) {
    return;
  }
  {
    std::lock_guard<std::mutex> lock(state->mutex);
    if (event.type == PtyBridge::PtyEvent::Type::kData &&
        !state->events.empty() &&
        state->events.back().type == PtyBridge::PtyEvent::Type::kData &&
        state->events.back().session_id == event.session_id &&
        state->events.back().data.size() + event.data.size() <= 65536) {
      state->events.back().data.append(event.data);
    } else {
      state->events.push_back(std::move(event));
    }
  }
  if (!state->message_posted.exchange(true)) {
    HWND hwnd = state->notify_hwnd.load();
    if (hwnd != nullptr && ::IsWindow(hwnd)) {
      if (!::PostMessageW(hwnd, PtyBridge::kPtyEventMessage, 0, 0)) {
        state->message_posted.store(false);
      }
    } else {
      state->message_posted.store(false);
    }
  }
}

class Utf8StreamSanitizer {
 public:
  std::string Process(const char* data, size_t len) {
    if (len == 0 && pending_.empty()) return {};
    std::string input;
    input.reserve(pending_.size() + len);
    input.append(pending_);
    input.append(data, len);
    pending_.clear();

    std::string out;
    out.reserve(input.size());
    size_t i = 0;
    const size_t n = input.size();
    while (i < n) {
      const uint8_t b0 = static_cast<uint8_t>(input[i]);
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

      if (i + seq_len > n) {
        pending_.assign(input, i, n - i);
        break;
      }

      bool valid = true;
      for (size_t j = 1; j < seq_len; ++j) {
        const uint8_t bj = static_cast<uint8_t>(input[i + j]);
        if ((bj & 0xC0) != 0x80) {
          valid = false;
          break;
        }
        cp = (cp << 6) | (bj & 0x3F);
      }

      if (!valid || cp < min_cp || cp > 0x10FFFF ||
          (cp >= 0xD800 && cp <= 0xDFFF)) {
        out.append("\xEF\xBF\xBD");
        ++i;
        continue;
      }

      out.append(input, i, seq_len);
      i += seq_len;
    }
    return out;
  }

  std::string Flush() {
    if (pending_.empty()) return {};
    pending_.clear();
    return "\xEF\xBF\xBD";
  }

 private:
  std::string pending_;
};

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return {};
  int len = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(),
                                static_cast<int>(utf8.size()), nullptr, 0);
  if (len <= 0) return {};
  std::wstring out(len, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()),
                      out.data(), len);
  return out;
}

}  // namespace

PtyBridge::PtyBridge(flutter::PluginRegistrarWindows* registrar)
    : registrar_(registrar),
      shared_state_(std::make_shared<EventSharedState>()) {
  if (registrar_ == nullptr) {
    return;
  }
  if (registrar_->GetView() != nullptr) {
    view_hwnd_ = registrar_->GetView()->GetNativeWindow();
  }
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      registrar_->messenger(), kPtyChannelName,
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleMethodCall(call, std::move(result));
      });
  window_proc_id_ = registrar_->RegisterTopLevelWindowProcDelegate(
      [this](HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
        return HandleWindowProc(hwnd, message, wparam, lparam);
      });
  ResolveTopLevelWindow();
}

PtyBridge::~PtyBridge() {
  if (shared_state_) {
    shared_state_->alive.store(false);
    shared_state_->notify_hwnd.store(nullptr);
  }
  std::map<int, std::unique_ptr<Session>> to_cleanup;
  {
    std::lock_guard<std::mutex> lock(sessions_mutex_);
    to_cleanup.swap(sessions_);
  }
  for (auto& pair : to_cleanup) {
    CleanupSession(std::move(pair.second));
  }
  if (registrar_ != nullptr && window_proc_id_ != -1) {
    registrar_->UnregisterTopLevelWindowProcDelegate(window_proc_id_);
    window_proc_id_ = -1;
  }
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }
}

HWND PtyBridge::ResolveTopLevelWindow() {
  if (top_level_hwnd_ != nullptr && ::IsWindow(top_level_hwnd_)) {
    if (shared_state_) {
      shared_state_->notify_hwnd.store(top_level_hwnd_);
    }
    return top_level_hwnd_;
  }
  top_level_hwnd_ = GetTopLevelWindowForView(view_hwnd_);
  if (top_level_hwnd_ != nullptr && ::IsWindow(top_level_hwnd_) &&
      shared_state_) {
    shared_state_->notify_hwnd.store(top_level_hwnd_);
  }
  return top_level_hwnd_;
}

std::optional<LRESULT> PtyBridge::HandleWindowProc(HWND hwnd,
                                                   UINT message,
                                                   WPARAM /*wparam*/,
                                                   LPARAM /*lparam*/) {
  if (message == kPtyEventMessage) {
    DispatchPendingEvents();
    return 0;
  }
  if ((message == WM_DESTROY || message == WM_NCDESTROY) &&
      hwnd == top_level_hwnd_) {
    top_level_hwnd_ = nullptr;
    if (shared_state_) {
      shared_state_->notify_hwnd.store(nullptr);
    }
  }
  return std::nullopt;
}

void PtyBridge::DispatchPendingEvents() {
  if (!channel_ || !shared_state_ || !shared_state_->alive.load()) {
    return;
  }
  for (;;) {
    shared_state_->message_posted.store(false);
    std::vector<PtyEvent> pending;
    {
      std::lock_guard<std::mutex> lock(shared_state_->mutex);
      pending.swap(shared_state_->events);
    }
    if (pending.empty()) {
      break;
    }
    for (const auto& ev : pending) {
      flutter::EncodableMap args;
      args[flutter::EncodableValue("sessionId")] =
          flutter::EncodableValue(ev.session_id);
      if (ev.type == PtyEvent::Type::kData) {
        args[flutter::EncodableValue("data")] =
            flutter::EncodableValue(ev.data);
        channel_->InvokeMethod(
            "onData", std::make_unique<flutter::EncodableValue>(args));
      } else {
        std::unique_ptr<Session> finished_session;
        {
          std::lock_guard<std::mutex> lock(sessions_mutex_);
          auto it = sessions_.find(ev.session_id);
          if (it != sessions_.end()) {
            finished_session = std::move(it->second);
            sessions_.erase(it);
          }
        }
        if (finished_session) {
          CleanupSession(std::move(finished_session));
        }
        args[flutter::EncodableValue("exitCode")] =
            flutter::EncodableValue(ev.exit_code);
        channel_->InvokeMethod(
            "onExit", std::make_unique<flutter::EncodableValue>(args));
      }
    }
  }
}

void PtyBridge::CleanupSession(std::unique_ptr<Session> session) {
  if (!session) return;
  session->closed.store(true);
  {
    std::lock_guard<std::mutex> lock(session->write_mutex);
    session->write_queue.clear();
    session->write_queued_bytes = 0;
  }
  session->write_cv.notify_all();
  if (session->job_handle != nullptr) {
    ::TerminateJobObject(session->job_handle, 0);
  }
  if (session->process_handle != nullptr) {
    ::TerminateProcess(session->process_handle, 0);
  }
  if (session->hpc != nullptr) {
    const ConPtyApi& api = GetConPtyApi();
    if (api.close != nullptr) {
      api.close(session->hpc);
    }
    session->hpc = nullptr;
  }
  if (session->input_write != nullptr) {
    ::CancelIoEx(session->input_write, nullptr);
  }
  if (session->writer_thread.joinable()) {
    session->writer_thread.join();
  }
  if (session->output_read != nullptr) {
    ::CancelIoEx(session->output_read, nullptr);
  }
  if (session->reader_thread.joinable()) {
    session->reader_thread.join();
  }
  if (session->input_write != nullptr) {
    ::CloseHandle(session->input_write);
    session->input_write = nullptr;
  }
  if (session->output_read != nullptr) {
    ::CloseHandle(session->output_read);
    session->output_read = nullptr;
  }
  if (session->job_handle != nullptr) {
    ::CloseHandle(session->job_handle);
    session->job_handle = nullptr;
  }
  if (session->process_handle != nullptr) {
    ::CloseHandle(session->process_handle);
    session->process_handle = nullptr;
  }
  if (session->thread_handle != nullptr) {
    ::CloseHandle(session->thread_handle);
    session->thread_handle = nullptr;
  }
}

void PtyBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
  if (call.method_name() == "start") {
    HandleStart(args, std::move(result));
  } else if (call.method_name() == "write") {
    HandleWrite(args);
    result->Success();
  } else if (call.method_name() == "resize") {
    HandleResize(args);
    result->Success();
  } else if (call.method_name() == "kill") {
    HandleKill(args);
    result->Success();
  } else {
    result->NotImplemented();
  }
}

void PtyBridge::HandleStart(
    const flutter::EncodableMap* args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const ConPtyApi& conpty = GetConPtyApi();
  if (!conpty.available) {
    result->Error("PTY_UNSUPPORTED",
                  "ConPTY requires Windows 10 1809 or newer");
    return;
  }

  ResolveTopLevelWindow();

  int cols = 80;
  int rows = 24;
  bool include_parent_env = true;
  std::string executable = "powershell.exe";
  std::string working_dir;
  std::vector<std::string> arguments;
  std::map<std::string, std::string> env_overrides;

  if (args != nullptr) {
    if (auto it = args->find(flutter::EncodableValue("cols"));
        it != args->end()) {
      if (const auto* v = std::get_if<int>(&it->second)) cols = *v;
    }
    if (auto it = args->find(flutter::EncodableValue("rows"));
        it != args->end()) {
      if (const auto* v = std::get_if<int>(&it->second)) rows = *v;
    }
    if (auto it = args->find(flutter::EncodableValue("includeParentEnvironment"));
        it != args->end()) {
      if (const auto* v = std::get_if<bool>(&it->second)) {
        include_parent_env = *v;
      }
    }
    if (auto it = args->find(flutter::EncodableValue("executable"));
        it != args->end()) {
      if (const auto* v = std::get_if<std::string>(&it->second);
          v != nullptr && !v->empty()) {
        executable = *v;
      }
    }
    if (auto it = args->find(flutter::EncodableValue("workingDirectory"));
        it != args->end()) {
      if (const auto* v = std::get_if<std::string>(&it->second)) {
        working_dir = *v;
      }
    }
    if (auto it = args->find(flutter::EncodableValue("arguments"));
        it != args->end()) {
      if (const auto* list = std::get_if<flutter::EncodableList>(&it->second)) {
        for (const auto& item : *list) {
          if (const auto* s = std::get_if<std::string>(&item)) {
            arguments.push_back(*s);
          }
        }
      }
    }
    if (auto it = args->find(flutter::EncodableValue("environment"));
        it != args->end()) {
      if (const auto* map = std::get_if<flutter::EncodableMap>(&it->second)) {
        for (const auto& kv : *map) {
          const auto* k = std::get_if<std::string>(&kv.first);
          const auto* v = std::get_if<std::string>(&kv.second);
          if (k != nullptr && v != nullptr) {
            env_overrides[*k] = *v;
          }
        }
      }
    }
  }

  HANDLE input_read = nullptr;
  HANDLE input_write = nullptr;
  HANDLE output_read = nullptr;
  HANDLE output_write = nullptr;
  if (!CreatePipe(&input_read, &input_write, nullptr, 0) ||
      !CreatePipe(&output_read, &output_write, nullptr, 0)) {
    if (input_read) CloseHandle(input_read);
    if (input_write) CloseHandle(input_write);
    if (output_read) CloseHandle(output_read);
    if (output_write) CloseHandle(output_write);
    result->Error("PTY_PIPE_FAILED", "CreatePipe failed");
    return;
  }

  COORD size{ClampPtyCoord(cols, 80), ClampPtyCoord(rows, 24)};
  HPCON hpc = nullptr;
  HRESULT hr = conpty.create(size, input_read, output_write, 0, &hpc);
  CloseHandle(input_read);
  CloseHandle(output_write);
  if (FAILED(hr)) {
    CloseHandle(input_write);
    CloseHandle(output_read);
    result->Error("PTY_CREATE_FAILED", "CreatePseudoConsole failed");
    return;
  }

  SIZE_T attr_size = 0;
  InitializeProcThreadAttributeList(nullptr, 1, 0, &attr_size);
  std::vector<BYTE> attr_buf(attr_size);
  auto* attr_list = reinterpret_cast<LPPROC_THREAD_ATTRIBUTE_LIST>(attr_buf.data());
  if (!InitializeProcThreadAttributeList(attr_list, 1, 0, &attr_size)) {
    conpty.close(hpc);
    CloseHandle(input_write);
    CloseHandle(output_read);
    result->Error("PTY_ATTR_FAILED", "InitializeProcThreadAttributeList failed");
    return;
  }
  if (!UpdateProcThreadAttribute(attr_list, 0, PROC_THREAD_ATTRIBUTE_PSEUDOCONSOLE,
                                 hpc, sizeof(hpc), nullptr, nullptr)) {
    DeleteProcThreadAttributeList(attr_list);
    conpty.close(hpc);
    CloseHandle(input_write);
    CloseHandle(output_read);
    result->Error("PTY_ATTR_FAILED", "UpdateProcThreadAttribute failed");
    return;
  }

  STARTUPINFOEXW si{};
  si.StartupInfo.cb = sizeof(STARTUPINFOEXW);
  si.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
  si.StartupInfo.hStdInput = nullptr;
  si.StartupInfo.hStdOutput = nullptr;
  si.StartupInfo.hStdError = nullptr;
  si.lpAttributeList = attr_list;
  PROCESS_INFORMATION pi{};

  std::vector<std::wstring> wide_args;
  wide_args.reserve(arguments.size());
  for (const auto& arg : arguments) {
    wide_args.push_back(Utf8ToWide(arg));
  }
  std::wstring cmd = BuildWindowsCommandLine(Utf8ToWide(executable), wide_args);
  std::vector<wchar_t> cmd_buf(cmd.begin(), cmd.end());
  cmd_buf.push_back(L'\0');
  std::wstring cwd = Utf8ToWide(working_dir);

  std::wstring env_block;
  DWORD creation_flags = EXTENDED_STARTUPINFO_PRESENT | CREATE_SUSPENDED;
  if (!include_parent_env || !env_overrides.empty()) {
    creation_flags |= CREATE_UNICODE_ENVIRONMENT;
    std::map<std::wstring, std::wstring, WideCaseInsensitiveLess> merged_env;
    if (include_parent_env) {
      LPWCH parent_env = GetEnvironmentStringsW();
      if (parent_env != nullptr) {
        for (LPWCH p = parent_env; *p != L'\0'; p += wcslen(p) + 1) {
          std::wstring entry(p);
          const size_t eq = entry.find(L'=', 1);
          if (eq != std::wstring::npos) {
            merged_env[entry.substr(0, eq)] = entry.substr(eq + 1);
          }
        }
        FreeEnvironmentStringsW(parent_env);
      }
    }
    for (const auto& kv : env_overrides) {
      if (kv.first.empty() || kv.first.find('=') != std::string::npos ||
          kv.first.find('\0') != std::string::npos ||
          kv.second.find('\0') != std::string::npos) {
        continue;
      }
      std::wstring wk = Utf8ToWide(kv.first);
      if (!wk.empty() && wk.find(L'=') == std::wstring::npos &&
          wk.find(L'\0') == std::wstring::npos) {
        merged_env[wk] = Utf8ToWide(kv.second);
      }
    }
    for (const auto& kv : merged_env) {
      env_block.append(kv.first);
      env_block.push_back(L'=');
      env_block.append(kv.second);
      env_block.push_back(L'\0');
    }
    if (env_block.empty()) {
      env_block.push_back(L'\0');
    }
    env_block.push_back(L'\0');
  }

  BOOL ok = CreateProcessW(
      nullptr, cmd_buf.data(), nullptr, nullptr, FALSE, creation_flags,
      env_block.empty() ? nullptr : env_block.data(),
      cwd.empty() ? nullptr : cwd.c_str(), &si.StartupInfo, &pi);
  DeleteProcThreadAttributeList(attr_list);

  if (!ok) {
    conpty.close(hpc);
    CloseHandle(input_write);
    CloseHandle(output_read);
    result->Error("PTY_SPAWN_FAILED", "CreateProcessW failed");
    return;
  }

  // Bind the spawned shell to a Kill-On-Close Job Object so terminating the
  // session also cleans up descendant processes holding ConPTY pipe handles.
  HANDLE job = ::CreateJobObjectW(nullptr, nullptr);
  if (job != nullptr) {
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION jeli{};
    jeli.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    ::SetInformationJobObject(job, JobObjectExtendedLimitInformation, &jeli,
                              sizeof(jeli));
    if (!::AssignProcessToJobObject(job, pi.hProcess)) {
      ::CloseHandle(job);
      job = nullptr;
    }
  }
  ::ResumeThread(pi.hThread);

  auto session = std::make_unique<Session>();
  session->id = next_session_id_++;
  session->hpc = hpc;
  session->input_write = input_write;
  session->output_read = output_read;
  session->process_handle = pi.hProcess;
  session->thread_handle = pi.hThread;
  session->job_handle = job;

  int session_id = session->id;
  Session* raw_session = session.get();
  session->writer_thread = std::thread([raw_session]() {
    for (;;) {
      std::string chunk;
      {
        std::unique_lock<std::mutex> lock(raw_session->write_mutex);
        raw_session->write_cv.wait(lock, [raw_session]() {
          return raw_session->closed.load() ||
                 !raw_session->write_queue.empty();
        });
        if (raw_session->closed.load() || raw_session->write_queue.empty()) {
          break;
        }
        chunk = std::move(raw_session->write_queue.front());
        raw_session->write_queue.pop_front();
        raw_session->write_queued_bytes -= chunk.size();
      }
      size_t offset = 0;
      while (offset < chunk.size() && !raw_session->closed.load()) {
        DWORD written = 0;
        if (!::WriteFile(raw_session->input_write, chunk.data() + offset,
                         static_cast<DWORD>(chunk.size() - offset), &written,
                         nullptr) ||
            written == 0) {
          return;
        }
        offset += static_cast<size_t>(written);
      }
    }
  });

  auto state = shared_state_;
  session->reader_thread = std::thread([state, raw_session, session_id]() {
    Utf8StreamSanitizer sanitizer;
    char buf[4096];
    DWORD bytes_read = 0;
    while (ReadFile(raw_session->output_read, buf, sizeof(buf), &bytes_read,
                    nullptr) &&
           bytes_read > 0) {
      if (raw_session->closed.load()) {
        continue;
      }
      std::string clean = sanitizer.Process(buf, static_cast<size_t>(bytes_read));
      if (!clean.empty()) {
        PtyEvent ev;
        ev.type = PtyEvent::Type::kData;
        ev.session_id = session_id;
        ev.data = std::move(clean);
        PushPtyEvent(state, std::move(ev));
      }
    }
    if (!raw_session->closed.load()) {
      std::string tail = sanitizer.Flush();
      if (!tail.empty()) {
        PtyEvent ev;
        ev.type = PtyEvent::Type::kData;
        ev.session_id = session_id;
        ev.data = std::move(tail);
        PushPtyEvent(state, std::move(ev));
      }
      WaitForSingleObject(raw_session->process_handle, 2000);
      DWORD exit_code = 0;
      GetExitCodeProcess(raw_session->process_handle, &exit_code);
      PtyEvent ev;
      ev.type = PtyEvent::Type::kExit;
      ev.session_id = session_id;
      ev.exit_code = static_cast<int>(exit_code);
      PushPtyEvent(state, std::move(ev));
    }
  });

  {
    std::lock_guard<std::mutex> lock(sessions_mutex_);
    sessions_[session_id] = std::move(session);
  }
  result->Success(flutter::EncodableValue(session_id));
}

void PtyBridge::HandleWrite(const flutter::EncodableMap* args) {
  if (args == nullptr) return;
  int id = 0;
  std::string data;
  if (auto it = args->find(flutter::EncodableValue("sessionId"));
      it != args->end()) {
    if (const auto* v = std::get_if<int>(&it->second)) id = *v;
  }
  if (auto it = args->find(flutter::EncodableValue("data"));
      it != args->end()) {
    if (const auto* v = std::get_if<std::string>(&it->second)) data = *v;
  }
  if (data.empty()) return;

  std::lock_guard<std::mutex> lock(sessions_mutex_);
  auto it = sessions_.find(id);
  if (it != sessions_.end() && !it->second->closed.load()) {
    Session* s = it->second.get();
    {
      std::lock_guard<std::mutex> wlock(s->write_mutex);
      if (s->write_queued_bytes + data.size() <= kMaxPtyWriteQueueBytes) {
        s->write_queued_bytes += data.size();
        s->write_queue.push_back(std::move(data));
      }
    }
    s->write_cv.notify_one();
  }
}

void PtyBridge::HandleResize(const flutter::EncodableMap* args) {
  if (args == nullptr) return;
  int id = 0;
  int cols = 80;
  int rows = 24;
  if (auto it = args->find(flutter::EncodableValue("sessionId"));
      it != args->end()) {
    if (const auto* v = std::get_if<int>(&it->second)) id = *v;
  }
  if (auto it = args->find(flutter::EncodableValue("cols"));
      it != args->end()) {
    if (const auto* v = std::get_if<int>(&it->second)) cols = *v;
  }
  if (auto it = args->find(flutter::EncodableValue("rows"));
      it != args->end()) {
    if (const auto* v = std::get_if<int>(&it->second)) rows = *v;
  }

  const ConPtyApi& conpty = GetConPtyApi();
  if (!conpty.available) return;

  std::lock_guard<std::mutex> lock(sessions_mutex_);
  auto it = sessions_.find(id);
  if (it != sessions_.end() && it->second->hpc != nullptr) {
    COORD size{ClampPtyCoord(cols, 80), ClampPtyCoord(rows, 24)};
    conpty.resize(it->second->hpc, size);
  }
}

void PtyBridge::HandleKill(const flutter::EncodableMap* args) {
  if (args == nullptr) return;
  int id = 0;
  if (auto it = args->find(flutter::EncodableValue("sessionId"));
      it != args->end()) {
    if (const auto* v = std::get_if<int>(&it->second)) id = *v;
  }
  std::unique_ptr<Session> target;
  {
    std::lock_guard<std::mutex> lock(sessions_mutex_);
    auto it = sessions_.find(id);
    if (it != sessions_.end()) {
      target = std::move(it->second);
      sessions_.erase(it);
    }
  }
  CleanupSession(std::move(target));
}

}  // namespace libadwaitter
