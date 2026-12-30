import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/services.dart';

/// Configurable shell / environment profile for [AdwPty].
@immutable
class AdwShellProfile {
  final String id;
  final String label;
  final String executable;
  final List<String> arguments;
  final String? workingDirectory;
  final Map<String, String>? environment;
  final bool isWsl;

  const AdwShellProfile({
    required this.id,
    required this.label,
    required this.executable,
    this.arguments = const <String>[],
    this.workingDirectory,
    this.environment,
    this.isWsl = false,
  });
}

/// Cross-platform pseudo-terminal (PTY) session handle.
///
/// Uses native `forkpty` on Linux and ConPTY (`CreatePseudoConsole`) on Windows
/// via `com.carrster.libadwaitter/pty`, and falls back to `dart:io`
/// [Process.start] on Android/macOS.
class AdwPty {
  static const MethodChannel _channel =
      MethodChannel('com.carrster.libadwaitter/pty');
  static final Map<int, AdwPty> _sessions = <int, AdwPty>{};
  static final Map<int, List<String>> _pendingData = <int, List<String>>{};
  static final Map<int, int> _pendingExit = <int, int>{};
  static final Map<int, DateTime> _pendingTimestamps = <int, DateTime>{};
  static const int _maxPendingChunksPerSession = 256;
  static const Duration _pendingTtl = Duration(seconds: 30);
  static bool _handlerRegistered = false;

  final int? _sessionId;
  final Process? _process;
  final StreamController<String> _outputController = StreamController<String>();
  final Completer<int> _exitCompleter = Completer<int>();
  bool _closed = false;

  AdwPty._native(this._sessionId) : _process = null;

  AdwPty._process(this._process) : _sessionId = null;

  /// Whether native PTY/shell execution is supported on the current platform.
  static bool get isSupported => true;

  /// Default shell executable on the current platform.
  static String get defaultShell {
    if (Platform.isWindows) return 'powershell.exe';
    if (Platform.isAndroid) return '/system/bin/sh';
    return Platform.environment['SHELL'] ?? '/bin/bash';
  }

  /// Default working directory on the current platform.
  static String get defaultWorkingDirectory {
    if (Platform.isWindows) {
      return Platform.environment['USERPROFILE'] ?? Directory.current.path;
    }
    if (Platform.isAndroid) {
      return '/storage/emulated/0';
    }
    return Platform.environment['HOME'] ?? Directory.current.path;
  }

  /// Available shell executables detected on the current platform.
  static List<String> availableShells() {
    if (Platform.isWindows) {
      return const <String>['powershell.exe', 'cmd.exe', 'pwsh.exe'];
    }
    if (Platform.isAndroid) {
      return const <String>['/system/bin/sh'];
    }
    final candidates = <String>[
      if (Platform.environment['SHELL'] != null) Platform.environment['SHELL']!,
      '/bin/bash',
      '/bin/zsh',
      '/usr/bin/fish',
      '/bin/sh',
    ];
    final seen = <String>{};
    final result = <String>[];
    for (final path in candidates) {
      if (seen.add(path) && File(path).existsSync()) {
        result.add(path);
      }
    }
    return result.isEmpty ? <String>[defaultShell] : result;
  }

  /// Detects installed Windows Subsystem for Linux (WSL) distributions.
  ///
  /// Returns an empty list on non-Windows platforms or if WSL is not installed.
  static Future<List<String>> detectWslDistros() async {
    if (!Platform.isWindows) return const <String>[];
    try {
      final result = await Process.run(
        'wsl.exe',
        const <String>['--list', '--quiet'],
        stdoutEncoding: null,
      );
      if (result.exitCode != 0) return const <String>[];
      final rawBytes = result.stdout as List<int>? ?? const <int>[];
      return _decodeWslOutputLines(rawBytes);
    } catch (_) {
      return const <String>[];
    }
  }

  static List<String> _decodeWslOutputLines(List<int> bytes) {
    if (bytes.isEmpty) return const <String>[];
    final hasBom = bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE;
    final looksUtf16 = hasBom || bytes.contains(0);
    final String text;
    if (looksUtf16) {
      final offset = hasBom ? 2 : 0;
      final evenLen = (bytes.length - offset) & ~1;
      final data = ByteData.sublistView(
        Uint8List.fromList(bytes),
        offset,
        offset + evenLen,
      );
      final units = List<int>.generate(
        evenLen ~/ 2,
        (i) => data.getUint16(i * 2, Endian.little),
        growable: false,
      );
      text = String.fromCharCodes(units);
    } else {
      text = utf8.decode(bytes, allowMalformed: true);
    }
    return text
        .replaceAll('\uFEFF', '')
        .replaceAll('\u0000', '')
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
  }

  /// Whether WSL is available on the current system.
  static Future<bool> isWslAvailable() async =>
      (await detectWslDistros()).isNotEmpty;

