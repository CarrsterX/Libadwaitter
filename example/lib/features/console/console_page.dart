import 'dart:async';

import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

/// Opens a single-terminal GNOME Console window on desktop OSes (Linux/Windows/macOS)
/// or pushes a full-screen console route on mobile/Web.
AdwSubWindowHandle openConsoleDemoWindow() {
  return AdwSubWindowManager.instance.openWindow(
    size: const Size(760, 500),
    title: 'Console',
    builder: (context, handle) => _ConsoleWindowContent(windowHandle: handle),
  );
}

/// Launcher page for the single-terminal GNOME Console (`kgx`) demo.
class ConsolePage extends StatelessWidget {
  const ConsolePage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    return AdwStatusPage(
      icon: Icon(
        AdwIcons.utilities_terminal_symbolic,
        size: 128,
        color: theme.colors.statusIconColor,
      ),
      title: const Text('Console'),
      description: const Text(
        'Single-terminal view with native PTY, WSL, and inline Flutter graphics',
      ),
      child: Center(
        child: AdwButton.pill(
          onPressed: openConsoleDemoWindow,
          child: const Text('Open Console'),
        ),
      ),
    );
  }
}

const double _kBaseConsoleFontSize = 14.0;
final ValueNotifier<int> _savedConsoleZoomPercent = ValueNotifier<int>(100);

class _ConsoleWindowContent extends StatefulWidget {
  final AdwSubWindowHandle windowHandle;

  const _ConsoleWindowContent({required this.windowHandle});

  @override
  State<_ConsoleWindowContent> createState() => _ConsoleWindowContentState();
}

class _ConsoleWindowContentState extends State<_ConsoleWindowContent> {
  final AdwTerminalController _controller = AdwTerminalController();
  final GlobalKey _menuButtonKey = GlobalKey();
  AdwPty? _pty;
  StreamSubscription<String>? _outputSub;
  bool _exited = false;
  bool _runningLiveDemo = false;
  bool _useEmulated = false;
  AdwShellProfile? _selectedProfile;
  final StringBuffer _lineBuffer = StringBuffer();

  @override
  void initState() {
    super.initState();
    _controller.onCommandFinished = (_) {
      if (!mounted) return;
      final pty = _pty;
      if (pty != null && !pty.isNativePty) {
        if (_controller.cursorCol > 0) {
          _controller.write('\r\n');
        }
        _writePrompt('sh');
      }
    };
    _startSession();
  }

  @override
  void dispose() {
    _outputSub?.cancel();
    _pty?.kill();
    _controller.dispose();
    super.dispose();
  }

  void _setZoomPercent(int value) {
    final clamped = value.clamp(70, 200);
    if (_savedConsoleZoomPercent.value == clamped) return;
    _savedConsoleZoomPercent.value = clamped;
  }

  Future<void> _startSession() async {
    await _outputSub?.cancel();
    await _pty?.kill();
    _pty = null;
    if (!mounted) return;
    setState(() => _exited = false);

    if (kIsWeb || !AdwPty.isSupported || _useEmulated) {
      _controller.writeln(
        '\x1b[1;34mAdwaitter Console\x1b[0m (${_useEmulated ? 'Emulated' : 'Web Emulated'})',
      );
      _controller.writeln('Type \x1b[32mhelp\x1b[0m, \x1b[32mcolors\x1b[0m, \x1b[32mls\x1b[0m, \x1b[32mchart\x1b[0m, \x1b[32muname\x1b[0m, or \x1b[32mclear\x1b[0m.');
      _writePrompt();
      return;
    }

    try {
      AdwShellProfile? profile = _selectedProfile;
      if (profile == null) {
        final profiles = await AdwPty.availableEnvironments();
        if (!mounted) return;
        if (profiles.isNotEmpty) {
          profile = profiles.firstWhere(
            (p) => p.executable == AdwPty.defaultShell,
            orElse: () => profiles.first,
          );
          setState(() => _selectedProfile = profile);
        }
      }
      final shellLabel = profile?.label ?? AdwPty.defaultShell;
      final pty = profile != null
          ? await AdwPty.startProfile(
              profile,
              cols: _controller.cols,
              rows: _controller.rows,
            )
          : await AdwPty.start(
              executable: AdwPty.defaultShell,
              cols: _controller.cols,
              rows: _controller.rows,
            );
      if (!mounted) {
        await pty?.kill();
        return;
      }
      if (pty == null) {
        _controller.writeln('\x1b[31mFailed to start shell session.\x1b[0m');
        setState(() => _exited = true);
        return;
      }
      _pty = pty;
      if (!pty.isNativePty) {
        _controller.writeln('\x1b[1;34mSystem Shell\x1b[0m ($shellLabel)');
        _writePrompt('sh');
      }
      _outputSub = pty.output.listen((chunk) {
        if (mounted) {
          _controller.write(chunk);
        }
      });
      unawaited(pty.resize(_controller.cols, _controller.rows));
      unawaited(pty.exitCode.then((code) {
        if (!mounted) return;
        _controller.writeln('\r\n\x1b[2m[Process exited with code $code]\x1b[0m');
        setState(() => _exited = true);
      }));
    } catch (e) {
      if (!mounted) return;
      _controller.writeln('\x1b[31mShell error: $e\x1b[0m');
      setState(() => _exited = true);
    }
  }

