import 'dart:async';

import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

/// Opens a multi-tab GNOME Console window on desktop OSes (Linux/Windows/macOS)
/// or pushes a full-screen console route on mobile/Web.
AdwSubWindowHandle openConsoleDemoWindow(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return AdwSubWindowManager.instance.openWindow(
    context: context,
    size: const Size(760, 500),
    title: l10n.pageConsole,
    delegateSafeAreaToChild: true,
    builder: (context, handle) => _ConsoleWindowContent(
      windowHandle: handle,
    ),
  );
}

/// Launcher page for the multi-tab GNOME Console (`kgx`) demo.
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

class _ConsoleWindowContent extends StatefulWidget {
  final AdwSubWindowHandle windowHandle;

  const _ConsoleWindowContent({
    required this.windowHandle,
  });

  @override
  State<_ConsoleWindowContent> createState() => _ConsoleWindowContentState();
}

class _ConsoleWindowContentState extends State<_ConsoleWindowContent> {
  final Set<AdwConsoleController> _runningDemos = <AdwConsoleController>{};

  Future<void> _runLiveDemo(AdwConsoleController controller) async {
    if (_runningDemos.contains(controller) || controller.isExited) return;
    _runningDemos.add(controller);
    final terminal = controller.terminalController;
    try {
      terminal
          .writeln('\r\n\x1b[1;36m==> Streaming live ANSI output...\x1b[0m');
      for (int pct = 0; pct <= 100; pct += 10) {
        if (!mounted || controller.isExited) return;
        final filled = pct ~/ 5;
        final bar = '${'=' * filled}${' ' * (20 - filled)}';
        terminal.write('\r\x1b[32m[$bar]\x1b[0m $pct%');
        await Future<void>.delayed(const Duration(milliseconds: 80));
      }
      if (!mounted || controller.isExited) return;
      terminal.writeln('\r\n\x1b[1;32m✓ Done.\x1b[0m');
      terminal.writeWidget(
        _buildInlineMetricsCard(),
        rowSpan: 6,
        triggerPrompt: true,
      );
    } on FlutterError {
      // Tab controller was disposed while streaming live demo output.
    } finally {
      _runningDemos.remove(controller);
    }
  }

  Widget _buildInlineMetricsCard() {
    return Builder(
      builder: (context) {
        final theme = AdwTheme.of(context);
        final l10n = AppLocalizations.of(context)!;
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
                      l10n.consoleInlineBlockTitle,
                      style: theme.typography.heading,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.consoleInlineBlockSubtitle,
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
    final l10n = AppLocalizations.of(context)!;
    return AdwConsoleView(
      windowHandle: widget.windowHandle,
      config: AdwConsoleConfig(
        copiedToastMessage: l10n.aboutCopiedToClipboard,
        webFileManagerUnsupportedMessage: l10n.consoleWebFileManagerUnsupported,
        labels: AdwConsoleLabels(
          tabCountLabelBuilder: (count) => l10n.tabViewCount(count),
          defaultTitle: l10n.pageConsole,
          newTabLabel: l10n.shortcutsNewTab,
          copyLabel: l10n.consoleCopy,
          pasteLabel: l10n.consolePaste,
          clearLabel: l10n.consoleClear,
          terminalOptionsMenuLabel: l10n.consoleTerminalOptionsMenu,
          terminalOptionsTitle: l10n.consoleTerminalOptionsTitle,
          appearanceGroupLabel: l10n.consoleAppearanceGroup,
          textSizeLabel: l10n.consoleTextSize,
          shellEnvironmentGroupLabel: l10n.consoleShellEnvironmentGroup,
          emulatedShellLabel: l10n.consoleEmulatedShell,
          openInFileManagerLabel: l10n.consoleOpenInFiles,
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
        extraMenuItems: (menuContext, controller, popover) => [
          AdwPopoverMenuItem(
            label: AppLocalizations.of(menuContext)!.consoleRunLiveDemo,
            onTap: () {
              popover.dismiss();
              unawaited(_runLiveDemo(controller));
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
