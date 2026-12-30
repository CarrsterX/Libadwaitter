import 'dart:async';

import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

class PolkitPage extends StatefulWidget {
  const PolkitPage({super.key});

  @override
  State<PolkitPage> createState() => _PolkitPageState();
}

class _PolkitPageState extends State<PolkitPage> {
  static bool get _isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static bool get _isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows);

  late final TextEditingController _executableController =
      TextEditingController(
    text: _isWindows ? r'C:\Windows\System32\whoami.exe' : '/usr/bin/id',
  );
  late final TextEditingController _argumentsController =
      TextEditingController(text: _isWindows ? '' : '-un');

  bool _isAuthorizing = false;
  bool _isRunning = false;
  AdwProcessSession? _activeSession;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;
  String? _authStatus;
  String? _commandStatus;
  int? _lastExitCode;
  int? _lastSignal;
  String _lastStdout = '';
  String _lastStderr = '';
  String? _lastCommand;

  static List<String> _parseArguments(String raw) {
    final args = <String>[];
    final current = StringBuffer();
    String? quote;
    var escaped = false;
    var hasToken = false;

    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (escaped) {
        current.write(ch);
        escaped = false;
        hasToken = true;
        continue;
      }
      if (ch == r'\' && quote != "'") {
        escaped = true;
        hasToken = true;
        continue;
      }
      if (quote != null) {
        if (ch == quote) {
          quote = null;
        } else {
          current.write(ch);
        }
        continue;
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
        hasToken = true;
        continue;
      }
      if (ch.trim().isEmpty) {
        if (hasToken) {
          args.add(current.toString());
          current.clear();
          hasToken = false;
        }
        continue;
      }
      current.write(ch);
      hasToken = true;
    }
    if (hasToken) {
      args.add(current.toString());
    }
    return args;
  }

  @override
  void dispose() {
    unawaited(_stdoutSub?.cancel());
    unawaited(_stderrSub?.cancel());
    _executableController.dispose();
    _argumentsController.dispose();
    super.dispose();
  }

  Future<void> _requestAdminAuth(
    BuildContext toastContext, {
    required bool allowUserInteraction,
  }) async {
    if (_isAuthorizing) return;
    final initialL10n = AppLocalizations.of(context)!;
    setState(() {
      _isAuthorizing = true;
      _authStatus = allowUserInteraction
          ? (_isWindows
              ? initialL10n.polkitWaitingUac
              : initialL10n.polkitWaitingPolkit)
          : initialL10n.polkitCheckingSilently;
    });

    final res = await AdwPortal.requestAdminAuthorization(
      allowUserInteraction: allowUserInteraction,
    );
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;

    final statusText = res.isGranted
        ? (_isWindows
            ? l10n.polkitAuthGrantedUac
            : l10n.polkitAuthGrantedPolkit)
        : '${res.status.name}${res.errorMessage != null ? ' — ${res.errorMessage}' : ''}';

    setState(() {
      _isAuthorizing = false;
      _authStatus = statusText;
    });

    if (toastContext.mounted) {
      AdwToastOverlay.maybeOf(toastContext)?.addToast(
        AdwToast(title: Text('${_isWindows ? 'UAC' : 'Polkit'}: $statusText')),
      );
    }
  }

  Future<void> _runCommand(
    BuildContext toastContext, {
    required String executable,
    List<String> arguments = const [],
    bool elevated = false,
    bool detached = false,
  }) async {
    final trimmedExecutable = executable.trim();
    if (trimmedExecutable.isEmpty || _isRunning) return;
    final initialL10n = AppLocalizations.of(context)!;

    final fullCmd = [
      if (elevated) (_isWindows ? 'runas' : 'pkexec'),
      trimmedExecutable,
      ...arguments,
    ].join(' ');

    setState(() {
      _isRunning = true;
      _lastCommand =
          detached ? '$fullCmd (${initialL10n.polkitDetached})' : fullCmd;
      _commandStatus = initialL10n.polkitRunningCmd(fullCmd);
      _lastExitCode = null;
      _lastSignal = null;
      _lastStdout = '';
      _lastStderr = '';
    });

    final startRes = elevated
        ? await AdwPortal.startElevated(
            trimmedExecutable,
            arguments: arguments,
          )
        : await AdwPortal.startCommand(
            trimmedExecutable,
            arguments: arguments,
            detached: detached,
          );
    if (!mounted) return;

    if (!startRes.isGranted || startRes.value == null) {
      final statusText =
          '${startRes.status.name}${startRes.errorMessage != null ? ' — ${startRes.errorMessage}' : ''}';
      setState(() {
        _isRunning = false;
        _activeSession = null;
        _commandStatus = statusText;
        _lastStderr = startRes.errorMessage ?? '';
      });
      if (toastContext.mounted) {
        AdwToastOverlay.maybeOf(toastContext)?.addToast(
          AdwToast(title: Text(statusText)),
        );
      }
      return;
    }

    final session = startRes.value!;
    _activeSession = session;
    final stdoutBuf = StringBuffer();
    final stderrBuf = StringBuffer();

    await _stdoutSub?.cancel();
    await _stderrSub?.cancel();
    _stdoutSub = session.stdout.listen((chunk) {
      stdoutBuf.write(chunk);
      if (!mounted) return;
      setState(() {
        _lastStdout = stdoutBuf.toString();
      });
    });
    _stderrSub = session.stderr.listen((chunk) {
      stderrBuf.write(chunk);
      if (!mounted) return;
      setState(() {
        _lastStderr = stderrBuf.toString();
      });
    });

    final res = await session.done;
    await _stdoutSub?.cancel();
    await _stderrSub?.cancel();
    _stdoutSub = null;
    _stderrSub = null;
    if (!mounted) return;
    final doneL10n = AppLocalizations.of(context)!;

    final cmdValue = res.value;
    final exitCode = cmdValue?.exitCode;
    final signal = cmdValue?.signal;
    final stdoutText = (cmdValue?.stdout.isNotEmpty ?? false)
        ? cmdValue!.stdout.trimRight()
        : stdoutBuf.toString().trimRight();
    final stderrText = (cmdValue?.stderr.isNotEmpty ?? false)
        ? cmdValue!.stderr.trimRight()
        : (stderrBuf.isNotEmpty
            ? stderrBuf.toString().trimRight()
            : (res.errorMessage ?? ''));

    String statusText;
    if (res.isGranted && cmdValue != null) {
      statusText = detached
          ? doneL10n.polkitDetachedToast
          : (signal != null
              ? 'signal $signal'
              : (cmdValue.isSuccess
                  ? doneL10n.polkitExitSuccessToast
                  : doneL10n.polkitExitCodeToast(exitCode ?? -1)));
    } else {
      statusText =
          '${res.status.name}${res.errorMessage != null ? ' — ${res.errorMessage}' : ''}';
    }

    setState(() {
      _isRunning = false;
      _activeSession = null;
      _commandStatus = statusText;
      _lastExitCode = exitCode;
      _lastSignal = signal;
      _lastStdout = stdoutText;
      _lastStderr = stderrText;
    });

    if (toastContext.mounted) {
      AdwToastOverlay.maybeOf(toastContext)?.addToast(
        AdwToast(title: Text(statusText)),
      );
    }
  }

  Future<void> _runCustomCommand(
    BuildContext toastContext, {
    required bool elevated,
    bool detached = false,
  }) {
    final args = _parseArguments(_argumentsController.text.trim());
    return _runCommand(
      toastContext,
      executable: _executableController.text,
      arguments: args,
      elevated: elevated,
      detached: detached,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);

    if (!_isSupportedPlatform) {
      return AdwStatusPage(
        icon: const AdwIcon(AdwIcons.security_high_symbolic, size: 128),
        title: Text(l10n.pagePolkit),
        description: Text(l10n.polkitUnsupportedPlatform),
      );
    }

    final effectiveAuthStatus = _authStatus ?? l10n.polkitNotChecked;
    final effectiveCommandStatus = _commandStatus ?? l10n.polkitNoCommandYet;

    return Builder(
      builder: (toastContext) => AdwPreferencesPage(
        icon: const AdwIcon(AdwIcons.security_high_symbolic, size: 128),
        title: Text(_isWindows ? l10n.pageAdminUac : l10n.pagePolkit),
        description: Text(l10n.polkitDesc),
        children: [
          AdwPreferencesGroup(
            title: Text(
              _isWindows ? l10n.polkitAuthUac : l10n.polkitAuthPolkit,
            ),
            description: Text(
              _isWindows ? l10n.polkitAuthDescWin : l10n.polkitAuthDescLinux,
            ),
            children: [
              AdwActionRow(
                prefix:
                    const AdwIcon(AdwIcons.dialog_password_symbolic, size: 18),
                title: Text(l10n.polkitAdminAuth),
                subtitle: Text(effectiveAuthStatus),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AdwButton(
                      onPressed: _isAuthorizing
                          ? null
                          : () => _requestAdminAuth(
                                toastContext,
                                allowUserInteraction: false,
                              ),
                      child: Text(l10n.polkitCheck),
                    ),
                    const SizedBox(width: 8),
                    AdwButton.suggested(
                      onPressed: _isAuthorizing
                          ? null
                          : () => _requestAdminAuth(
                                toastContext,
                                allowUserInteraction: true,
                              ),
                      child: _isAuthorizing
                          ? const AdwSpinner(size: 16)
                          : Text(l10n.polkitPrompt),
                    ),
                  ],
                ),
              ),
            ],
          ),
          AdwPreferencesGroup(
            title: Text(l10n.polkitQuickTests),
            description: Text(
              _isWindows
                  ? l10n.polkitQuickTestsDescWin
                  : l10n.polkitQuickTestsDescLinux,
            ),
            children: _isWindows
                ? [
                    AdwActionRow(
                      prefix: const AdwIcon(
                        AdwIcons.utilities_terminal_symbolic,
                        size: 18,
                      ),
                      title: Text(l10n.polkitCurrentUser),
                      subtitle: Text(l10n.polkitSubtitleNoPrompt('whoami')),
                      trailing: AdwButton(
                        onPressed: _isRunning
                            ? null
                            : () => _runCommand(
                                  toastContext,
                                  executable: 'whoami',
                                ),
                        child: Text(l10n.polkitRun),
                      ),
                    ),
                    AdwActionRow(
                      prefix: const AdwIcon(
                        AdwIcons.utilities_terminal_symbolic,
                        size: 18,
                      ),
                      title: Text(l10n.polkitWinVersion),
                      subtitle: Text(l10n.polkitSubtitleNoPrompt('cmd /c ver')),
                      trailing: AdwButton(
                        onPressed: _isRunning
                            ? null
                            : () => _runCommand(
                                  toastContext,
                                  executable: 'cmd',
                                  arguments: const ['/c', 'ver'],
                                ),
                        child: Text(l10n.polkitRun),
                      ),
                    ),
                    AdwActionRow(
                      prefix: const AdwIcon(
                        AdwIcons.security_high_symbolic,
                        size: 18,
                      ),
                      title: Text(l10n.polkitElevatedUac),
                      subtitle: Text(l10n.polkitSubtitleElevatedUac),
                      trailing: AdwButton.suggested(
                        onPressed: _isRunning
                            ? null
                            : () => _runCommand(
                                  toastContext,
                                  executable: r'C:\Windows\System32\whoami.exe',
                                  arguments: const ['/priv'],
                                  elevated: true,
                                ),
                        child: Text(l10n.polkitRunAsAdmin),
                      ),
                    ),
                  ]
                : [
                    AdwActionRow(
                      prefix: const AdwIcon(
                        AdwIcons.utilities_terminal_symbolic,
                        size: 18,
                      ),
                      title: Text(l10n.polkitCurrentUser),
                      subtitle: Text(l10n.polkitSubtitleNoPrompt('id -un')),
                      trailing: AdwButton(
                        onPressed: _isRunning
                            ? null
                            : () => _runCommand(
                                  toastContext,
                                  executable: 'id',
                                  arguments: const ['-un'],
                                ),
                        child: Text(l10n.polkitRun),
                      ),
                    ),
                    AdwActionRow(
                      prefix: const AdwIcon(
                        AdwIcons.utilities_terminal_symbolic,
                        size: 18,
                      ),
                      title: Text(l10n.polkitKernelInfo),
                      subtitle: Text(l10n.polkitSubtitleNoPrompt('uname -a')),
                      trailing: AdwButton(
                        onPressed: _isRunning
                            ? null
                            : () => _runCommand(
                                  toastContext,
                                  executable: 'uname',
                                  arguments: const ['-a'],
                                ),
                        child: Text(l10n.polkitRun),
                      ),
                    ),
                    AdwActionRow(
                      prefix: const AdwIcon(
                        AdwIcons.security_high_symbolic,
                        size: 18,
                      ),
                      title: Text(l10n.polkitEffectiveUser),
                      subtitle: Text(l10n.polkitSubtitlePkexec),
                      trailing: AdwButton.suggested(
                        onPressed: _isRunning
                            ? null
                            : () => _runCommand(
                                  toastContext,
                                  executable: '/usr/bin/id',
                                  arguments: const ['-un'],
                                  elevated: true,
                                ),
                        child: const Text('pkexec'),
                      ),
                    ),
                  ],
          ),
          AdwPreferencesGroup(
            title: Text(l10n.polkitCustomCommand),
            children: [
              AdwEntryRow(
                title: Text(l10n.polkitExecutable),
                controller: _executableController,
                placeholder: _isWindows
                    ? l10n.polkitExampleExecWin
                    : l10n.polkitExampleExecLinux,
              ),
              AdwEntryRow(
                title: Text(l10n.polkitArguments),
                controller: _argumentsController,
                placeholder: _isWindows
                    ? l10n.polkitExampleArgsWin
                    : l10n.polkitExampleArgsLinux,
                onSubmitted: (_) =>
                    _runCustomCommand(toastContext, elevated: false),
              ),
              AdwActionRow(
                title: Text(l10n.polkitExecute),
                subtitle: Text(effectiveCommandStatus),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isRunning && _activeSession != null)
                      AdwButton.destructive(
                        onPressed: () => unawaited(_activeSession?.cancel()),
                        child: const Text('Cancel'),
                      )
                    else ...[
                      AdwButton(
                        onPressed: _isRunning
                            ? null
                            : () => _runCustomCommand(
                                  toastContext,
                                  elevated: false,
                                ),
                        child: Text(l10n.polkitNormal),
                      ),
                      const SizedBox(width: 8),
                      AdwButton(
                        onPressed: _isRunning
                            ? null
                            : () => _runCustomCommand(
                                  toastContext,
                                  elevated: false,
                                  detached: true,
                                ),
                        child: Text(l10n.polkitDetached),
                      ),
                    ],
                    const SizedBox(width: 8),
                    AdwButton.suggested(
                      onPressed: _isRunning
                          ? null
                          : () => _runCustomCommand(
                                toastContext,
                                elevated: true,
                              ),
                      child: _isRunning
                          ? const AdwSpinner(size: 16)
                          : Text(_isWindows ? l10n.polkitRunAsAdmin : 'pkexec'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_lastCommand != null)
            AdwPreferencesGroup(
              title: Text(l10n.polkitLastOutput),
              children: [
                AdwActionRow(
                  title: Text(_lastCommand!),
                  subtitle: Text(
                    _lastSignal != null
                        ? '$effectiveCommandStatus (signal $_lastSignal)'
                        : (_lastExitCode != null
                            ? l10n.polkitExitCodeLabel(_lastExitCode!)
                            : effectiveCommandStatus),
                  ),
                ),
                if (_lastStdout.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'stdout',
                          style: theme.typography.caption.copyWith(
                            color: theme.colors.secondaryForeground,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: theme.colors.windowBackground,
                            borderRadius:
                                BorderRadius.circular(AdwMetrics.buttonRadius),
                            border: Border.all(
                              color: theme.colors.borderColor,
                            ),
                          ),
                          child: Text(
                            _lastStdout,
                            style: theme.typography.code,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_lastStderr.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'stderr',
                          style: theme.typography.caption.copyWith(
                            color: theme.colors.destructiveColor,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: theme.colors.windowBackground,
                            borderRadius:
                                BorderRadius.circular(AdwMetrics.buttonRadius),
                            border: Border.all(
                              color: theme.colors.destructiveColor
                                  .withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            _lastStderr,
                            style: theme.typography.code.copyWith(
                              color: theme.colors.destructiveColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
