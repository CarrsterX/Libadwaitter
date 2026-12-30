#include "common/sandbox_env.h"

#include <glib.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cstring>

namespace libadwaitter {

namespace {

std::string ReadSnapConfinement(const gchar* snap_dir) {
  if (snap_dir == nullptr || snap_dir[0] == '\0') {
    return std::string();
  }
  g_autofree gchar* yaml_path =
      g_build_filename(snap_dir, "meta", "snap.yaml", nullptr);
  if (yaml_path == nullptr || !g_file_test(yaml_path, G_FILE_TEST_IS_REGULAR)) {
    return std::string();
  }
  g_autofree gchar* contents = nullptr;
  gsize len = 0;
  if (!g_file_get_contents(yaml_path, &contents, &len, nullptr) ||
      contents == nullptr) {
    return std::string();
  }
  const gchar* p = contents;
  const gchar* end = contents + len;
  while (p < end) {
    const gchar* line_end =
        static_cast<const gchar*>(memchr(p, '\n', static_cast<size_t>(end - p)));
    if (line_end == nullptr) {
      line_end = end;
    }
    static constexpr const char kKey[] = "confinement:";
    static constexpr size_t kKeyLen = sizeof(kKey) - 1;
    const size_t line_len = static_cast<size_t>(line_end - p);
    if (line_len > kKeyLen && strncmp(p, kKey, kKeyLen) == 0) {
      const gchar* val = p + kKeyLen;
      while (val < line_end && (*val == ' ' || *val == '\t')) {
        ++val;
      }
      const gchar* val_end = line_end;
      while (val_end > val && (val_end[-1] == ' ' || val_end[-1] == '\t' ||
                               val_end[-1] == '\r')) {
        --val_end;
      }
      std::string out(val, static_cast<size_t>(val_end - val));
      if (out.size() >= 2 &&
          ((out.front() == '\'' && out.back() == '\'') ||
           (out.front() == '"' && out.back() == '"'))) {
        out = out.substr(1, out.size() - 2);
      }
      return out;
    }
    p = (line_end < end) ? (line_end + 1) : end;
  }
  return std::string();
}

std::string ResolveFixedBinary(const char* const* candidates, size_t count) {
  for (size_t i = 0; i < count; ++i) {
    const char* path = candidates[i];
    struct stat st {};
    if (::stat(path, &st) != 0) {
      continue;
    }
    if (!S_ISREG(st.st_mode)) {
      continue;
    }
    // Reject binaries writable by group or others as a basic hardening check.
    if ((st.st_mode & (S_IWGRP | S_IWOTH)) != 0) {
      continue;
    }
    if (::access(path, X_OK) == 0) {
      return std::string(path);
    }
  }
  return std::string();
}

}  // namespace

SandboxEnvInfo DetectSandboxEnv() {
  SandboxEnvInfo info;
  const gboolean has_flatpak_file =
      g_file_test("/.flatpak-info", G_FILE_TEST_EXISTS);
  const gchar* flatpak_id = g_getenv("FLATPAK_ID");
  const gchar* snap_dir = g_getenv("SNAP");
  const gchar* snap_name = g_getenv("SNAP_NAME");
  const gchar* wayland_display = g_getenv("WAYLAND_DISPLAY");

  info.is_flatpak =
      (has_flatpak_file != FALSE) || (flatpak_id != nullptr && flatpak_id[0] != '\0');
  info.is_snap = (snap_dir != nullptr && snap_dir[0] != '\0') ||
                 (snap_name != nullptr && snap_name[0] != '\0');
  info.is_wayland = (wayland_display != nullptr && wayland_display[0] != '\0');
  if (flatpak_id != nullptr && flatpak_id[0] != '\0') {
    info.flatpak_id = flatpak_id;
  }
  if (snap_name != nullptr && snap_name[0] != '\0') {
    info.snap_name = snap_name;
  }
  if (info.is_snap) {
    info.snap_confinement = ReadSnapConfinement(snap_dir);
  }
  return info;
}

std::string ResolveFixedPkexecPath() {
  static constexpr const char* kCandidates[] = {
      "/usr/bin/pkexec",
      "/bin/pkexec",
  };
  return ResolveFixedBinary(kCandidates, 2);
}

std::string ResolveFixedEnvPath() {
  static constexpr const char* kCandidates[] = {
      "/usr/bin/env",
      "/bin/env",
  };
  return ResolveFixedBinary(kCandidates, 2);
}

bool CheckPolkitElevationSupport(std::string* out_pkexec_path,
                                 std::string* out_reason) {
  const SandboxEnvInfo env = DetectSandboxEnv();
  if (env.is_flatpak) {
    if (out_reason != nullptr) {
      *out_reason =
          "Polkit elevation via pkexec is not supported inside a Flatpak "
          "sandbox.";
    }
    return false;
  }
  if (env.IsStrictSnap()) {
    if (out_reason != nullptr) {
      *out_reason =
          "Polkit elevation via pkexec is not supported inside a confined "
          "Snap package.";
    }
    return false;
  }
  const std::string pkexec_path = ResolveFixedPkexecPath();
  if (pkexec_path.empty()) {
    if (out_reason != nullptr) {
      *out_reason =
          "pkexec was not found at /usr/bin/pkexec or /bin/pkexec.";
    }
    return false;
  }
  if (out_pkexec_path != nullptr) {
    *out_pkexec_path = pkexec_path;
  }
  return true;
}

}  // namespace libadwaitter
