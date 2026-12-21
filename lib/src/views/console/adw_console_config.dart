import 'package:flutter/widgets.dart';
import 'package:adwaitter/adwaitter.dart';

import '../../adw_icon_bridge.dart';
import 'adw_console_controller.dart';

/// Icon configuration for [AdwConsoleView] and its atomic sub-widgets.
///
/// Any [Widget] (such as an `Icon` from `adwaitter_icons`, `Icons`, or a
/// custom vector widget) can be supplied. When a field is `null`, a crisp
/// built-in vector fallback is rendered using [AdwTheme].
@immutable
class AdwConsoleIcons {
  final Widget? backIcon;
  final Widget? restartIcon;
  final Widget? menuIcon;
  final Widget? zoomInIcon;
  final Widget? zoomOutIcon;
  final Widget? selectedCheckIcon;
  final Widget? newTabIcon;

  const AdwConsoleIcons({
    this.backIcon,
    this.restartIcon,
    this.menuIcon,
    this.zoomInIcon,
    this.zoomOutIcon,
    this.selectedCheckIcon,
    this.newTabIcon,
  });

  AdwConsoleIcons copyWith({
    Widget? backIcon,
    Widget? restartIcon,
    Widget? menuIcon,
    Widget? zoomInIcon,
    Widget? zoomOutIcon,
    Widget? selectedCheckIcon,
    Widget? newTabIcon,
  }) {
    return AdwConsoleIcons(
      backIcon: backIcon ?? this.backIcon,
      restartIcon: restartIcon ?? this.restartIcon,
      menuIcon: menuIcon ?? this.menuIcon,
      zoomInIcon: zoomInIcon ?? this.zoomInIcon,
      zoomOutIcon: zoomOutIcon ?? this.zoomOutIcon,
      selectedCheckIcon: selectedCheckIcon ?? this.selectedCheckIcon,
      newTabIcon: newTabIcon ?? this.newTabIcon,
    );
  }

  Widget resolveBack(BuildContext context) =>
      backIcon ??
      _ConsoleFallbackIcon(
        kind: _ConsoleFallbackIconKind.back,
        color: AdwTheme.of(context).colors.foreground,
      );

  Widget resolveRestart(BuildContext context) =>
      restartIcon ??
      _ConsoleFallbackIcon(
        kind: _ConsoleFallbackIconKind.restart,
        color: AdwTheme.of(context).colors.foreground,
      );

  Widget resolveMenu(BuildContext context) =>
      menuIcon ??
      _ConsoleFallbackIcon(
        kind: _ConsoleFallbackIconKind.menu,
        color: AdwTheme.of(context).colors.foreground,
      );

  Widget resolveZoomIn(BuildContext context) =>
      zoomInIcon ??
      _ConsoleFallbackIcon(
        kind: _ConsoleFallbackIconKind.zoomIn,
        color: AdwTheme.of(context).colors.foreground,
      );

  Widget resolveZoomOut(BuildContext context) =>
      zoomOutIcon ??
      _ConsoleFallbackIcon(
        kind: _ConsoleFallbackIconKind.zoomOut,
        color: AdwTheme.of(context).colors.foreground,
      );

  Widget resolveNewTab(BuildContext context) =>
      newTabIcon ??
      _ConsoleFallbackIcon(
        kind: _ConsoleFallbackIconKind.zoomIn,
        color: AdwTheme.of(context).colors.foreground,
      );

  Widget resolveSelectedCheck(BuildContext context) =>
      selectedCheckIcon ??
      _ConsoleFallbackIcon(
        kind: _ConsoleFallbackIconKind.check,
        color: AdwTheme.of(context).colors.foreground,
      );
}

enum _ConsoleFallbackIconKind { back, restart, menu, zoomIn, zoomOut, check }

class _ConsoleFallbackIcon extends StatelessWidget {
  final _ConsoleFallbackIconKind kind;
  final Color color;

  const _ConsoleFallbackIcon({
    required this.kind,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = SizedBox(
      width: 16,
      height: 16,
      child: CustomPaint(
        painter: _ConsoleFallbackIconPainter(kind: kind, color: color),
      ),
    );
    final xdgName = switch (kind) {
      _ConsoleFallbackIconKind.back => 'go-previous-symbolic',
      _ConsoleFallbackIconKind.restart => 'view-refresh-symbolic',
      _ConsoleFallbackIconKind.menu => 'open-menu-symbolic',
      _ConsoleFallbackIconKind.zoomIn => 'zoom-in-symbolic',
      _ConsoleFallbackIconKind.zoomOut => 'zoom-out-symbolic',
      _ConsoleFallbackIconKind.check => 'object-select-symbolic',
    };
    return AdwIconBridge.resolveByXdgName(
      context,
      xdgName,
      size: 16,
      color: color,
      fallback: fallback,
    );
  }
}

class _ConsoleFallbackIconPainter extends CustomPainter {
  final _ConsoleFallbackIconKind kind;
  final Color color;

