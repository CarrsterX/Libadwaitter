#include "pty/pty_bridge.h"

#include <string>
#include <vector>

namespace libadwaitter {

namespace {

constexpr char kPtyChannelName[] = "com.carrster.libadwaitter/pty";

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

PtyBridge::PtyBridge(flutter::PluginRegistrarWindows* registrar) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      registrar->messenger(), kPtyChannelName,
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleMethodCall(call, std::move(result));
      });
}

PtyBridge::~PtyBridge() {
  std::map<int, std::unique_ptr<Session>> to_cleanup;
  {
    std::lock_guard<std::mutex> lock(sessions_mutex_);
    to_cleanup.swap(sessions_);
  }
  for (auto& pair : to_cleanup) {
    CleanupSession(std::move(pair.second));
  }
}

void PtyBridge::CleanupSession(std::unique_ptr<Session> session) {
  if (!session) return;
  session->closed = true;
  if (session->hpc != nullptr) {
    ClosePseudoConsole(session->hpc);
    session->hpc = nullptr;
  }
  if (session->input_write != nullptr) {
    CloseHandle(session->input_write);
    session->input_write = nullptr;
  }
  if (session->output_read != nullptr) {
    CloseHandle(session->output_read);
    session->output_read = nullptr;
  }
  if (session->process_handle != nullptr) {
    TerminateProcess(session->process_handle, 0);
    CloseHandle(session->process_handle);
    session->process_handle = nullptr;
  }
  if (session->thread_handle != nullptr) {
    CloseHandle(session->thread_handle);
    session->thread_handle = nullptr;
  }
  if (session->reader_thread.joinable()) {
    session->reader_thread.join();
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
  int cols = 80;
  int rows = 24;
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

  COORD size{static_cast<SHORT>(cols > 0 ? cols : 80),
             static_cast<SHORT>(rows > 0 ? rows : 24)};
  HPCON hpc = nullptr;
  HRESULT hr = CreatePseudoConsole(size, input_read, output_write, 0, &hpc);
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
  if (!InitializeProcThreadAttributeList(attr_list, 1, 0, &attr_size) ||
      !UpdateProcThreadAttribute(attr_list, 0, PROC_THREAD_ATTRIBUTE_PSEUDOCONSOLE,
                                 hpc, sizeof(hpc), nullptr, nullptr)) {
    ClosePseudoConsole(hpc);
    CloseHandle(input_write);
    CloseHandle(output_read);
    result->Error("PTY_ATTR_FAILED", "UpdateProcThreadAttribute failed");
    return;
  }

  STARTUPINFOEXW si{};
  si.StartupInfo.cb = sizeof(STARTUPINFOEXW);
  si.lpAttributeList = attr_list;
  PROCESS_INFORMATION pi{};

  std::wstring cmd = Utf8ToWide(executable);
  for (const auto& arg : arguments) {
    cmd += L" ";
    std::wstring warg = Utf8ToWide(arg);
    if (warg.find(L' ') != std::wstring::npos || warg.empty()) {
      cmd += L"\"" + warg + L"\"";
    } else {
      cmd += warg;
    }
  }
  std::wstring cwd = Utf8ToWide(working_dir);

  std::wstring env_block;
  DWORD creation_flags = EXTENDED_STARTUPINFO_PRESENT;
  if (!env_overrides.empty()) {
    creation_flags |= CREATE_UNICODE_ENVIRONMENT;
    LPWCH parent_env = GetEnvironmentStringsW();
    if (parent_env != nullptr) {
      for (LPWCH p = parent_env; *p != L'\0'; p += wcslen(p) + 1) {
        env_block.append(p);
        env_block.push_back(L'\0');
      }
      FreeEnvironmentStringsW(parent_env);
    }
    for (const auto& kv : env_overrides) {
      env_block.append(Utf8ToWide(kv.first));
      env_block.push_back(L'=');
      env_block.append(Utf8ToWide(kv.second));
      env_block.push_back(L'\0');
    }
    env_block.push_back(L'\0');
  }

  BOOL ok = CreateProcessW(
      nullptr, cmd.data(), nullptr, nullptr, FALSE, creation_flags,
      env_block.empty() ? nullptr : env_block.data(),
      cwd.empty() ? nullptr : cwd.c_str(), &si.StartupInfo, &pi);
  DeleteProcThreadAttributeList(attr_list);

  if (!ok) {
    ClosePseudoConsole(hpc);
    CloseHandle(input_write);
    CloseHandle(output_read);
    result->Error("PTY_SPAWN_FAILED", "CreateProcessW failed");
    return;
  }

  auto session = std::make_unique<Session>();
  session->id = next_session_id_++;
  session->hpc = hpc;
  session->input_write = input_write;
  session->output_read = output_read;
  session->process_handle = pi.hProcess;
  session->thread_handle = pi.hThread;

  int session_id = session->id;
  Session* raw_session = session.get();
  session->reader_thread = std::thread([this, raw_session, session_id]() {
    char buf[4096];
    DWORD bytes_read = 0;
    while (!raw_session->closed &&
           ReadFile(raw_session->output_read, buf, sizeof(buf), &bytes_read,
                    nullptr) &&
           bytes_read > 0) {
      std::string chunk(buf, bytes_read);
      flutter::EncodableMap args;
      args[flutter::EncodableValue("sessionId")] =
          flutter::EncodableValue(session_id);
      args[flutter::EncodableValue("data")] = flutter::EncodableValue(chunk);
      channel_->InvokeMethod(
          "onData", std::make_unique<flutter::EncodableValue>(args));
    }
    if (!raw_session->closed) {
      DWORD exit_code = 0;
      GetExitCodeProcess(raw_session->process_handle, &exit_code);
      flutter::EncodableMap args;
      args[flutter::EncodableValue("sessionId")] =
          flutter::EncodableValue(session_id);
      args[flutter::EncodableValue("exitCode")] =
          flutter::EncodableValue(static_cast<int>(exit_code));
      channel_->InvokeMethod(
          "onExit", std::make_unique<flutter::EncodableValue>(args));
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
  if (it != sessions_.end() && it->second->input_write != nullptr) {
    DWORD written = 0;
    WriteFile(it->second->input_write, data.data(),
              static_cast<DWORD>(data.size()), &written, nullptr);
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

  std::lock_guard<std::mutex> lock(sessions_mutex_);
  auto it = sessions_.find(id);
  if (it != sessions_.end() && it->second->hpc != nullptr) {
    COORD size{static_cast<SHORT>(cols > 0 ? cols : 80),
               static_cast<SHORT>(rows > 0 ? rows : 24)};
    ResizePseudoConsole(it->second->hpc, size);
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
