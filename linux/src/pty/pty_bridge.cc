#include "pty/pty_bridge.h"

#include <errno.h>
#include <fcntl.h>
#include <pty.h>
#include <signal.h>
#include <sys/ioctl.h>
#include <sys/resource.h>
#include <sys/syscall.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <map>
#include <memory>
#include <set>
#include <string>
#include <vector>

namespace libadwaitter {

namespace {

constexpr char kPtyChannelName[] = "com.carrster.libadwaitter/pty";
constexpr size_t kMaxReadBytesPerTick = 65536;
constexpr size_t kMaxWriteQueueBytes = 4 * 1024 * 1024;

struct PtySession {
  int id = 0;
  int master_fd = -1;
  pid_t child_pid = -1;
  guint watch_id = 0;
  guint write_watch_id = 0;
  GIOChannel* io_channel = nullptr;
  std::string utf8_pending;
  std::string write_queue;
};

struct PendingChildReap {
  pid_t pid = -1;
  int session_id = 0;
  bool send_exit = false;
  guint child_watch_id = 0;
  guint kill_timeout_id = 0;
};

FlMethodChannel* g_pty_channel = nullptr;
int g_next_session_id = 1;
std::map<int, std::unique_ptr<PtySession>> g_sessions;
std::set<PendingChildReap*> g_pending_reaps;

int DecodeWaitStatus(int status) {
  if (WIFEXITED(status)) {
    return WEXITSTATUS(status);
  }
  if (WIFSIGNALED(status)) {
    return 128 + WTERMSIG(status);
  }
  return 0;
}

unsigned short ClampPtyDimension(int value, unsigned short fallback) {
  if (value <= 0) return fallback;
  return static_cast<unsigned short>(std::max(1, std::min(value, 32767)));
}

size_t IncompleteUtf8TailBytes(const std::string& buf) {
  const size_t n = buf.size();
  if (n == 0) return 0;
  // Walk back at most 3 bytes to see if the buffer ends with a valid lead byte
  // whose continuation bytes have not all arrived yet.
  const size_t max_back = std::min<size_t>(n, 3);
  for (size_t back = 1; back <= max_back; ++back) {
    const unsigned char b = static_cast<unsigned char>(buf[n - back]);
    if ((b & 0xC0) == 0x80) {
      continue;  // Continuation byte; keep scanning left for lead byte.
    }
    size_t expected_len = 0;
    if (b >= 0xC2 && b <= 0xDF) {
      expected_len = 2;
    } else if (b >= 0xE0 && b <= 0xEF) {
      expected_len = 3;
    } else if (b >= 0xF0 && b <= 0xF4) {
      expected_len = 4;
    }
    if (expected_len > back) {
      return back;
    }
    return 0;
  }
  return 0;
}

void EmitRawUtf8(int session_id, const char* data, gsize len) {
  if (g_pty_channel == nullptr || len == 0) return;
  g_autofree gchar* valid_utf8 =
      g_utf8_make_valid(data, static_cast<gssize>(len));
  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "sessionId", fl_value_new_int(session_id));
  fl_value_set_string_take(args, "data", fl_value_new_string(valid_utf8));
  fl_method_channel_invoke_method(g_pty_channel, "onData", args, nullptr,
                                  nullptr, nullptr);
}

void EmitSessionData(PtySession* session, const char* data, gsize len,
                     bool flush_all = false) {
  if (session == nullptr || g_pty_channel == nullptr) return;
  if (len > 0) {
    session->utf8_pending.append(data, len);
  }
  if (session->utf8_pending.empty()) return;
  const size_t tail =
      flush_all ? 0 : IncompleteUtf8TailBytes(session->utf8_pending);
  const size_t emit_len = session->utf8_pending.size() - tail;
  if (emit_len > 0) {
    EmitRawUtf8(session->id, session->utf8_pending.data(), emit_len);
    if (tail == 0) {
      session->utf8_pending.clear();
    } else {
      session->utf8_pending.erase(0, emit_len);
    }
  }
}

void EmitExit(int session_id, int exit_code) {
  if (g_pty_channel == nullptr) return;
  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "sessionId", fl_value_new_int(session_id));
  fl_value_set_string_take(args, "exitCode", fl_value_new_int(exit_code));
  fl_method_channel_invoke_method(g_pty_channel, "onExit", args, nullptr,
                                  nullptr, nullptr);
}

