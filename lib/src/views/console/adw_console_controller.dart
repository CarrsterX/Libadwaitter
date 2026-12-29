import 'dart:async';

import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        ValueNotifier,
        ChangeNotifier,
        defaultTargetPlatform,
        kIsWeb;
import 'package:flutter/services.dart';

import '../../adw_portal.dart';
import '../../adw_pty.dart';
import 'adw_console_config.dart';

/// Function signature for loading available shell profiles.
typedef AdwConsoleProfileLoader = Future<List<AdwShellProfile>> Function();

/// Function signature for starting a PTY session.
typedef AdwConsolePtyStarter = Future<AdwPty?> Function(
  AdwShellProfile? profile, {
  required int cols,
  required int rows,
});

/// Controller for [AdwConsoleView] managing PTY lifecycle, zoom, profiles,
/// and emulated fallback execution.
class AdwConsoleController extends ChangeNotifier {
  final AdwConsoleConfig config;
  final AdwTerminalController terminalController;
  final bool _ownsTerminalController;
  final ValueNotifier<int> zoomNotifier;
  final bool _ownsZoomNotifier;
  final AdwConsoleProfileLoader? _profileLoader;
  final AdwConsolePtyStarter? _ptyStarter;

  AdwPty? _pty;
  StreamSubscription<String>? _outputSub;
  final StringBuffer _lineBuffer = StringBuffer();

  bool _disposed = false;
  bool _exited = false;
  bool _isEmulated = false;
  bool _hasStarted = false;
  int _sessionGeneration = 0;
  AdwShellProfile? _selectedProfile;
  List<AdwShellProfile> _availableProfiles = const <AdwShellProfile>[];
  final void Function(int?)? _previousOnCommandFinished;
  late final void Function(int?) _installedOnCommandFinished;

  AdwConsoleController({
    AdwTerminalController? terminalController,
    this.config = const AdwConsoleConfig(),
    ValueNotifier<int>? zoomNotifier,
    AdwShellProfile? initialProfile,
    AdwConsoleProfileLoader? profileLoader,
    AdwConsolePtyStarter? ptyStarter,
  })  : _ownsTerminalController = terminalController == null,
        terminalController = terminalController ?? AdwTerminalController(),
        _ownsZoomNotifier = zoomNotifier == null,
        zoomNotifier = zoomNotifier ??
            ValueNotifier<int>(
              config.initialZoomPercent.clamp(
                config.minZoomPercent,
                config.maxZoomPercent,
              ),
            ),
        _selectedProfile = initialProfile,
        _profileLoader = profileLoader,
        _ptyStarter = ptyStarter,
        _previousOnCommandFinished = terminalController?.onCommandFinished {
    _installedOnCommandFinished = (int? exitCode) {
      _previousOnCommandFinished?.call(exitCode);
      if (_disposed) return;
      final pty = _pty;
      if (pty != null && !pty.isNativePty) {
        if (this.terminalController.cursorCol > 0) {
          this.terminalController.write('\r\n');
        }
        writePrompt('sh');
      }
    };
    this.terminalController.onCommandFinished = _installedOnCommandFinished;
  }

  /// Current zoom percentage.
  int get zoomPercent => zoomNotifier.value;

  /// Effective terminal font size in logical pixels.
  double get effectiveFontSize => config.baseFontSize * zoomPercent / 100.0;

  /// Whether the active shell process has exited.
  bool get isExited => _exited;

  /// Whether the console is currently running in emulated mode.
  bool get isEmulated => _isEmulated;

  /// Whether the active session is backed by a native OS PTY.
  bool get isNativePty => _pty?.isNativePty ?? false;

  /// Whether a session has been started.
  bool get hasStarted => _hasStarted;

  /// Whether a native or pipe PTY session is currently active.
  bool get isRunning => _pty != null && !_exited;

  /// Currently selected shell profile.
  AdwShellProfile? get selectedProfile => _selectedProfile;

  /// Cached list of available shell profiles.
  List<AdwShellProfile> get availableProfiles => _availableProfiles;

  /// Current terminal title.
  String get title => terminalController.title;

  /// Human-readable subtitle reflecting session state and copy shortcut.
  String get subtitle {
    final copyShortcut = switch (defaultTargetPlatform) {
      TargetPlatform.windows => 'Ctrl+C',
      TargetPlatform.macOS => 'Cmd+C',
      _ => 'Ctrl+Shift+C',
    };
    if (_exited) return 'Session ended';
    if (_isEmulated) return 'Emulated ($copyShortcut)';
    final label = _selectedProfile?.label ?? AdwPty.defaultShell;
    return '$label ($copyShortcut)';
  }

