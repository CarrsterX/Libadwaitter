#ifndef LIBADWAITTER_PROCESS_PROCESS_RUNNER_H_
#define LIBADWAITTER_PROCESS_PROCESS_RUNNER_H_

#include <string>
#include <vector>

namespace libadwaitter {

struct ProcessRunResult {
  bool ok = false;
  int exit_code = -1;
  std::string stdout_utf8;
  std::string stderr_utf8;
  std::string error_message;
};

/// Quotes a single Win32 argument according to `CommandLineToArgvW` rules.
std::wstring QuoteWindowsArg(const std::wstring& arg);

/// Builds a full Win32 command line from UTF-16 [executable] and [arguments].
std::wstring BuildWindowsCommandLine(
    const std::wstring& executable,
    const std::vector<std::wstring>& arguments);

/// Converts raw console bytes (UTF-8, OEM, or ANSI) into UTF-8 text.
std::string DecodeConsoleOutputToUtf8(const std::string& raw);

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