gboolean OnKillEscalationTimeout(gpointer user_data) {
  auto* reap = static_cast<PendingChildReap*>(user_data);
  if (reap == nullptr) return G_SOURCE_REMOVE;
  reap->kill_timeout_id = 0;
  if (reap->pid > 0) {
    kill(-reap->pid, SIGKILL);
    kill(reap->pid, SIGKILL);
  }
  return G_SOURCE_REMOVE;
}

void OnChildReaped(GPid pid, gint wait_status, gpointer user_data) {
  auto* reap = static_cast<PendingChildReap*>(user_data);
  g_spawn_close_pid(pid);
  if (reap == nullptr) return;
  reap->child_watch_id = 0;
  if (reap->kill_timeout_id != 0) {
    g_source_remove(reap->kill_timeout_id);
    reap->kill_timeout_id = 0;
  }
  g_pending_reaps.erase(reap);
  const bool send_exit = reap->send_exit;
  const int session_id = reap->session_id;
  delete reap;
  if (send_exit) {
    EmitExit(session_id, DecodeWaitStatus(wait_status));
  }
}

void CleanupSession(PtySession* session, bool send_exit, bool remove_watch) {
  if (session == nullptr) return;
  if (send_exit && !session->utf8_pending.empty()) {
    EmitSessionData(session, nullptr, 0, true);
  } else {
    session->utf8_pending.clear();
  }
  session->write_queue.clear();
  if (remove_watch && session->watch_id != 0) {
    g_source_remove(session->watch_id);
  }
  session->watch_id = 0;
  if (session->write_watch_id != 0) {
    g_source_remove(session->write_watch_id);
    session->write_watch_id = 0;
  }
  if (session->io_channel != nullptr) {
    g_io_channel_unref(session->io_channel);
    session->io_channel = nullptr;
  }
  if (session->master_fd >= 0) {
    close(session->master_fd);
    session->master_fd = -1;
  }
  if (session->child_pid > 0) {
    const pid_t pid = session->child_pid;
    session->child_pid = -1;
    int status = 0;
    const pid_t res = waitpid(pid, &status, WNOHANG);
    if (res == pid) {
      if (send_exit) {
        EmitExit(session->id, DecodeWaitStatus(status));
      }
      return;
    }
    if (res == 0) {
      kill(-pid, SIGHUP);
      kill(pid, SIGHUP);
      auto* reap = new PendingChildReap();
      reap->pid = pid;
      reap->session_id = session->id;
      reap->send_exit = send_exit;
      g_pending_reaps.insert(reap);
      reap->child_watch_id = g_child_watch_add(pid, OnChildReaped, reap);
      reap->kill_timeout_id =
          g_timeout_add(1500, OnKillEscalationTimeout, reap);
      return;
    }
  }
  if (send_exit) {
    EmitExit(session->id, 0);
  }
}

gboolean OnMasterWritable(GIOChannel* /*source*/,
                          GIOCondition condition,
                          gpointer user_data) {
  int session_id = GPOINTER_TO_INT(user_data);
  auto it = g_sessions.find(session_id);
  if (it == g_sessions.end()) return G_SOURCE_REMOVE;
  PtySession* session = it->second.get();

  if ((condition & (G_IO_ERR | G_IO_HUP | G_IO_NVAL)) != 0 ||
      session->master_fd < 0) {
    session->write_queue.clear();
    session->write_watch_id = 0;
    return G_SOURCE_REMOVE;
  }

  while (!session->write_queue.empty()) {
    ssize_t n = write(session->master_fd, session->write_queue.data(),
                      session->write_queue.size());
    if (n > 0) {
      session->write_queue.erase(0, static_cast<size_t>(n));
    } else if (n == -1 && errno == EINTR) {
      continue;
    } else if (n == -1 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
      return G_SOURCE_CONTINUE;
    } else {
      session->write_queue.clear();
      break;
    }
  }

  session->write_watch_id = 0;
  return G_SOURCE_REMOVE;
}

gboolean OnMasterReadable(GIOChannel* /*source*/,
                          GIOCondition condition,
                          gpointer user_data) {
  int session_id = GPOINTER_TO_INT(user_data);
  auto it = g_sessions.find(session_id);
  if (it == g_sessions.end()) return G_SOURCE_REMOVE;
  PtySession* session = it->second.get();

  if ((condition & G_IO_IN) != 0) {
    char buf[4096];
    size_t total_read = 0;
    while (total_read < kMaxReadBytesPerTick) {
      ssize_t n = read(session->master_fd, buf, sizeof(buf));
      if (n > 0) {
        total_read += static_cast<size_t>(n);
        EmitSessionData(session, buf, static_cast<gsize>(n), false);
      } else if (n == -1 && errno == EINTR) {
        continue;
      } else if (n == -1 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
        break;
      } else {
        CleanupSession(session, true, false);
        g_sessions.erase(it);
        return G_SOURCE_REMOVE;
      }
    }
  }

  if ((condition & (G_IO_HUP | G_IO_ERR | G_IO_NVAL)) != 0) {
    CleanupSession(session, true, false);
    g_sessions.erase(it);
    return G_SOURCE_REMOVE;
  }

  return G_SOURCE_CONTINUE;
}

