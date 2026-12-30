#ifndef LIBADWAITTER_PROCESS_PROCESS_RUNNER_H_
#define LIBADWAITTER_PROCESS_PROCESS_RUNNER_H_

#include <windows.h>

#include <cstdint>
#include <functional>
#include <string>
#include <vector>

namespace libadwaitter {

struct ProcessRunResult {
  bool ok = false;
  bool process_started = false;
  int exit_code = -1;
  std::string stdout_utf8;
  std::string stderr_utf8;
  std::string error_message;
};

using ProcessChunkCallback =
    std::function<void(bool is_stderr, const std::vector<uint8_t>& chunk)>;
using ProcessStartedCallback = std::function<void(HANDLE process_handle)>;

/// Returns whether [exe] refers to a Windows batch script (`.bat`/`.cmd`).
bool IsWindowsBatchExecutable(const std::wstring& exe);

/// Returns whether [path] is an absolute drive-letter or UNC path.
bool IsWindowsAbsolutePath(const std::wstring& path);

/// Returns whether [text] contains ASCII control characters (`< 0x20` or `0x7f`).
bool HasWindowsControlChars(const std::string& text);

/// Quotes a single Win32 argument according to `CommandLineToArgvW` rules.
std::wstring QuoteWindowsArg(const std::wstring& arg);

/// Builds a full Win32 command line from UTF-16 [executable] and [arguments].
std::wstring BuildWindowsCommandLine(
    const std::wstring& executable,
    const std::vector<std::wstring>& arguments);

/// Converts raw console bytes (UTF-8, OEM, or ANSI) into UTF-8 text.
std::string DecodeConsoleOutputToUtf8(const std::string& raw);

/// Executes [executable] with [arguments] using `CreateProcessW`, invoking
/// [on_chunk] with raw stdout/stderr bytes as they arrive when provided.
ProcessRunResult RunProcessStreaming(const std::string& executable,
                                     const std::vector<std::string>& arguments,
                                     const std::string& working_directory,
                                     bool detached,
                                     const ProcessStartedCallback& on_started,
                                     const ProcessChunkCallback& on_chunk);

/// Executes [executable] with [arguments] using `CreateProcessW`.
///
/// When [detached] is `true`, launches without waiting or hiding windows so
/// desktop/GUI targets appear normally. Otherwise captures stdout and stderr
/// concurrently with `CREATE_NO_WINDOW` and waits for completion.
ProcessRunResult RunProcessSync(const std::string& executable,
                                const std::vector<std::string>& arguments,
                                const std::string& working_directory,
                                bool detached);

}  // namespace libadwaitter

#endif  // LIBADWAITTER_PROCESS_PROCESS_RUNNER_H_
