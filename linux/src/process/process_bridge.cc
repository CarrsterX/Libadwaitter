#include "process/process_bridge.h"

#include <signal.h>

#include <algorithm>
#include <cstdint>
#include <cstring>
#include <memory>
#include <string>
#include <unordered_map>
#include <vector>

#include "common/portal_result.h"
#include "portal/portal_bridge.h"

namespace {

constexpr size_t kReadChunkSize = 4096;
constexpr size_t kMaxCapturedBytes = 1024 * 1024;

struct ProcessSession {
  std::string id;
  GSubprocess* proc = nullptr;
  GCancellable* cancellable = nullptr;
  GInputStream* stdout_stream = nullptr;
  GInputStream* stderr_stream = nullptr;
  bool is_pkexec = false;
  bool cancelled_by_user = false;
  bool stdout_done = false;
  bool stderr_done = false;
  bool wait_done = false;
  bool finished = false;
  gboolean has_exit_code = FALSE;
  gint exit_code = 0;
  gboolean has_signal = FALSE;
  gint term_signal = 0;
  std::string stdout_buf;
  std::string stderr_buf;
  std::string wait_error;
  guint8 out_chunk[kReadChunkSize];
  guint8 err_chunk[kReadChunkSize];

  ~ProcessSession() {
    g_clear_object(&stdout_stream);
    g_clear_object(&stderr_stream);
    g_clear_object(&cancellable);
    g_clear_object(&proc);
  }
};

struct StreamCallbackCtx {
  std::shared_ptr<ProcessSession> session;
  bool is_stderr = false;
};

struct WaitCallbackCtx {
  std::shared_ptr<ProcessSession> session;
};

static uint64_t g_next_process_id = 1;
static std::unordered_map<std::string, std::shared_ptr<ProcessSession>>
    g_active_sessions;
static bool g_runner_alive = true;

static void emit_stream_chunk(const std::string& id,
                              bool is_stderr,
                              const guint8* data,
                              gssize len) {
  if (!g_runner_alive || data == nullptr || len <= 0) {
    return;
  }
  g_autoptr(FlValue) map = fl_value_new_map();
  fl_value_set_string_take(map, "id", fl_value_new_string(id.c_str()));
  fl_value_set_string_take(
      map, "type", fl_value_new_string(is_stderr ? "stderr" : "stdout"));
  fl_value_set_string_take(
      map, "data", fl_value_new_uint8_list(data, static_cast<size_t>(len)));
  libadwaitter::EmitProcessEvent(map);
}

static void append_bounded(std::string* target,
                           const guint8* data,
                           gssize len) {
  if (target == nullptr || data == nullptr || len <= 0) {
    return;
  }
  if (target->size() >= kMaxCapturedBytes) {
    return;
  }
  const size_t remaining = kMaxCapturedBytes - target->size();
  const size_t to_copy = std::min(static_cast<size_t>(len), remaining);
  target->append(reinterpret_cast<const char*>(data), to_copy);
}

static gchar* to_valid_utf8(const std::string& raw) {
  if (raw.empty()) {
    return g_strdup("");
  }
  return g_utf8_make_valid(raw.data(), static_cast<gssize>(raw.size()));
}

static void finalize_if_complete(const std::shared_ptr<ProcessSession>& s) {
  if (!s || s->finished || !s->stdout_done || !s->stderr_done || !s->wait_done) {
    return;
  }
  s->finished = true;
  g_active_sessions.erase(s->id);

  if (!g_runner_alive) {
    return;
  }

  g_autofree gchar* stdout_utf8 = to_valid_utf8(s->stdout_buf);
  g_autofree gchar* stderr_utf8 = to_valid_utf8(s->stderr_buf);

  FlValue* val = fl_value_new_map();
  if (s->has_exit_code) {
    fl_value_set_string_take(val, "exitCode", fl_value_new_int(s->exit_code));
  }
  if (s->has_signal) {
    fl_value_set_string_take(val, "signal", fl_value_new_int(s->term_signal));
  }
  fl_value_set_string_take(val, "stdout", fl_value_new_string(stdout_utf8));
  fl_value_set_string_take(val, "stderr", fl_value_new_string(stderr_utf8));

  const char* status = "granted";
  std::string err_msg;
  if (!s->wait_error.empty()) {
    status = "error";
    err_msg = s->wait_error;
  } else if (s->cancelled_by_user) {
    status = "cancelled";
    err_msg = "Process cancelled by caller.";
  } else if (s->is_pkexec && s->has_exit_code && s->exit_code == 126) {
    status = "cancelled";
    err_msg =
        (stderr_utf8 != nullptr && stderr_utf8[0] != '\0')
            ? std::string(stderr_utf8)
            : "Administrator prompt dismissed by user (or command exited with "
              "code 126).";
  } else if (s->is_pkexec && s->has_exit_code && s->exit_code == 127) {
    status = "denied";
    err_msg =
        (stderr_utf8 != nullptr && stderr_utf8[0] != '\0')
            ? std::string(stderr_utf8)
            : "Authorization failed or executable not found (exit code 127).";
  }

  g_autoptr(FlValue) event = fl_value_new_map();
  fl_value_set_string_take(event, "id", fl_value_new_string(s->id.c_str()));
  fl_value_set_string_take(event, "type", fl_value_new_string("done"));
  fl_value_set_string_take(event, "status", fl_value_new_string(status));
  fl_value_set_string_take(event, "value", val);
  if (!err_msg.empty()) {
    fl_value_set_string_take(event, "errorMessage",
                             fl_value_new_string(err_msg.c_str()));
  }
  libadwaitter::EmitProcessEvent(event);
}

static void on_stream_read(GObject* source_object,
                           GAsyncResult* res,
                           gpointer user_data) {
  std::unique_ptr<StreamCallbackCtx> ctx(
      static_cast<StreamCallbackCtx*>(user_data));
  std::shared_ptr<ProcessSession> s = ctx->session;
  GInputStream* stream = G_INPUT_STREAM(source_object);

  g_autoptr(GError) error = nullptr;
  const gssize bytes_read = g_input_stream_read_finish(stream, res, &error);
  if (bytes_read > 0) {
    guint8* buf = ctx->is_stderr ? s->err_chunk : s->out_chunk;
    append_bounded(ctx->is_stderr ? &s->stderr_buf : &s->stdout_buf, buf,
                   bytes_read);
    emit_stream_chunk(s->id, ctx->is_stderr, buf, bytes_read);
    auto* next_ctx = new StreamCallbackCtx{s, ctx->is_stderr};
    g_input_stream_read_async(stream, buf, kReadChunkSize, G_PRIORITY_DEFAULT,
                              s->cancellable, on_stream_read, next_ctx);
    return;
  }

  if (ctx->is_stderr) {
    s->stderr_done = true;
  } else {
    s->stdout_done = true;
  }
  finalize_if_complete(s);
}

static void on_process_wait_done(GObject* source_object,
                                 GAsyncResult* res,
                                 gpointer user_data) {
  std::unique_ptr<WaitCallbackCtx> ctx(
      static_cast<WaitCallbackCtx*>(user_data));
  std::shared_ptr<ProcessSession> s = ctx->session;
  GSubprocess* proc = G_SUBPROCESS(source_object);

  g_autoptr(GError) error = nullptr;
  const gboolean ok = g_subprocess_wait_finish(proc, res, &error);
  if (!ok) {
    if (error != nullptr &&
        !g_error_matches(error, G_IO_ERROR, G_IO_ERROR_CANCELLED)) {
      s->wait_error = error->message != nullptr ? error->message
                                                : "Failed waiting for process.";
    }
  } else {
    if (g_subprocess_get_if_exited(proc)) {
      s->has_exit_code = TRUE;
      s->exit_code = g_subprocess_get_exit_status(proc);
    } else if (g_subprocess_get_if_signaled(proc)) {
      s->has_signal = TRUE;
      s->term_signal = g_subprocess_get_term_sig(proc);
    }
  }
  s->wait_done = true;
  finalize_if_complete(s);
}

}  // namespace