void HandleStart(FlMethodCall* method_call, FlValue* args) {
  int cols = 80;
  int rows = 24;
  bool include_parent_env = true;
  std::string executable;
  std::string working_dir;
  std::vector<std::string> arguments;
  std::map<std::string, std::string> env_vars;

  if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
    if (FlValue* v = fl_value_lookup_string(args, "cols")) {
      if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) {
        cols = static_cast<int>(fl_value_get_int(v));
      }
    }
    if (FlValue* v = fl_value_lookup_string(args, "rows")) {
      if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) {
        rows = static_cast<int>(fl_value_get_int(v));
      }
    }
    if (FlValue* v = fl_value_lookup_string(args, "includeParentEnvironment")) {
      if (fl_value_get_type(v) == FL_VALUE_TYPE_BOOL) {
        include_parent_env = fl_value_get_bool(v);
      }
    }
    if (FlValue* v = fl_value_lookup_string(args, "executable")) {
      if (fl_value_get_type(v) == FL_VALUE_TYPE_STRING) {
        executable = fl_value_get_string(v);
      }
    }
    if (FlValue* v = fl_value_lookup_string(args, "workingDirectory")) {
      if (fl_value_get_type(v) == FL_VALUE_TYPE_STRING) {
        working_dir = fl_value_get_string(v);
      }
    }
    if (FlValue* v = fl_value_lookup_string(args, "arguments")) {
      if (fl_value_get_type(v) == FL_VALUE_TYPE_LIST) {
        size_t len = fl_value_get_length(v);
        for (size_t i = 0; i < len; ++i) {
          FlValue* item = fl_value_get_list_value(v, i);
          if (fl_value_get_type(item) == FL_VALUE_TYPE_STRING) {
            arguments.emplace_back(fl_value_get_string(item));
          }
        }
      }
    }
    if (FlValue* v = fl_value_lookup_string(args, "environment")) {
      if (fl_value_get_type(v) == FL_VALUE_TYPE_MAP) {
        size_t len = fl_value_get_length(v);
        for (size_t i = 0; i < len; ++i) {
          FlValue* k = fl_value_get_map_key(v, i);
          FlValue* val = fl_value_get_map_value(v, i);
          if (fl_value_get_type(k) == FL_VALUE_TYPE_STRING &&
              fl_value_get_type(val) == FL_VALUE_TYPE_STRING) {
            env_vars[fl_value_get_string(k)] = fl_value_get_string(val);
          }
        }
      }
    }
  }

  if (executable.empty()) {
    const char* env_shell = std::getenv("SHELL");
    executable = (env_shell != nullptr && env_shell[0] != '\0') ? env_shell : "/bin/bash";
  }

  // Resolve executable path BEFORE forkpty() so the child only calls
  // async-signal-safe execve() instead of execvpe().
  std::string resolved_executable = executable;
  if (resolved_executable.find('/') == std::string::npos) {
    g_autofree gchar* found = g_find_program_in_path(resolved_executable.c_str());
    if (found != nullptr && found[0] != '\0') {
      resolved_executable = found;
    }
  }

  struct winsize ws {};
  ws.ws_col = ClampPtyDimension(cols, 80);
  ws.ws_row = ClampPtyDimension(rows, 24);

  // Build argv and envp BEFORE forkpty() so the child does zero heap allocations.
  std::vector<char*> argv;
  argv.push_back(const_cast<char*>(resolved_executable.c_str()));
  for (auto& arg : arguments) {
    argv.push_back(const_cast<char*>(arg.c_str()));
  }
  argv.push_back(nullptr);

  std::map<std::string, std::string> merged_env;
  if (include_parent_env && ::environ != nullptr) {
    for (char** p = ::environ; *p != nullptr; ++p) {
      std::string entry(*p);
      size_t eq = entry.find('=');
      if (eq != std::string::npos) {
        merged_env[entry.substr(0, eq)] = entry.substr(eq + 1);
      }
    }
    merged_env.erase("TERM_PROGRAM");
    merged_env.erase("TERM_PROGRAM_VERSION");
    merged_env.erase("VTE_VERSION");
    merged_env.erase("VSCODE_INJECTION");
    merged_env.erase("VSCODE_NONCE");
    merged_env.erase("VSCODE_SHELL_INTEGRATION");
    merged_env.erase("VSCODE_GIT_IPC_HANDLE");
    merged_env.erase("KITTY_WINDOW_ID");
    merged_env.erase("WT_SESSION");
  }
  merged_env["TERM"] = "xterm-256color";
  merged_env["COLORTERM"] = "truecolor";
  for (const auto& kv : env_vars) {
    merged_env[kv.first] = kv.second;
  }
  std::vector<std::string> env_storage;
  env_storage.reserve(merged_env.size());
  for (const auto& kv : merged_env) {
    env_storage.push_back(kv.first + "=" + kv.second);
  }
  std::vector<char*> envp;
  envp.reserve(env_storage.size() + 1);
  for (auto& s : env_storage) {
    envp.push_back(const_cast<char*>(s.c_str()));
  }
  envp.push_back(nullptr);

  // Query open FD limit BEFORE forkpty() for async-signal-safe fallback.
  int fallback_max_fd = 4096;
  struct rlimit rl {};
  if (getrlimit(RLIMIT_NOFILE, &rl) == 0 && rl.rlim_cur != RLIM_INFINITY) {
    fallback_max_fd =
        static_cast<int>(std::min<rlim_t>(rl.rlim_cur, 65536));
  }

  int master_fd = -1;
  pid_t pid = forkpty(&master_fd, nullptr, nullptr, &ws);
  if (pid < 0) {
    fl_method_call_respond_error(method_call, "PTY_FORK_FAILED",
                                 std::strerror(errno), nullptr, nullptr);
    return;
  }

  if (pid == 0) {
    sigset_t empty_mask;
    sigemptyset(&empty_mask);
    sigprocmask(SIG_SETMASK, &empty_mask, nullptr);
    signal(SIGPIPE, SIG_DFL);
    signal(SIGINT, SIG_DFL);
    signal(SIGQUIT, SIG_DFL);
    signal(SIGTERM, SIG_DFL);
    signal(SIGHUP, SIG_DFL);
    signal(SIGCHLD, SIG_DFL);

    bool closed_all = false;
#ifdef SYS_close_range
    if (syscall(SYS_close_range, 3U, ~0U, 0U) == 0) {
      closed_all = true;
    }
#endif
    if (!closed_all) {
      for (int fd = 3; fd < fallback_max_fd; ++fd) {
        close(fd);
      }
    }

    if (!working_dir.empty()) {
      if (chdir(working_dir.c_str()) != 0) {
        // Ignore chdir failure; keep inherited cwd.
      }
    }
    execve(resolved_executable.c_str(), argv.data(), envp.data());
    _exit(127);
  }

  int fd_flags = fcntl(master_fd, F_GETFD, 0);
  if (fd_flags != -1) {
    fcntl(master_fd, F_SETFD, fd_flags | FD_CLOEXEC);
  }
  int flags = fcntl(master_fd, F_GETFL, 0);
  if (flags != -1) {
    fcntl(master_fd, F_SETFL, flags | O_NONBLOCK);
  }

  auto session = std::make_unique<PtySession>();
  session->id = g_next_session_id++;
  session->master_fd = master_fd;
  session->child_pid = pid;
  session->io_channel = g_io_channel_unix_new(master_fd);
  g_io_channel_set_encoding(session->io_channel, nullptr, nullptr);
  g_io_channel_set_buffered(session->io_channel, FALSE);
  session->watch_id = g_io_add_watch(
      session->io_channel,
      static_cast<GIOCondition>(G_IO_IN | G_IO_HUP | G_IO_ERR | G_IO_NVAL),
      OnMasterReadable, GINT_TO_POINTER(session->id));

  int id = session->id;
  g_sessions[id] = std::move(session);
  g_autoptr(FlValue) result = fl_value_new_int(id);
  fl_method_call_respond_success(method_call, result, nullptr);
}