  void _writePrompt([String? label]) {
    final prefix = label ?? 'user@adwaitter';
    _controller.write('\x1b[1;32m$prefix\x1b[0m:\x1b[1;34m~\x1b[0m\$ ');
  }

  void _handleInput(String data) {
    final pty = _pty;
    if (pty != null && pty.isNativePty) {
      pty.write(data);
      return;
    }
    // Interactive line editing for Android/pipe shells and Web emulated shell.
    for (int i = 0; i < data.length; i++) {
      final ch = data[i];
      if (ch == '\r' || ch == '\n') {
        _controller.write('\r\n');
        final cmd = _lineBuffer.toString().trim();
        _lineBuffer.clear();
        if (pty != null) {
          if (cmd == 'clear') {
            _controller.clear();
            _writePrompt('sh');
          } else if (cmd.isNotEmpty) {
            pty.write('$cmd; printf "\\033]133;D;\$?\\007"\n');
          } else {
            _writePrompt('sh');
          }
        } else {
          _runEmulatedCommand(cmd);
          _writePrompt();
        }
      } else if (ch == '\x7f' || ch == '\b') {
        if (_lineBuffer.isNotEmpty) {
          final current = _lineBuffer.toString();
          _lineBuffer
            ..clear()
            ..write(current.substring(0, current.length - 1));
          _controller.write('\b \b');
        }
      } else if (ch == '\x03') {
        _lineBuffer.clear();
        _controller.write('^C\r\n');
        _writePrompt(pty != null ? 'sh' : null);
      } else {
        _lineBuffer.write(ch);
        _controller.write(ch);
      }
    }
  }

  void _runEmulatedCommand(String cmd) {
    if (cmd.isEmpty) return;
    switch (cmd) {
      case 'help':
        _controller.writeln('Available commands: help, ls, uname, colors, chart, date, clear');
      case 'chart':
        _controller.writeWidget(_buildInlineMetricsCard(), rowSpan: 6);
      case 'ls':
        _controller.writeln('\x1b[1;34mDocuments\x1b[0m  \x1b[1;34mDownloads\x1b[0m  \x1b[1;32mrun.sh\x1b[0m  README.md');
      case 'uname':
        _controller.writeln('AdwaitterOS 1.0.0-alpha (WebAssembly)');
      case 'date':
        _controller.writeln(DateTime.now().toIso8601String());
      case 'clear':
        _controller.clear();
      case 'colors':
        for (int i = 0; i < 8; i++) {
          _controller.write('\x1b[${40 + i}m   \x1b[0m');
        }
        _controller.writeln();
      default:
        _controller.writeln('sh: $cmd: command not found');
    }
  }

