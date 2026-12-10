import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;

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
/// On Web this is a safe no-op stub where [isSupported] is `false`.
class AdwPty {
  AdwPty._();

  /// Whether native PTY/shell execution is supported on the current platform.
  static bool get isSupported => false;

  /// Default shell executable on the current platform.
  static String get defaultShell => '';

  /// Default working directory on the current platform.
  static String get defaultWorkingDirectory => '';

  /// Available shell executables detected on the current platform.
  static List<String> availableShells() => const <String>[];

  /// Detects installed Windows Subsystem for Linux (WSL) distributions.
  static Future<List<String>> detectWslDistros() async => const <String>[];

  /// Whether WSL is available on the current system.
  static Future<bool> isWslAvailable() async => false;

  /// Available shell & environment profiles (including WSL distros on Windows).
  static Future<List<AdwShellProfile>> availableEnvironments() async =>
      const <AdwShellProfile>[];

  /// Starts a session from a configured [AdwShellProfile].
  static Future<AdwPty?> startProfile(
    AdwShellProfile profile, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool includeParentEnvironment = true,
    int cols = 80,
    int rows = 24,
  }) async =>
      null;

  /// Starts a WSL session on Windows (optionally targeting [distro]).
  static Future<AdwPty?> startWsl({
    String? distro,
    String? workingDirectory,
    Map<String, String>? environment,
    int cols = 80,
    int rows = 24,
  }) async =>
      null;

  /// Whether this session is backed by a native OS PTY (`forkpty` / `ConPTY`).
  bool get isNativePty => false;

  /// Stream of UTF-8 terminal output chunks.
  Stream<String> get output => const Stream<String>.empty();

  /// Completes with the shell exit code when the session terminates.
  Future<int> get exitCode => Future<int>.value(0);

  /// Starts a new shell/PTY session (unsupported on Web).
  static Future<AdwPty?> start({
    String? executable,
    List<String> arguments = const [],
    String? workingDirectory,
    Map<String, String>? environment,
    bool includeParentEnvironment = true,
    int cols = 80,
    int rows = 24,
  }) async =>
      null;

  /// Writes UTF-8 [data] to the PTY input.
  Future<void> write(String data) async {}

  /// Resizes the PTY window to [cols] × [rows].
  Future<void> resize(int cols, int rows) async {}

  /// Terminates the PTY session.
  Future<void> kill() async {}
}
