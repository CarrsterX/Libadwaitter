import 'dart:async';

import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

/// Opens a single-terminal GNOME Console window on desktop OSes (Linux/Windows/macOS)
/// or pushes a full-screen console route on mobile/Web.
AdwSubWindowHandle openConsoleDemoWindow(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return AdwSubWindowManager.instance.openWindow(
    size: const Size(760, 500),
    title: l10n.pageConsole,
    delegateSafeAreaToChild: true,
    builder: (context, handle) => _ConsoleWindowContent(
      windowHandle: handle,
      l10n: l10n,
    ),
  );
}

/// Launcher page for the single-terminal GNOME Console (`kgx`) demo.
class ConsolePage extends StatelessWidget {
  const ConsolePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);
    return AdwStatusPage(
      icon: AdwIcon(
        AdwIcons.utilities_terminal_symbolic,
        size: 128,
        color: theme.colors.statusIconColor,
      ),
      title: Text(l10n.pageConsole),
      description: Text(l10n.consoleDesc),
      child: Center(
        child: AdwButton.pill(
          onPressed: () => openConsoleDemoWindow(context),
          child: Text(l10n.consoleOpen),
        ),
      ),
    );
  }
}

final ValueNotifier<int> _savedConsoleZoomPercent = ValueNotifier<int>(100);

class _ConsoleWindowContent extends StatefulWidget {
  final AdwSubWindowHandle windowHandle;
  final AppLocalizations l10n;

  const _ConsoleWindowContent({
    required this.windowHandle,
    required this.l10n,
  });

  @override
  State<_ConsoleWindowContent> createState() => _ConsoleWindowContentState();
}

class _ConsoleWindowContentState extends State<_ConsoleWindowContent> {
  late final AdwConsoleController _controller;
  bool _runningLiveDemo = false;

  @override
  void initState() {
    super.initState();
    _controller = AdwConsoleController(
      zoomNotifier: _savedConsoleZoomPercent,
      config: AdwConsoleConfig(
        labels: AdwConsoleLabels(
          tabCountLabelBuilder: (count) => widget.l10n.tabViewCount(count),
          defaultTitle: widget.l10n.pageConsole,
          newTabLabel: widget.l10n.shortcutsNewTab,
          copyLabel: widget.l10n.consoleCopy,
          pasteLabel: widget.l10n.consolePaste,
          clearLabel: widget.l10n.consoleClear,
          terminalOptionsMenuLabel: widget.l10n.consoleTerminalOptionsMenu,
          terminalOptionsTitle: widget.l10n.consoleTerminalOptionsTitle,
          appearanceGroupLabel: widget.l10n.consoleAppearanceGroup,
          textSizeLabel: widget.l10n.consoleTextSize,
          shellEnvironmentGroupLabel: widget.l10n.consoleShellEnvironmentGroup,
          emulatedShellLabel: widget.l10n.consoleEmulatedShell,
          openInFileManagerLabel: widget.l10n.consoleOpenInFiles,
        ),
        icons: const AdwConsoleIcons(
          newTabIcon: AdwIcon(AdwIcons.tab_new_symbolic, size: 16),
          backIcon: AdwIcon(AdwIcons.go_previous_symbolic, size: 16),
          restartIcon: AdwIcon(AdwIcons.view_refresh_symbolic, size: 16),
          menuIcon: AdwIcon(AdwIcons.open_menu_symbolic, size: 16),
          zoomInIcon: AdwIcon(AdwIcons.zoom_in_symbolic, size: 16),
          zoomOutIcon: AdwIcon(AdwIcons.zoom_out_symbolic, size: 16),
          selectedCheckIcon: AdwIcon(AdwIcons.object_select_symbolic, size: 16),
        ),
        extraMenuItems: (context, controller, popover) => [
          AdwPopoverMenuItem(
            label: 'Run Live Demo',
            onTap: () {
              popover.dismiss();
              unawaited(_runLiveDemo());
            },
          ),
        ],
        emulatedCommandHandler: (cmd, controller) {
          if (cmd == 'chart') {
            controller.terminalController.writeWidget(
              _buildInlineMetricsCard(),
              rowSpan: 6,
            );
            return true;
          }
          return false;
        },
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _runLiveDemo() async {
    if (_runningLiveDemo) return;
    _runningLiveDemo = true;
    final terminal = _controller.terminalController;
    terminal.writeln('\r\n\x1b[1;36m==> Streaming live ANSI output...\x1b[0m');
    for (int pct = 0; pct <= 100; pct += 10) {
      if (!mounted) return;
      final filled = pct ~/ 5;
      final bar = '${'=' * filled}${' ' * (20 - filled)}';
      terminal.write('\r\x1b[32m[$bar]\x1b[0m $pct%');
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    if (!mounted) return;
    terminal.writeln('\r\n\x1b[1;32m✓ Done.\x1b[0m');
    terminal.writeWidget(
      _buildInlineMetricsCard(),
      rowSpan: 6,
      triggerPrompt: true,
    );
    _runningLiveDemo = false;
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
              const AdwFullColorIcon(AdwFullColorIcons.drive_harddisk,
                  size: 32),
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
                    muted:
                        theme.colors.secondaryForeground.withValues(alpha: 0.3),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdwConsoleView(
      controller: _controller,
      config: _controller.config,
      windowHandle: widget.windowHandle,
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