  /// Starts or restarts a shell session.
  Future<void> startSession({
    AdwShellProfile? profile,
    bool? emulated,
  }) async {
    if (_disposed) return;
    final gen = ++_sessionGeneration;
    _hasStarted = true;
    final oldSub = _outputSub;
    _outputSub = null;
    final oldPty = _pty;
    _pty = null;
    if (oldSub != null) {
      unawaited(oldSub.cancel());
    }
    if (oldPty != null) {
      await oldPty.kill();
    }
    _lineBuffer.clear();
    if (_disposed || gen != _sessionGeneration) return;

    if (profile != null) {
      _selectedProfile = profile;
    }

    final useEmulated = emulated ??
        (config.forceEmulated ||
            ((kIsWeb || !AdwPty.isSupported) && config.useEmulatedFallback));

    _exited = false;
    _isEmulated = useEmulated;
    notifyListeners();

    if (useEmulated) {
      terminalController.writeln(
        '\x1b[1;34mAdwaitter Console\x1b[0m '
        '(${kIsWeb ? 'Web Emulated' : 'Emulated'})',
      );
      terminalController.writeln(
        'Type \x1b[32mhelp\x1b[0m, \x1b[32mcolors\x1b[0m, '
        '\x1b[32mls\x1b[0m, \x1b[32muname\x1b[0m, or \x1b[32mclear\x1b[0m.',
      );
      writePrompt();
      return;
    }

    try {
      AdwShellProfile? activeProfile = _selectedProfile;
      if (activeProfile == null) {
        final profiles = await refreshProfiles();
        if (_disposed || gen != _sessionGeneration) return;
        if (profiles.isNotEmpty) {
          activeProfile = profiles.firstWhere(
            (p) => p.executable == AdwPty.defaultShell,
            orElse: () => profiles.first,
          );
          _selectedProfile = activeProfile;
          notifyListeners();
        }
      }

      final shellLabel = activeProfile?.label ?? AdwPty.defaultShell;
      final pty = await _startPty(activeProfile);
      if (_disposed || gen != _sessionGeneration) {
        await pty?.kill();
        return;
      }
      if (pty == null) {
        terminalController.writeln(
          '\x1b[31mFailed to start shell session.\x1b[0m',
        );
        _exited = true;
        notifyListeners();
        return;
      }

      _pty = pty;
      if (!pty.isNativePty) {
        terminalController
            .writeln('\x1b[1;34mSystem Shell\x1b[0m ($shellLabel)');
        writePrompt('sh');
      }

      _outputSub = pty.output.listen((chunk) {
        if (!_disposed && gen == _sessionGeneration) {
          terminalController.write(chunk);
        }
      });

      unawaited(pty.resize(terminalController.cols, terminalController.rows));
      unawaited(pty.exitCode.then((code) {
        if (_disposed || _pty != pty || gen != _sessionGeneration) return;
        terminalController.writeln(
          '\r\n\x1b[2m[Process exited with code $code]\x1b[0m',
        );
        _exited = true;
        notifyListeners();
      }));
      notifyListeners();
    } catch (e) {
      if (_disposed || gen != _sessionGeneration) return;
      terminalController.writeln('\x1b[31mShell error: $e\x1b[0m');
      _exited = true;
      notifyListeners();
    }
  }

  Future<AdwPty?> _startPty(AdwShellProfile? profile) {
    final starter = _ptyStarter;
    if (starter != null) {
      return starter(
        profile,
        cols: terminalController.cols,
        rows: terminalController.rows,
      );
    }
    if (profile != null) {
      return AdwPty.startProfile(
        profile,
        cols: terminalController.cols,
        rows: terminalController.rows,
      );
    }
    return AdwPty.start(
      executable: AdwPty.defaultShell,
      cols: terminalController.cols,
      rows: terminalController.rows,
    );
  }

  /// Restarts the current session.
  Future<void> restartSession() => startSession(emulated: _isEmulated);

  /// Refreshes and returns available shell profiles.
  Future<List<AdwShellProfile>> refreshProfiles() async {
    final loader = _profileLoader ?? AdwPty.availableEnvironments;
    final profiles = await loader();
    if (!_disposed) {
      _availableProfiles = List<AdwShellProfile>.unmodifiable(profiles);
      notifyListeners();
    }
    return profiles;
  }

  /// Switches to [profile], clears the terminal, and starts a new session.
  Future<void> selectProfile(AdwShellProfile profile) async {
    _selectedProfile = profile;
    terminalController.clear();
    await startSession(profile: profile, emulated: false);
  }

  /// Switches to emulated shell mode, clears the terminal, and starts.
  Future<void> switchToEmulated() async {
    terminalController.clear();
    await startSession(emulated: true);
  }

  /// Sets zoom percentage clamped to [AdwConsoleConfig.minZoomPercent]..[AdwConsoleConfig.maxZoomPercent].
  void setZoomPercent(int value) {
    final clamped = value.clamp(config.minZoomPercent, config.maxZoomPercent);
    if (zoomNotifier.value == clamped) return;
    zoomNotifier.value = clamped;
  }

  /// Increases zoom by [AdwConsoleConfig.zoomStepPercent].
  void zoomIn() => setZoomPercent(zoomPercent + config.zoomStepPercent);

