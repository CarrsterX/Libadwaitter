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

  late final TextEditingController _executableController =
      TextEditingController(text: _isWindows ? 'whoami' : 'id');
  late final TextEditingController _argumentsController =
      TextEditingController(text: _isWindows ? '' : '-un');

  bool _isAuthorizing = false;
  bool _isRunning = false;
  String _authStatus = 'Not checked yet';
  String _commandStatus = 'No command executed yet';
  int? _lastExitCode;
  String _lastStdout = '';
  String _lastStderr = '';
  String? _lastCommand;

  @override
  void dispose() {
    _executableController.dispose();
    _argumentsController.dispose();
    super.dispose();
  }

  Future<void> _requestAdminAuth(
    BuildContext toastContext, {
    required bool allowUserInteraction,
  }) async {
    if (_isAuthorizing) return;
    setState(() {
      _isAuthorizing = true;
      _authStatus = allowUserInteraction
          ? (_isWindows
                ? 'Waiting for Windows UAC confirmation...'
                : 'Waiting for Polkit authentication...')
          : 'Checking authorization silently...';
    });

    final res = await AdwPortal.requestAdminAuthorization(
      allowUserInteraction: allowUserInteraction,
    );
    if (!mounted) return;

    final statusText = res.isGranted
        ? (_isWindows
              ? 'Authorized (UAC granted)'
              : 'Authorized (Polkit granted)')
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

    final fullCmd = [
      if (elevated) (_isWindows ? 'runas' : 'pkexec'),
      trimmedExecutable,
      ...arguments,
    ].join(' ');

    setState(() {
      _isRunning = true;
      _lastCommand = detached ? '$fullCmd (detached)' : fullCmd;
      _commandStatus = 'Running $fullCmd...';
      _lastExitCode = null;
      _lastStdout = '';
      _lastStderr = '';
    });

    final res = elevated
        ? await AdwPortal.runElevated(
            trimmedExecutable,
            arguments: arguments,
          )
        : await AdwPortal.runCommand(
            trimmedExecutable,
            arguments: arguments,
            detached: detached,
          );
    if (!mounted) return;

    String statusText;
    int? exitCode;
    String stdoutText = '';
    String stderrText = '';

    if (res.isGranted && res.value != null) {
      final l10n = toastContext.mounted
          ? AppLocalizations.of(toastContext)!
          : AppLocalizations.of(context)!;
      exitCode = res.value!.exitCode;
      stdoutText = res.value!.stdout.trimRight();
      stderrText = res.value!.stderr.trimRight();
      statusText = detached
          ? l10n.polkitDetachedToast
          : (res.value!.isSuccess
              ? l10n.polkitExitSuccessToast
              : l10n.polkitExitCodeToast(exitCode));
    } else {
      statusText =
          '${res.status.name}${res.errorMessage != null ? ' — ${res.errorMessage}' : ''}';
      stderrText = res.errorMessage ?? '';
    }

    setState(() {
      _isRunning = false;
      _commandStatus = statusText;
      _lastExitCode = exitCode;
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
    final rawArgs = _argumentsController.text.trim();
    final args = rawArgs.isEmpty
        ? const <String>[]
        : rawArgs.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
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

    return Builder(
      builder: (toastContext) => AdwPreferencesPage(
        children: [
            AdwStatusPage(
              icon: const AdwIcon(AdwIcons.security_high_symbolic, size: 128),
              title: Text(
                _isWindows
                    ? AppLocalizations.of(context)!.pageAdminUac
                    : AppLocalizations.of(context)!.pagePolkit,
              ),
              description: Text(AppLocalizations.of(context)!.polkitDesc),
            ),
            const SizedBox(height: 16),
            AdwPreferencesGroup(
              title: Text(
                _isWindows ? l10n.polkitAuthUac : l10n.polkitAuthPolkit,
              ),
              description: Text(
                _isWindows
                    ? l10n.polkitAuthDescWin
                    : l10n.polkitAuthDescLinux,
              ),
              children: [
                AdwActionRow(
                  prefix: const AdwIcon(AdwIcons.dialog_password_symbolic, size: 18),
                  title: Text(l10n.polkitAdminAuth),
                  subtitle: Text(_authStatus),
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
            const SizedBox(height: 24),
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
                        subtitle: const Text('whoami (no elevation prompt)'),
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
                        subtitle: const Text('cmd /c ver (no elevation prompt)'),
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
                        subtitle: const Text(
                          'whoami /priv (elevated administrator token)',
                        ),
                        trailing: AdwButton.suggested(
                          onPressed: _isRunning
                              ? null
                              : () => _runCommand(
                                    toastContext,
                                    executable: 'whoami',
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
                        subtitle: const Text('id -un (no sudo / no prompt)'),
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
                        subtitle: const Text('uname -a (no sudo / no prompt)'),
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
                        subtitle:
                            const Text('pkexec id -un (should output "root")'),
                        trailing: AdwButton.suggested(
                          onPressed: _isRunning
                              ? null
                              : () => _runCommand(
                                    toastContext,
                                    executable: 'id',
                                    arguments: const ['-un'],
                                    elevated: true,
                                  ),
                          child: const Text('pkexec'),
                        ),
                      ),
                    ],
            ),
            const SizedBox(height: 24),
            AdwPreferencesGroup(
              title: Text(l10n.polkitCustomCommand),
              children: [
                AdwEntryRow(
                  title: Text(l10n.polkitExecutable),
                  controller: _executableController,
                  placeholder: _isWindows
                      ? 'e.g. whoami, cmd, notepad'
                      : 'e.g. id, whoami, gnome-calculator',
                ),
                AdwEntryRow(
                  title: Text(l10n.polkitArguments),
                  controller: _argumentsController,
                  placeholder: _isWindows ? 'e.g. /priv' : 'e.g. -un',
                  onSubmitted: (_) =>
                      _runCustomCommand(toastContext, elevated: false),
                ),
                AdwActionRow(
                  title: Text(l10n.polkitExecute),
                  subtitle: Text(_commandStatus),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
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
            if (_lastCommand != null) ...[
              const SizedBox(height: 24),
              AdwPreferencesGroup(
                title: Text(l10n.polkitLastOutput),
                children: [
                  AdwActionRow(
                    title: Text(_lastCommand!),
                    subtitle: Text(
                      _lastExitCode != null
                          ? 'Exit code: $_lastExitCode'
                          : _commandStatus,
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
                              style: theme.typography.body.copyWith(
                                fontFamily: 'monospace',
                                fontSize: 13,
                              ),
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
                              style: theme.typography.body.copyWith(
                                fontFamily: 'monospace',
                                fontSize: 13,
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
          ],
        ),
    );
  }
}