  /// Available shell & environment profiles (including WSL distros on Windows).
  static Future<List<AdwShellProfile>> availableEnvironments() async {
    if (Platform.isWindows) {
      final profiles = <AdwShellProfile>[
        const AdwShellProfile(
          id: 'powershell',
          label: 'PowerShell',
          executable: 'powershell.exe',
        ),
        const AdwShellProfile(
          id: 'cmd',
          label: 'Command Prompt (cmd)',
          executable: 'cmd.exe',
        ),
      ];
      final distros = await detectWslDistros();
      for (final distro in distros) {
        profiles.add(
          AdwShellProfile(
            id: 'wsl:$distro',
            label: 'WSL: $distro',
            executable: 'wsl.exe',
            arguments: <String>['-d', distro],
            isWsl: true,
          ),
        );
      }
      return profiles;
    }
    if (Platform.isAndroid) {
      return const <AdwShellProfile>[
        AdwShellProfile(
          id: 'android-sh',
          label: 'System Shell (/system/bin/sh)',
          executable: '/system/bin/sh',
        ),
      ];
    }
    return availableShells()
        .map(
          (path) => AdwShellProfile(
            id: path,
            label: path,
            executable: path,
          ),
        )
        .toList(growable: false);
  }

  /// Starts a session from a configured [AdwShellProfile].
  static Future<AdwPty?> startProfile(
    AdwShellProfile profile, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool includeParentEnvironment = true,
    int cols = 80,
    int rows = 24,
  }) {
    final mergedEnv = <String, String>{
      if (profile.environment != null) ...profile.environment!,
      if (environment != null) ...environment,
    };
    return start(
      executable: profile.executable,
      arguments: profile.arguments,
      workingDirectory: workingDirectory ?? profile.workingDirectory,
      environment: mergedEnv.isEmpty ? null : mergedEnv,
      includeParentEnvironment: includeParentEnvironment,
      cols: cols,
      rows: rows,
    );
  }

  /// Starts a WSL session on Windows (optionally targeting [distro]).
  static Future<AdwPty?> startWsl({
    String? distro,
    String? workingDirectory,
    Map<String, String>? environment,
    int cols = 80,
    int rows = 24,
  }) {
    return start(
      executable: 'wsl.exe',
      arguments: distro != null && distro.isNotEmpty
          ? <String>['-d', distro]
          : const <String>[],
      workingDirectory: workingDirectory,
      environment: environment,
      cols: cols,
      rows: rows,
    );
  }

  /// Whether this session is backed by a native OS PTY (`forkpty` / `ConPTY`).
  bool get isNativePty => _sessionId != null;

  /// Stream of UTF-8 terminal output chunks.
  Stream<String> get output => _outputController.stream;

  /// Completes with the shell exit code when the session terminates.
  Future<int> get exitCode => _exitCompleter.future;

  static void _pruneStalePending() {
    if (_pendingTimestamps.isEmpty) return;
    final cutoff = DateTime.now().subtract(_pendingTtl);
    final staleIds = <int>[
      for (final entry in _pendingTimestamps.entries)
        if (entry.value.isBefore(cutoff)) entry.key,
    ];
    for (final id in staleIds) {
      _pendingTimestamps.remove(id);
      _pendingData.remove(id);
      _pendingExit.remove(id);
    }
  }

  static void _ensureHandler() {
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      final args = call.arguments as Map<dynamic, dynamic>?;
      if (args == null) return;
      final id = args['sessionId'] as int?;
      if (id == null) return;
      final session = _sessions[id];
      if (session == null) {
        _pruneStalePending();
        _pendingTimestamps[id] = DateTime.now();
        if (call.method == 'onData') {
          final data = args['data'] as String?;
          if (data != null) {
            final queue = _pendingData[id] ??= <String>[];
            if (queue.length < _maxPendingChunksPerSession) {
              queue.add(data);
            }
          }
        } else if (call.method == 'onExit') {
          final code = (args['exitCode'] as int?) ?? 0;
          _pendingExit[id] = code;
        }
        return;
      }

      if (call.method == 'onData') {
        final data = args['data'] as String?;
        if (data != null && !session._closed) {
          session._outputController.add(data);
        }
      } else if (call.method == 'onExit') {
        final code = (args['exitCode'] as int?) ?? 0;
        _sessions.remove(id);
        session._finish(code);
      }
    });
  }

  /// Starts a new shell/PTY session.
  static Future<AdwPty?> start({
    String? executable,
    List<String> arguments = const [],
    String? workingDirectory,
    Map<String, String>? environment,
    bool includeParentEnvironment = true,
    int cols = 80,
    int rows = 24,
  }) async {
    final String effectiveCwd = workingDirectory ?? defaultWorkingDirectory;
    if ((executable != null && executable.contains('\u0000')) ||
        effectiveCwd.contains('\u0000') ||
        arguments.any((arg) => arg.contains('\u0000'))) {
      return null;
    }
    if (environment != null) {
      for (final entry in environment.entries) {
        if (entry.key.isEmpty ||
            entry.key.contains('=') ||
            entry.key.contains('\u0000') ||
            entry.value.contains('\u0000')) {
          return null;
        }
      }
    }
    if (Platform.isLinux || Platform.isWindows) {
      _ensureHandler();
      try {
        final int? sessionId = await _channel.invokeMethod<int>(
          'start',
          <String, dynamic>{
            'executable': executable,
            'arguments': arguments,
            'workingDirectory': effectiveCwd,
            'environment': environment,
            'includeParentEnvironment': includeParentEnvironment,
            'cols': cols,
            'rows': rows,
          },
        );
        if (sessionId != null) {
          final pty = AdwPty._native(sessionId);
          _sessions[sessionId] = pty;
          _pendingTimestamps.remove(sessionId);
          final buffered = _pendingData.remove(sessionId);
          if (buffered != null) {
            for (final chunk in buffered) {
              pty._outputController.add(chunk);
            }
          }
          final earlyExit = _pendingExit.remove(sessionId);
          if (earlyExit != null) {
            _sessions.remove(sessionId);
            pty._finish(earlyExit);
          }
          return pty;
        }
      } on MissingPluginException {
        _pruneStalePending();
        // Fall through to dart:io Process fallback in unit tests.
      } on PlatformException {
        _pruneStalePending();
        // Fall through to dart:io Process fallback if native PTY is blocked.
      }
    }

    final String shell = executable ?? defaultShell;
    final proc = await Process.start(
      shell,
      arguments,
      workingDirectory: effectiveCwd.isEmpty ? null : effectiveCwd,
      environment: environment,
      includeParentEnvironment: includeParentEnvironment,
    );
    final pty = AdwPty._process(proc);
    String normalizeChunk(
      String chunk,
      bool Function() getPrevCr,
      void Function(bool) setPrevCr,
    ) {
      if (chunk.isEmpty) return chunk;
      final buf = StringBuffer();
      var prevCr = getPrevCr();
      for (var i = 0; i < chunk.length; i++) {
        final unit = chunk.codeUnitAt(i);
        if (unit == 0x0A) {
          // '\n': only emit '\r\n' if not already preceded by '\r'.
          if (prevCr) {
            buf.write('\n');
          } else {
            buf.write('\r\n');
          }
          prevCr = false;
        } else {
          buf.writeCharCode(unit);
          prevCr = unit == 0x0D;
        }
      }
      setPrevCr(prevCr);
      return buf.toString();
    }

    var stdoutPrevCr = false;
    var stderrPrevCr = false;
    proc.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen((chunk) {
      if (!pty._closed) {
        pty._outputController.add(
          normalizeChunk(
            chunk,
            () => stdoutPrevCr,
            (v) => stdoutPrevCr = v,
          ),
        );
      }
    });
    proc.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen((chunk) {
      if (!pty._closed) {
        pty._outputController.add(
          normalizeChunk(
            chunk,
            () => stderrPrevCr,
            (v) => stderrPrevCr = v,
          ),
        );
      }
    });
    proc.exitCode.then(pty._finish);
    return pty;
  }

  /// Writes UTF-8 [data] to the PTY input.
  Future<void> write(String data) async {
    if (_closed || data.isEmpty) return;
    if (_sessionId != null) {
      try {
        await _channel.invokeMethod<void>(
          'write',
          <String, dynamic>{'sessionId': _sessionId, 'data': data},
        );
      } on MissingPluginException {
        // Channel unavailable during shutdown or test teardown.
      } on PlatformException {
        // Session may have exited concurrently on native side.
      }
    } else if (_process != null) {
      try {
        _process!.stdin.write(data);
      } on SocketException {
        // Child process closed stdin.
      } on FileSystemException {
        // Child process closed stdin.
      } on StateError {
        // StreamSink already closed.
      }
    }
  }

  /// Resizes the PTY window to [cols] × [rows].
  Future<void> resize(int cols, int rows) async {
    if (_closed) return;
    if (_sessionId != null) {
      try {
        await _channel.invokeMethod<void>(
          'resize',
          <String, dynamic>{
            'sessionId': _sessionId,
            'cols': cols,
            'rows': rows,
          },
        );
      } on MissingPluginException {
        // Channel unavailable during shutdown or test teardown.
      } on PlatformException {
        // Session may have exited concurrently on native side.
      }
    }
  }

  /// Terminates the PTY session.
  Future<void> kill() async {
    if (_closed) return;
    if (_sessionId != null) {
      _sessions.remove(_sessionId);
      try {
        await _channel.invokeMethod<void>(
          'kill',
          <String, dynamic>{'sessionId': _sessionId},
        );
      } catch (_) {}
      _finish(0);
    } else if (_process != null) {
      _process!.kill();
      _finish(0);
    }
  }

  void _finish(int code) {
    if (_closed) return;
    _closed = true;
    if (!_exitCompleter.isCompleted) {
      _exitCompleter.complete(code);
    }
    _outputController.close();
  }
}