  /// Decreases zoom by [AdwConsoleConfig.zoomStepPercent].
  void zoomOut() => setZoomPercent(zoomPercent - config.zoomStepPercent);

  /// Resets zoom to 100%.
  void resetZoom() => setZoomPercent(100);

  /// Sends user keyboard/paste input to the active PTY or emulated shell.
  void sendInput(String data) {
    if (_disposed || _exited) return;
    final pty = _pty;
    if (pty != null && pty.isNativePty) {
      pty.write(data);
      return;
    }

    // Interactive line editing for pipe shells and emulated mode.
    for (int i = 0; i < data.length; i++) {
      final ch = data[i];
      if (ch == '\r' || ch == '\n') {
        if (ch == '\r' && i + 1 < data.length && data[i + 1] == '\n') {
          i++;
        }
        terminalController.write('\r\n');
        final cmd = _lineBuffer.toString().trim();
        _lineBuffer.clear();
        if (pty != null) {
          if (cmd == 'clear') {
            terminalController.clear();
            writePrompt('sh');
          } else if (cmd.isNotEmpty) {
            pty.write('$cmd; printf "\\033]133;D;\$?\\007"\n');
          } else {
            writePrompt('sh');
          }
        } else {
          _runEmulatedCommand(cmd);
          writePrompt();
        }
      } else if (ch == '\x7f' || ch == '\b') {
        if (_lineBuffer.isNotEmpty) {
          final current = _lineBuffer.toString();
          _lineBuffer
            ..clear()
            ..write(current.substring(0, current.length - 1));
          terminalController.write('\b \b');
        }
      } else if (ch == '\x03') {
        _lineBuffer.clear();
        terminalController.write('^C\r\n');
        writePrompt(pty != null ? 'sh' : null);
      } else {
        _lineBuffer.write(ch);
        terminalController.write(ch);
      }
    }
  }

  void _runEmulatedCommand(String cmd) {
    if (cmd.isEmpty) return;
    if (config.emulatedCommandHandler?.call(cmd, this) == true) {
      return;
    }
    switch (cmd) {
      case 'help':
        terminalController.writeln(
          'Available commands: help, ls, uname, colors, date, clear',
        );
      case 'ls':
        terminalController.writeln(
          '\x1b[1;34mDocuments\x1b[0m  \x1b[1;34mDownloads\x1b[0m  '
          '\x1b[1;32mrun.sh\x1b[0m  README.md',
        );
      case 'uname':
        terminalController.writeln('AdwaitterOS 1.0.0 (Emulated)');
      case 'date':
        terminalController.writeln(DateTime.now().toIso8601String());
      case 'clear':
        terminalController.clear();
      case 'colors':
        for (int i = 0; i < 8; i++) {
          terminalController.write('\x1b[${40 + i}m   \x1b[0m');
        }
        terminalController.writeln();
      default:
        terminalController.writeln('sh: $cmd: command not found');
    }
  }

  /// Writes a shell prompt to the terminal buffer.
  void writePrompt([String? label]) {
    final prefix = label ?? config.emulatedPromptPrefix;
    terminalController.write('\x1b[1;32m$prefix\x1b[0m:\x1b[1;34m~\x1b[0m\$ ');
  }

  /// Notifies the active PTY of a terminal grid resize.
  void resize(int cols, int rows) {
    _pty?.resize(cols, rows);
  }

  /// Clears the terminal buffer.
  void clear() {
    terminalController.clear();
  }

  /// Copies the current terminal selection to the system clipboard.
  /// Returns `true` if non-empty text was copied.
  Future<bool> copySelection() async {
    final text = terminalController.selectedText;
    if (text.isEmpty) return false;
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  }

  /// Pastes plain text from the system clipboard into the console.
  Future<void> pasteClipboard() async {
    if (_disposed) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (_disposed) return;
    final text = data?.text;
    if (text != null && text.isNotEmpty) {
      sendInput(text);
    }
  }

  /// Opens the current working directory in the OS file manager via [AdwPortal].
  /// Returns `false` on Web or when no directory is available.
  Future<bool> openCurrentDirectoryInFileManager() async {
    if (_disposed || kIsWeb) return false;
    final dir =
        terminalController.currentDirectory ?? AdwPty.defaultWorkingDirectory;
    if (dir.isEmpty) return false;
    final uri = Uri.directory(
      dir,
      windows: defaultTargetPlatform == TargetPlatform.windows,
    );
    final res = await AdwPortal.openUri(uri.toString());
    return res.isGranted;
  }

  @override
  void dispose() {
    _disposed = true;
    _sessionGeneration++;
    _outputSub?.cancel();
    _outputSub = null;
    _pty?.kill();
    _pty = null;
    if (_ownsTerminalController) {
      terminalController.dispose();
    } else if (identical(
      terminalController.onCommandFinished,
      _installedOnCommandFinished,
    )) {
      terminalController.onCommandFinished = _previousOnCommandFinished;
    }
    if (_ownsZoomNotifier) {
      zoomNotifier.dispose();
    }
    super.dispose();
  }
}