  const _ConsoleFallbackIconPainter({
    required this.kind,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (kind) {
      case _ConsoleFallbackIconKind.back:
        final path = Path()
          ..moveTo(size.width * 0.65, size.height * 0.2)
          ..lineTo(size.width * 0.35, size.height * 0.5)
          ..lineTo(size.width * 0.65, size.height * 0.8);
        canvas.drawPath(path, paint);
      case _ConsoleFallbackIconKind.restart:
        final rect = Rect.fromLTWH(2.5, 2.5, size.width - 5, size.height - 5);
        canvas.drawArc(rect, -0.4, 4.7, false, paint);
        final arrow = Path()
          ..moveTo(size.width * 0.74, size.height * 0.14)
          ..lineTo(size.width * 0.82, size.height * 0.36)
          ..lineTo(size.width * 0.58, size.height * 0.36);
        canvas.drawPath(arrow, paint);
      case _ConsoleFallbackIconKind.menu:
        for (final yFactor in const [0.28, 0.5, 0.72]) {
          canvas.drawLine(
            Offset(size.width * 0.2, size.height * yFactor),
            Offset(size.width * 0.8, size.height * yFactor),
            paint,
          );
        }
      case _ConsoleFallbackIconKind.zoomIn:
        canvas.drawLine(
          Offset(size.width * 0.25, size.height * 0.5),
          Offset(size.width * 0.75, size.height * 0.5),
          paint,
        );
        canvas.drawLine(
          Offset(size.width * 0.5, size.height * 0.25),
          Offset(size.width * 0.5, size.height * 0.75),
          paint,
        );
      case _ConsoleFallbackIconKind.zoomOut:
        canvas.drawLine(
          Offset(size.width * 0.25, size.height * 0.5),
          Offset(size.width * 0.75, size.height * 0.5),
          paint,
        );
      case _ConsoleFallbackIconKind.check:
        final path = Path()
          ..moveTo(size.width * 0.2, size.height * 0.54)
          ..lineTo(size.width * 0.42, size.height * 0.76)
          ..lineTo(size.width * 0.82, size.height * 0.28);
        canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ConsoleFallbackIconPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}

/// Configurable UI labels for [AdwConsoleView].
@immutable
class AdwConsoleLabels {
  final String defaultTitle;
  final String newTabLabel;
  final String copyLabel;
  final String pasteLabel;
  final String clearLabel;
  final String terminalOptionsMenuLabel;
  final String terminalOptionsTitle;
  final String appearanceGroupLabel;
  final String textSizeLabel;
  final String shellEnvironmentGroupLabel;
  final String emulatedShellLabel;
  final String openInFileManagerLabel;
  final String Function(int count)? tabCountLabelBuilder;

  const AdwConsoleLabels({
    this.defaultTitle = 'Console',
    this.newTabLabel = 'New Tab',
    this.copyLabel = 'Copy',
    this.pasteLabel = 'Paste',
    this.clearLabel = 'Clear',
    this.terminalOptionsMenuLabel = 'Terminal Options…',
    this.terminalOptionsTitle = 'Terminal Options',
    this.appearanceGroupLabel = 'Appearance',
    this.textSizeLabel = 'Text Size (%)',
    this.shellEnvironmentGroupLabel = 'Shell & Environment',
    this.emulatedShellLabel = 'Emulated Shell',
    this.openInFileManagerLabel = 'Open in File Manager',
    this.tabCountLabelBuilder,
  });
}

/// Configuration for [AdwConsoleView] and its atomic sub-widgets.
@immutable
class AdwConsoleConfig {
  final double baseFontSize;
  final int initialZoomPercent;
  final int minZoomPercent;
  final int maxZoomPercent;
  final int zoomStepPercent;
  final bool autoStart;
  final bool useEmulatedFallback;
  final bool forceEmulated;
  final String emulatedPromptPrefix;
  final bool showHeaderBar;
  final bool enableTabs;
  final bool? showWindowControls;
  final bool enableOpenInFileManager;
  final bool showOptionsAction;
  final bool readOnly;
  final bool autofocus;
  final EdgeInsets terminalPadding;
  final String copiedToastMessage;
  final String webFileManagerUnsupportedMessage;
  final AdwConsoleLabels labels;
  final AdwConsoleIcons icons;
  final List<Widget> Function(
    BuildContext context,
    AdwConsoleController controller,
    AdwPopoverHandle popover,
  )? extraMenuItems;
  final List<Widget> Function(
    BuildContext context,
    AdwPopoverHandle handle,
  )? terminalContextMenuBuilder;
  final bool Function(String command, AdwConsoleController controller)?
      emulatedCommandHandler;

  const AdwConsoleConfig({
    this.baseFontSize = 14.0,
    this.initialZoomPercent = 100,
    this.minZoomPercent = 70,
    this.maxZoomPercent = 200,
    this.zoomStepPercent = 10,
    this.autoStart = true,
    this.useEmulatedFallback = true,
    this.forceEmulated = false,
    this.emulatedPromptPrefix = 'user@adwaitter',
    this.showHeaderBar = true,
    this.enableTabs = true,
    this.showWindowControls,
    this.enableOpenInFileManager = true,
    this.showOptionsAction = true,
    this.readOnly = false,
    this.autofocus = true,
    this.terminalPadding = const EdgeInsets.fromLTRB(12, 8, 12, 8),
    this.copiedToastMessage = 'Copied to clipboard',
    this.webFileManagerUnsupportedMessage =
        'Open in File Manager is not available on Web',
    this.labels = const AdwConsoleLabels(),
    this.icons = const AdwConsoleIcons(),
    this.extraMenuItems,
    this.terminalContextMenuBuilder,
    this.emulatedCommandHandler,
  });

  AdwConsoleConfig copyWith({
    double? baseFontSize,
    int? initialZoomPercent,
    int? minZoomPercent,
    int? maxZoomPercent,
    int? zoomStepPercent,
    bool? autoStart,
    bool? useEmulatedFallback,
    bool? forceEmulated,
    String? emulatedPromptPrefix,
    bool? showHeaderBar,
    bool? showWindowControls,
    bool? enableOpenInFileManager,
    bool? showOptionsAction,
    bool? readOnly,
    bool? autofocus,
    EdgeInsets? terminalPadding,
    String? copiedToastMessage,
    String? webFileManagerUnsupportedMessage,
    AdwConsoleIcons? icons,
    List<Widget> Function(
      BuildContext context,
      AdwConsoleController controller,
      AdwPopoverHandle popover,
    )? extraMenuItems,
    List<Widget> Function(
      BuildContext context,
      AdwPopoverHandle handle,
    )? terminalContextMenuBuilder,
    bool Function(String command, AdwConsoleController controller)?
        emulatedCommandHandler,
  }) {
    return AdwConsoleConfig(
      baseFontSize: baseFontSize ?? this.baseFontSize,
      initialZoomPercent: initialZoomPercent ?? this.initialZoomPercent,
      minZoomPercent: minZoomPercent ?? this.minZoomPercent,
      maxZoomPercent: maxZoomPercent ?? this.maxZoomPercent,
      zoomStepPercent: zoomStepPercent ?? this.zoomStepPercent,
      autoStart: autoStart ?? this.autoStart,
      useEmulatedFallback: useEmulatedFallback ?? this.useEmulatedFallback,
      forceEmulated: forceEmulated ?? this.forceEmulated,
      emulatedPromptPrefix: emulatedPromptPrefix ?? this.emulatedPromptPrefix,
      showHeaderBar: showHeaderBar ?? this.showHeaderBar,
      showWindowControls: showWindowControls ?? this.showWindowControls,
      enableOpenInFileManager:
          enableOpenInFileManager ?? this.enableOpenInFileManager,
      showOptionsAction: showOptionsAction ?? this.showOptionsAction,
      readOnly: readOnly ?? this.readOnly,
      autofocus: autofocus ?? this.autofocus,
      terminalPadding: terminalPadding ?? this.terminalPadding,
      copiedToastMessage: copiedToastMessage ?? this.copiedToastMessage,
      webFileManagerUnsupportedMessage: webFileManagerUnsupportedMessage ??
          this.webFileManagerUnsupportedMessage,
      icons: icons ?? this.icons,
      extraMenuItems: extraMenuItems ?? this.extraMenuItems,
      terminalContextMenuBuilder:
          terminalContextMenuBuilder ?? this.terminalContextMenuBuilder,
      emulatedCommandHandler:
          emulatedCommandHandler ?? this.emulatedCommandHandler,
    );
  }
}