  Future<void> _runLiveDemo() async {
    if (_runningLiveDemo) return;
    setState(() => _runningLiveDemo = true);
    _controller.writeln('\r\n\x1b[1;36m==> Streaming live ANSI output...\x1b[0m');
    for (int pct = 0; pct <= 100; pct += 10) {
      if (!mounted) return;
      final filled = pct ~/ 5;
      final bar = '${'=' * filled}${' ' * (20 - filled)}';
      _controller.write('\r\x1b[32m[$bar]\x1b[0m $pct%');
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    if (!mounted) return;
    _controller.writeln('\r\n\x1b[1;32m✓ Done.\x1b[0m');
    _controller.writeWidget(
      _buildInlineMetricsCard(),
      rowSpan: 6,
      triggerPrompt: true,
    );
    setState(() => _runningLiveDemo = false);
  }

  void _showPrimaryMenu() {
    final box =
        _menuButtonKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchorRect = box.localToGlobal(Offset.zero) & box.size;

    showAdwPopover(
      context: context,
      anchorRect: anchorRect,
      owner: _menuButtonKey,
      parentAnchor: AdwPopoverAnchor.bottom,
      childAnchor: AdwPopoverAnchor.top,
      offset: const Offset(0, 4),
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 260),
      builder: (popoverContext, handle) => AdwPopoverSurface(
        arrowSide: AdwPopoverArrowSide.top,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ValueListenableBuilder<int>(
                valueListenable: _savedConsoleZoomPercent,
                builder: (context, zoom, _) => Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      AdwButton.flat(
                        width: 34,
                        height: 30,
                        padding: EdgeInsets.zero,
                        onPressed:
                            zoom > 70 ? () => _setZoomPercent(zoom - 10) : null,
                        child: const Icon(
                          AdwIcons.zoom_out_symbolic,
                          size: 16,
                        ),
                      ),
                      AdwButton.flat(
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        onPressed: () => _setZoomPercent(100),
                        child: Text('$zoom%'),
                      ),
                      AdwButton.flat(
                        width: 34,
                        height: 30,
                        padding: EdgeInsets.zero,
                        onPressed: zoom < 200
                            ? () => _setZoomPercent(zoom + 10)
                            : null,
                        child: const Icon(
                          AdwIcons.zoom_in_symbolic,
                          size: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const AdwPopoverDivider(),
              AdwPopoverMenuItem(
                label: 'Run Live Demo',
                onTap: () {
                  handle.dismiss();
                  _runLiveDemo();
                },
              ),
              AdwPopoverMenuItem(
                label: 'Copy',
                onTap: () {
                  handle.dismiss();
                  _copySelection();
                },
              ),
              AdwPopoverMenuItem(
                label: 'Paste',
                onTap: () {
                  handle.dismiss();
                  _pasteClipboard();
                },
              ),
              AdwPopoverMenuItem(
                label: 'Clear',
                onTap: () {
                  handle.dismiss();
                  _controller.clear();
                },
              ),
              const AdwPopoverDivider(),
              AdwPopoverMenuItem(
                label: 'Terminal Options…',
                onTap: () {
                  handle.dismiss();
                  _showOptionsDialog();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showOptionsDialog() async {
    final profiles = await AdwPty.availableEnvironments();
    if (!mounted) return;

    await showAdwDialog<void>(
      context: context,
      builder: (dialogContext) => AdwDialog(
        contentWidth: 420,
        contentHeight: 440,
        child: AdwToolbarView(
          topBar: const AdwHeaderBar(
            title: Text('Terminal Options'),
          ),
          content: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdwPreferencesGroup(
                  title: const Text('Appearance'),
                  children: [
                    ValueListenableBuilder<int>(
                      valueListenable: _savedConsoleZoomPercent,
                      builder: (context, zoom, _) => AdwSpinRow(
                        title: const Text('Text Size (%)'),
                        subtitle: const Text(
                          'Zoom scale in 10% increments (70–200%)',
                        ),
                        min: 70,
                        max: 200,
                        step: 10,
                        value: zoom.toDouble(),
                        onChanged: (v) => _setZoomPercent(v.round()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                AdwPreferencesGroup(
                  title: const Text('Shell & Environment'),
                  children: [
                    for (final profile in profiles)
                      AdwActionRow(
                        title: Text(profile.label),
                        suffix: (!_useEmulated &&
                                (_selectedProfile?.id == profile.id ||
                                    (_selectedProfile == null &&
                                        profile.executable ==
                                            AdwPty.defaultShell)))
                            ? const Icon(
                                AdwIcons.object_select_symbolic,
                                size: 16,
                              )
                            : null,
                        onPressed: () {
                          Navigator.of(dialogContext).pop();
                          setState(() {
                            _useEmulated = false;
                            _selectedProfile = profile;
                          });
                          _controller.clear();
                          _startSession();
                        },
                      ),
                    AdwActionRow(
                      title: const Text('Emulated Demo Shell'),
                      suffix: _useEmulated
                          ? const Icon(
                              AdwIcons.object_select_symbolic,
                              size: 16,
                            )
                          : null,
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                        setState(() => _useEmulated = true);
                        _controller.clear();
                        _startSession();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInlineMetricsCard() {
    return Builder(
      builder: (context) {
        final theme = AdwTheme.of(context);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: theme.colors.cardBackground,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: theme.colors.borderColor.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            children: [
              const AdwFullColorIcon(AdwFullColorIcons.drive_harddisk, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Inline Flutter Graphic Block',
                      style: theme.typography.heading,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Images, charts & interactive widgets inside terminal scrollback',
                      style: theme.typography.caption.copyWith(
                        color: theme.colors.secondaryForeground,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 88,
                height: 36,
                child: CustomPaint(
                  painter: _MiniBarChartPainter(
                    accent: theme.colors.accentColor,
                    muted: theme.colors.secondaryForeground.withValues(alpha: 0.3),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _copySelection() async {
    final text = _controller.selectedText;
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    AdwToastOverlay.maybeOf(context)?.addToast(
      const AdwToast(title: Text('Copied to clipboard')),
    );
  }

  Future<void> _pasteClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text != null && text.isNotEmpty) {
      _handleInput(text);
    }
  }

  Future<void> _openCurrentDirectoryInFileManager() async {
    if (kIsWeb) {
      AdwToastOverlay.maybeOf(context)?.addToast(
        const AdwToast(
          title: Text('Open in File Manager is not available on Web'),
        ),
      );
      return;
    }
    final dir =
        _controller.currentDirectory ?? AdwPty.defaultWorkingDirectory;
    if (dir.isEmpty) return;
    await AdwPortal.openUri(Uri.directory(dir).toString());
  }

  @override
  Widget build(BuildContext context) {
    final bool isNativeWindow = widget.windowHandle.windowController != null;
    final copyShortcut =
        defaultTargetPlatform == TargetPlatform.windows ? 'Ctrl+C' : 'Ctrl+Shift+C';

    return AdwToolbarView(
      bottomSafeArea: true,
      topBar: SafeArea(
        top: !isNativeWindow,
        bottom: false,
        child: AdwHeaderBar(
          isFlat: false,
          showWindowControls: isNativeWindow,
          showStartWindowControls: isNativeWindow,
          showEndWindowControls: isNativeWindow,
          start: isNativeWindow
              ? null
              : AdwButton.flat(
                  width: 34,
                  height: 34,
                  padding: EdgeInsets.zero,
                  onPressed: widget.windowHandle.close,
                  child: const Icon(AdwIcons.go_previous_symbolic, size: 16),
                ),
        title: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => AdwWindowTitle(
            title: _controller.title,
            subtitle: _exited
                ? 'Session ended'
                : _useEmulated
                    ? 'Emulated ($copyShortcut)'
                    : '${_selectedProfile?.label ?? AdwPty.defaultShell} ($copyShortcut)',
          ),
        ),
        end: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_exited)
              AdwButton.flat(
                width: 34,
                height: 34,
                padding: EdgeInsets.zero,
                onPressed: _startSession,
                child: const Icon(AdwIcons.view_refresh_symbolic, size: 16),
              ),
            AdwButton.flat(
              key: _menuButtonKey,
              width: 34,
              height: 34,
              padding: EdgeInsets.zero,
              onPressed: _showPrimaryMenu,
              child: const Icon(AdwIcons.open_menu_symbolic, size: 16),
            ),
          ],
        ),
        ),
      ),
      content: ValueListenableBuilder<int>(
        valueListenable: _savedConsoleZoomPercent,
        builder: (context, zoom, _) => AdwTerminalView(
          controller: _controller,
          fontSize: _kBaseConsoleFontSize * zoom / 100.0,
          onInput: _handleInput,
          onResize: (cols, rows) => _pty?.resize(cols, rows),
          onOpenInFileManager: _openCurrentDirectoryInFileManager,
        ),
      ),
    );
  }
}

class _MiniBarChartPainter extends CustomPainter {
  final Color accent;
  final Color muted;

  const _MiniBarChartPainter({required this.accent, required this.muted});

  @override
  void paint(Canvas canvas, Size size) {
    const values = <double>[0.35, 0.65, 0.5, 0.9, 0.72, 1.0];
    final double barW = (size.width - (values.length - 1) * 4) / values.length;
    final paint = Paint();
    for (int i = 0; i < values.length; i++) {
      paint.color = i >= values.length - 2 ? accent : muted;
      final h = size.height * values[i];
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * (barW + 4), size.height - h, barW, h),
          const Radius.circular(3),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MiniBarChartPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.muted != muted;
}
