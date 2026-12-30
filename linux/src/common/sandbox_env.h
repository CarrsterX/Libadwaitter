#ifndef LIBADWAITTER_COMMON_SANDBOX_ENV_H_
#define LIBADWAITTER_COMMON_SANDBOX_ENV_H_

#include <string>

namespace libadwaitter {

struct SandboxEnvInfo {
  bool is_flatpak = false;
  bool is_snap = false;
  bool is_wayland = false;
  std::string flatpak_id;
  std::string snap_name;
  std::string snap_confinement;

  bool IsStrictSnap() const {
    return is_snap && snap_confinement != "classic";
  }

  bool IsSandboxed() const {
    return is_flatpak || IsStrictSnap();
  }
};

/// Inspects the active Linux runtime/sandbox environment without invoking any
/// external shell or binary.
SandboxEnvInfo DetectSandboxEnv();

/// Resolves `pkexec` strictly from fixed system locations (`/usr/bin/pkexec`,
/// then `/bin/pkexec`), never from `$PATH`. Returns an empty string if absent.
std::string ResolveFixedPkexecPath();

/// Resolves `env` strictly from fixed system locations (`/usr/bin/env`, then
/// `/bin/env`), never from `$PATH`. Returns an empty string if absent.
std::string ResolveFixedEnvPath();

/// Checks whether Polkit elevation via `pkexec` is supported in the current
/// environment. On failure, sets [out_reason] to a human-readable message
/// suitable for `AdwPortalStatus.unsupported`.
bool CheckPolkitElevationSupport(std::string* out_pkexec_path,
                                 std::string* out_reason);

}  // namespace libadwaitter

#endif  // LIBADWAITTER_COMMON_SANDBOX_ENV_H_