namespace libadwaitter {

void StartStreamingProcess(FlMethodCall* method_call,
                           const std::vector<std::string>& argv,
                           const gchar* working_dir,
                           bool detached,
                           bool is_pkexec) {
  g_runner_alive = true;
  if (argv.empty() || argv[0].empty()) {
    g_autoptr(FlValue) reply =
        BuildPortalResult("error", nullptr, "Missing executable argument.");
    fl_method_call_respond_success(method_call, reply, nullptr);
    return;
  }

  std::vector<gchar*> c_argv;
  c_argv.reserve(argv.size() + 1);
  for (const auto& arg : argv) {
    c_argv.push_back(const_cast<gchar*>(arg.c_str()));
  }
  c_argv.push_back(nullptr);

  GSubprocessFlags flags =
      detached
          ? G_SUBPROCESS_FLAGS_NONE
          : static_cast<GSubprocessFlags>(G_SUBPROCESS_FLAGS_STDOUT_PIPE |
                                          G_SUBPROCESS_FLAGS_STDERR_PIPE);
  g_autoptr(GSubprocessLauncher) launcher = g_subprocess_launcher_new(flags);
  if (working_dir != nullptr && working_dir[0] != '\0') {
    g_subprocess_launcher_set_cwd(launcher, working_dir);
  }

  g_autoptr(GError) spawn_err = nullptr;
  GSubprocess* proc = g_subprocess_launcher_spawnv(
      launcher, reinterpret_cast<const gchar* const*>(c_argv.data()),
      &spawn_err);
  if (proc == nullptr) {
    g_autoptr(FlValue) reply = BuildPortalResult(
        "error", nullptr,
        spawn_err != nullptr ? spawn_err->message : "Failed to launch process.");
    fl_method_call_respond_success(method_call, reply, nullptr);
    return;
  }

  const std::string id = "proc_" + std::to_string(g_next_process_id++);
  g_autoptr(FlValue) reply =
      BuildPortalResult("granted", fl_value_new_string(id.c_str()), nullptr);
  fl_method_call_respond_success(method_call, reply, nullptr);

  if (detached) {
    g_object_unref(proc);
    g_autoptr(FlValue) val = fl_value_new_map();
    fl_value_set_string_take(val, "exitCode", fl_value_new_int(0));
    fl_value_set_string_take(val, "stdout", fl_value_new_string(""));
    fl_value_set_string_take(val, "stderr", fl_value_new_string(""));
    g_autoptr(FlValue) event = fl_value_new_map();
    fl_value_set_string_take(event, "id", fl_value_new_string(id.c_str()));
    fl_value_set_string_take(event, "type", fl_value_new_string("done"));
    fl_value_set_string_take(event, "status", fl_value_new_string("granted"));
    fl_value_set_string_take(event, "value", fl_value_ref(val));
    EmitProcessEvent(event);
    return;
  }

  auto session = std::make_shared<ProcessSession>();
  session->id = id;
  session->proc = proc;
  session->cancellable = g_cancellable_new();
  session->is_pkexec = is_pkexec;

  GInputStream* stdout_pipe = g_subprocess_get_stdout_pipe(proc);
  GInputStream* stderr_pipe = g_subprocess_get_stderr_pipe(proc);
  if (stdout_pipe != nullptr) {
    session->stdout_stream = G_INPUT_STREAM(g_object_ref(stdout_pipe));
  } else {
    session->stdout_done = true;
  }
  if (stderr_pipe != nullptr) {
    session->stderr_stream = G_INPUT_STREAM(g_object_ref(stderr_pipe));
  } else {
    session->stderr_done = true;
  }

  g_active_sessions.emplace(id, session);

  if (session->stdout_stream != nullptr) {
    g_input_stream_read_async(session->stdout_stream, session->out_chunk,
                              kReadChunkSize, G_PRIORITY_DEFAULT,
                              session->cancellable, on_stream_read,
                              new StreamCallbackCtx{session, false});
  }
  if (session->stderr_stream != nullptr) {
    g_input_stream_read_async(session->stderr_stream, session->err_chunk,
                              kReadChunkSize, G_PRIORITY_DEFAULT,
                              session->cancellable, on_stream_read,
                              new StreamCallbackCtx{session, true});
  }
  g_subprocess_wait_async(session->proc, session->cancellable,
                          on_process_wait_done, new WaitCallbackCtx{session});
}

void HandleStartCommand(FlMethodCall* method_call, FlValue* args) {
  const gchar* executable = nullptr;
  const gchar* working_dir = nullptr;
  gboolean detached = FALSE;
  FlValue* cmd_args = nullptr;
  if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
    FlValue* v = nullptr;
    if ((v = fl_value_lookup_string(args, "executable")) != nullptr &&
        fl_value_get_type(v) == FL_VALUE_TYPE_STRING) {
      executable = fl_value_get_string(v);
    }
    if ((v = fl_value_lookup_string(args, "arguments")) != nullptr &&
        fl_value_get_type(v) == FL_VALUE_TYPE_LIST) {
      cmd_args = v;
    }
    if ((v = fl_value_lookup_string(args, "workingDirectory")) != nullptr &&
        fl_value_get_type(v) == FL_VALUE_TYPE_STRING) {
      working_dir = fl_value_get_string(v);
    }
    if ((v = fl_value_lookup_string(args, "detached")) != nullptr &&
        fl_value_get_type(v) == FL_VALUE_TYPE_BOOL) {
      detached = fl_value_get_bool(v);
    }
  }
  if (executable == nullptr || executable[0] == '\0') {
    g_autoptr(FlValue) reply =
        BuildPortalResult("error", nullptr, "Missing executable argument.");
    fl_method_call_respond_success(method_call, reply, nullptr);
    return;
  }
  for (const gchar* p = executable; *p != '\0'; ++p) {
    const unsigned char ch = static_cast<unsigned char>(*p);
    if (ch < 0x20 || ch == 0x7f) {
      g_autoptr(FlValue) reply = BuildPortalResult(
          "error", nullptr, "Executable contains invalid control characters.");
      fl_method_call_respond_success(method_call, reply, nullptr);
      return;
    }
  }
  std::vector<std::string> argv;
  argv.emplace_back(executable);
  if (cmd_args != nullptr) {
    const size_t count = fl_value_get_length(cmd_args);
    for (size_t i = 0; i < count; ++i) {
      FlValue* item = fl_value_get_list_value(cmd_args, i);
      if (item != nullptr && fl_value_get_type(item) == FL_VALUE_TYPE_STRING) {
        argv.emplace_back(fl_value_get_string(item));
      }
    }
  }
  StartStreamingProcess(method_call, argv, working_dir, detached != FALSE,
                        false);
}

void HandleCancelProcess(FlMethodCall* method_call, FlValue* args) {
  const gchar* id = nullptr;
  if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
    FlValue* v = fl_value_lookup_string(args, "id");
    if (v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_STRING) {
      id = fl_value_get_string(v);
    }
  }
  gboolean cancelled = FALSE;
  if (id != nullptr && id[0] != '\0') {
    auto it = g_active_sessions.find(std::string(id));
    if (it != g_active_sessions.end() && it->second && !it->second->finished) {
      auto s = it->second;
      s->cancelled_by_user = true;
      if (s->proc != nullptr) {
        g_subprocess_send_signal(s->proc, SIGTERM);
        cancelled = TRUE;
      }
    }
  }
  g_autoptr(FlValue) reply = fl_value_new_bool(cancelled);
  fl_method_call_respond_success(method_call, reply, nullptr);
}

void ShutdownProcessRunner() {
  g_runner_alive = false;
  auto sessions = g_active_sessions;
  g_active_sessions.clear();
  for (auto& kv : sessions) {
    if (kv.second) {
      kv.second->finished = true;
      if (kv.second->cancellable != nullptr) {
        g_cancellable_cancel(kv.second->cancellable);
      }
    }
  }
}

}  // namespace libadwaitter