void HandleWrite(FlMethodCall* method_call, FlValue* args) {
  int id = 0;
  const char* data = nullptr;
  if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
    if (FlValue* v = fl_value_lookup_string(args, "sessionId")) {
      if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) {
        id = static_cast<int>(fl_value_get_int(v));
      }
    }
    if (FlValue* v = fl_value_lookup_string(args, "data")) {
      if (fl_value_get_type(v) == FL_VALUE_TYPE_STRING) {
        data = fl_value_get_string(v);
      }
    }
  }
  auto it = g_sessions.find(id);
  if (it != g_sessions.end() && data != nullptr) {
    PtySession* session = it->second.get();
    size_t len = std::strlen(data);
    if (len > 0 && session->master_fd >= 0) {
      if (session->write_queue.empty()) {
        size_t offset = 0;
        while (offset < len) {
          ssize_t n = write(session->master_fd, data + offset, len - offset);
          if (n > 0) {
            offset += static_cast<size_t>(n);
          } else if (n == -1 && errno == EINTR) {
            continue;
          } else if (n == -1 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
            const size_t remaining = len - offset;
            if (remaining <= kMaxWriteQueueBytes) {
              session->write_queue.append(data + offset, remaining);
            }
            break;
          } else {
            break;
          }
        }
      } else if (session->write_queue.size() + len <= kMaxWriteQueueBytes) {
        session->write_queue.append(data, len);
      }
      if (!session->write_queue.empty() && session->write_watch_id == 0 &&
          session->io_channel != nullptr) {
        session->write_watch_id = g_io_add_watch(
            session->io_channel,
            static_cast<GIOCondition>(G_IO_OUT | G_IO_ERR | G_IO_HUP |
                                      G_IO_NVAL),
            OnMasterWritable, GINT_TO_POINTER(session->id));
      }
    }
  }
  fl_method_call_respond_success(method_call, nullptr, nullptr);
}

