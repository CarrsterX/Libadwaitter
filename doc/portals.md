# Desktop Portals

Native XDG Desktop Portal and OS integration APIs exposed via `AdwPortal`.

All portal helpers degrade safely across platforms — returning
`AdwPortalStatus.unsupported` (or safe fallbacks on Web/Android) when a feature
is unavailable on the host OS or blocked by a sandbox.

## Capabilities

* **Notifications**: Send interactive desktop/mobile notifications with action
  buttons (`AdwPortal.sendNotification`, `AdwNotificationAction`,
  `AdwNotificationEvent`).
* **File & URI Operations**: Open files, save dialogs, pickers, and external
  URLs via XDG portals.
* **Sandbox & System Info**: Detect Flatpak, Snap (including
  `snapConfinement`), and Wayland environments (`AdwSandboxInfo`).
* **Commands & Elevation**: Execute unprivileged commands and elevated helper
  binaries on Linux (Polkit `pkexec`) and Windows (UAC `runas`) with live
  `stdout`/`stderr` streaming (`AdwProcessSession`) and cancellation.

## Process Execution & Privilege Elevation

### Streaming Output (`startCommand` / `startElevated`)

Use `AdwPortal.startCommand` or `AdwPortal.startElevated` when you want live
`stdout`/`stderr` output and cancellation support:

```dart
final started = await AdwPortal.startElevated(
  '/usr/libexec/my-app-helper',
  arguments: const ['--apply'],
);
if (!started.isGranted || started.value == null) {
  // e.g. AdwPortalStatus.unsupported in Flatpak / strict Snap / missing pkexec
  print('${started.status}: ${started.errorMessage}');
  return;
}

final session = started.value!;
final outSub = session.stdout.listen(stdout.write);
final errSub = session.stderr.listen(stderr.write);
final result = await session.done;
await outSub.cancel();
await errSub.cancel();

// Even on cancelled/denied, result.value preserves exitCode, stdout, and stderr
// whenever the process actually ran.
print('${result.status} exit=${result.value?.exitCode} sig=${result.value?.signal}');
```

`AdwPortal.runCommand` and `AdwPortal.runElevated` remain convenience wrappers
that collect `stdout`/`stderr` until `done`.

### Important: `requestAdminAuthorization` Does Not Elevate Your App

`AdwPortal.requestAdminAuthorization` **never** elevates the running
Flutter/Dart process and does **not** return a reusable credential for
`runElevated` or `startElevated`:

* **Linux (`org.freedesktop.PolicyKit1.Authority.CheckAuthorization`)**:
  Evaluates (and optionally prompts for) a Polkit action for the calling
  system D-Bus connection (`system-bus-name`). Unless the action uses
  `auth_admin_keep` for the exact same `actionId`, a subsequent `pkexec` call
  will prompt again.
* **Windows (UAC)**:
  `actionId` is ignored. An interactive check spawns a short-lived elevated
  `cmd.exe /c exit 0` probe to trigger UAC; a subsequent `runElevated` call
  will trigger another UAC prompt.

### Linux `pkexec` Hardening & Exit Code Ambiguity

* `pkexec` is resolved **only** from fixed system paths (`/usr/bin/pkexec`,
  then `/bin/pkexec`), never from `$PATH`.
* `startElevated` / `runElevated` require an **absolute** executable path on
  both Linux and Windows. On Windows, `.bat` and `.cmd` scripts are refused for
  elevated execution.
* Inside Flatpak, confined Snaps (`snapConfinement != 'classic'`), or when
  `pkexec` is missing at fixed system paths, `checkElevationSupport`,
  `startElevated`, and `runElevated` return `AdwPortalStatus.unsupported` with
  a clear `errorMessage`.
* `pkexec` exit codes `126` and `127` are inherently ambiguous: they may come
  from `pkexec` (dialog dismissed / authorization failed / executable missing)
  or from the target binary itself. `AdwPortalResult.value` therefore retains
  `AdwCommandResult` (`exitCode`, `signal`, `stdout`, `stderr`) alongside
  `errorMessage` whenever the process ran.

### Shell & Injection Safety

`startCommand`, `runCommand`, `startElevated`, and `runElevated` execute
binaries directly without invoking a shell (`GSubprocess` on Linux,
`CreateProcessW` / `ProcessStartInfo(UseShellExecute = false)` on Windows).
Arguments containing embedded NUL bytes (`\u0000`) and executables containing
ASCII control characters are rejected. Do **not** invoke `/bin/sh -c` or
`cmd.exe /c` with concatenated untrusted user input.

### Recommended Linux Pattern: Dedicated Helper + `.policy`

Never run a GUI application as `root`. Instead, install a small non-GUI helper
binary owned by `root` (for example `/usr/libexec/example-helper`) and pair it
with a Polkit policy file under `/usr/share/polkit-1/actions/`.

#### Minimal Helper (`helper.c`)

```c
#include <stdio.h>
#include <string.h>
#include <unistd.h>

int main(int argc, char** argv) {
  if (geteuid() != 0) {
    fprintf(stderr, "This helper must run as root.\n");
    return 1;
  }
  if (argc != 2 || strcmp(argv[1], "--write-status") != 0) {
    fprintf(stderr, "Usage: example-helper --write-status\n");
    return 2;
  }
  /* Validate inputs strictly and perform only the single privileged task. */
  puts("Privileged operation completed.");
  return 0;
}
```

#### Polkit Policy (`/usr/share/polkit-1/actions/org.example.myapp.helper.policy`)

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE policyconfig PUBLIC
 "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/PolicyKit/1/policyconfig.dtd">
<policyconfig>
  <vendor>Example App</vendor>
  <vendor_url>https://example.org</vendor_url>

  <action id="org.example.myapp.helper">
    <description>Apply system configuration</description>
    <message>Authentication is required to apply system configuration.</message>
    <defaults>
      <allow_any>auth_admin</allow_any>
      <allow_inactive>auth_admin</allow_inactive>
      <allow_active>auth_admin_keep</allow_active>
    </defaults>
    <annotate key="org.freedesktop.policykit.exec.path">/usr/libexec/example-helper</annotate>
  </action>
</policyconfig>
```

Keep `org.freedesktop.policykit.exec.allow_gui` unset (false) so the helper
remains strictly non-graphical and validates all arguments itself.