void HandleResize(FlMethodCall* method_call, FlValue* args) {
  int id = 0;
  int cols = 80;
  int rows = 24;
  if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
    if (FlValue* v = fl_value_lookup_string(args, "sessionId")) {
      if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) {
        id = static_cast<int>(fl_value_get_int(v));
      }
    }
    if (FlValue* v = fl_value_lookup_string(args, "cols")) {
      if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) {
        cols = static_cast<int>(fl_value_get_int(v));
      }
    }
    if (FlValue* v = fl_value_lookup_string(args, "rows")) {
      if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) {
        rows = static_cast<int>(fl_value_get_int(v));
      }
    }
  }
  auto it = g_sessions.find(id);
  if (it != g_sessions.end() && it->second->master_fd >= 0) {
    struct winsize ws {};
    ws.ws_col = ClampPtyDimension(cols, 80);
    ws.ws_row = ClampPtyDimension(rows, 24);
    ioctl(it->second->master_fd, TIOCSWINSZ, &ws);
  }
  fl_method_call_respond_success(method_call, nullptr, nullptr);
}

void HandleKill(FlMethodCall* method_call, FlValue* args) {
  int id = 0;
  if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
    if (FlValue* v = fl_value_lookup_string(args, "sessionId")) {
      if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) {
        id = static_cast<int>(fl_value_get_int(v));
      }
    }
  }
  auto it = g_sessions.find(id);
  if (it != g_sessions.end()) {
    CleanupSession(it->second.get(), false, true);
    g_sessions.erase(it);
  }
  fl_method_call_respond_success(method_call, nullptr, nullptr);
}

void OnPtyMethodCall(FlMethodChannel* /*channel*/,
                     FlMethodCall* method_call,
                     gpointer /*user_data*/) {
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);
  if (std::strcmp(method, "start") == 0) {
    HandleStart(method_call, args);
  } else if (std::strcmp(method, "write") == 0) {
    HandleWrite(method_call, args);
  } else if (std::strcmp(method, "resize") == 0) {
    HandleResize(method_call, args);
  } else if (std::strcmp(method, "kill") == 0) {
    HandleKill(method_call, args);
  } else {
    fl_method_call_respond_not_implemented(method_call, nullptr);
  }
}

}  // namespace

void RegisterPtyBridge(FlPluginRegistrar* registrar, GtkWindow* /*window*/) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_pty_channel = fl_method_channel_new(
      fl_plugin_registrar_get_messenger(registrar), kPtyChannelName,
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(g_pty_channel, OnPtyMethodCall,
                                            nullptr, nullptr);
}

void UnregisterPtyBridge() {
  for (auto& pair : g_sessions) {
    CleanupSession(pair.second.get(), false, true);
  }
  g_sessions.clear();
  for (auto* reap : g_pending_reaps) {
    reap->send_exit = false;
  }
  if (g_pty_channel != nullptr) {
    fl_method_channel_set_method_call_handler(g_pty_channel, nullptr, nullptr,
                                              nullptr);
    g_object_unref(g_pty_channel);
    g_pty_channel = nullptr;
  }
}

}  // namespace libadwaitter
