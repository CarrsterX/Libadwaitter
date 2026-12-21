import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import '../../adw_icon_bridge.dart';
import 'adw_text_editor_controller.dart';

/// Icon-agnostic overrides for [AdwTextEditorView] with built-in fallbacks.
@immutable
class AdwTextEditorIcons {
  final Widget? backIcon;
  final Widget? openIcon;
  final Widget? newTabIcon;
  final Widget? saveIcon;
  final Widget? searchIcon;
  final Widget? menuIcon;
  final Widget? closeIcon;
  final Widget? replaceIcon;
  final Widget? previousMatchIcon;
  final Widget? nextMatchIcon;
  final Widget? zoomInIcon;
  final Widget? zoomOutIcon;
  final Widget? sidebarIcon;
  final Widget? checkIcon;

  const AdwTextEditorIcons({
    this.backIcon,
    this.openIcon,
    this.newTabIcon,
    this.saveIcon,
    this.searchIcon,
    this.menuIcon,
    this.closeIcon,
    this.replaceIcon,
    this.previousMatchIcon,
    this.nextMatchIcon,
    this.zoomInIcon,
    this.zoomOutIcon,
    this.sidebarIcon,
    this.checkIcon,
  });

  AdwTextEditorIcons copyWith({
    Widget? backIcon,
    Widget? openIcon,
    Widget? newTabIcon,
    Widget? saveIcon,
    Widget? searchIcon,
    Widget? menuIcon,
    Widget? closeIcon,
    Widget? replaceIcon,
    Widget? previousMatchIcon,
    Widget? nextMatchIcon,
    Widget? zoomInIcon,
    Widget? zoomOutIcon,
    Widget? sidebarIcon,
    Widget? checkIcon,
  }) {
    return AdwTextEditorIcons(
      backIcon: backIcon ?? this.backIcon,
      openIcon: openIcon ?? this.openIcon,
      newTabIcon: newTabIcon ?? this.newTabIcon,
      saveIcon: saveIcon ?? this.saveIcon,
      searchIcon: searchIcon ?? this.searchIcon,
      menuIcon: menuIcon ?? this.menuIcon,
      closeIcon: closeIcon ?? this.closeIcon,
      replaceIcon: replaceIcon ?? this.replaceIcon,
      previousMatchIcon: previousMatchIcon ?? this.previousMatchIcon,
      nextMatchIcon: nextMatchIcon ?? this.nextMatchIcon,
      zoomInIcon: zoomInIcon ?? this.zoomInIcon,
      zoomOutIcon: zoomOutIcon ?? this.zoomOutIcon,
      sidebarIcon: sidebarIcon ?? this.sidebarIcon,
      checkIcon: checkIcon ?? this.checkIcon,
    );
  }

  Widget resolveBack(BuildContext context) =>
      backIcon ?? _fallback(context, _EditorIconKind.back);

  Widget resolveOpen(BuildContext context) =>
      openIcon ?? _fallback(context, _EditorIconKind.open);

  Widget resolveNewTab(BuildContext context) =>
      newTabIcon ?? _fallback(context, _EditorIconKind.newTab);

  Widget resolveSave(BuildContext context) =>
      saveIcon ?? _fallback(context, _EditorIconKind.save);

  Widget resolveSearch(BuildContext context) =>
      searchIcon ?? _fallback(context, _EditorIconKind.search);

  Widget resolveMenu(BuildContext context) =>
      menuIcon ?? _fallback(context, _EditorIconKind.menu);

  Widget resolveClose(BuildContext context) =>
      closeIcon ?? _fallback(context, _EditorIconKind.close);

  Widget resolveReplace(BuildContext context) =>
      replaceIcon ?? _fallback(context, _EditorIconKind.replace);

  Widget resolvePreviousMatch(BuildContext context) =>
      previousMatchIcon ?? _fallback(context, _EditorIconKind.previousMatch);

  Widget resolveNextMatch(BuildContext context) =>
      nextMatchIcon ?? _fallback(context, _EditorIconKind.nextMatch);

  Widget resolveZoomIn(BuildContext context) =>
      zoomInIcon ?? _fallback(context, _EditorIconKind.zoomIn);

  Widget resolveZoomOut(BuildContext context) =>
      zoomOutIcon ?? _fallback(context, _EditorIconKind.zoomOut);

  Widget resolveSidebar(BuildContext context) =>
      sidebarIcon ?? _fallback(context, _EditorIconKind.sidebar);

  Widget resolveCheck(BuildContext context) =>
      checkIcon ?? _fallback(context, _EditorIconKind.check);

  Widget _fallback(BuildContext context, _EditorIconKind kind) {
    return _EditorFallbackIcon(
      kind: kind,
      color: AdwTheme.of(context).colors.foreground,
    );
  }
}

enum _EditorIconKind {
  back,
  open,
  newTab,
  save,
  search,
  menu,
  close,
  replace,
  previousMatch,
  nextMatch,
  zoomIn,
  zoomOut,
  sidebar,
  check,
}

class _EditorFallbackIcon extends StatelessWidget {
  final _EditorIconKind kind;
  final Color color;

  const _EditorFallbackIcon({
    required this.kind,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = SizedBox(
      width: 16,
      height: 16,
      child: CustomPaint(
        painter: _EditorFallbackIconPainter(kind: kind, color: color),
      ),
    );
    final xdgName = switch (kind) {
      _EditorIconKind.back => 'go-previous-symbolic',
      _EditorIconKind.open => 'document-open-symbolic',
      _EditorIconKind.newTab => 'tab-new-symbolic',
      _EditorIconKind.save => 'document-save-symbolic',
      _EditorIconKind.search => 'edit-find-symbolic',
      _EditorIconKind.menu => 'open-menu-symbolic',
      _EditorIconKind.close => 'window-close-symbolic',
      _EditorIconKind.replace => 'edit-find-replace-symbolic',
      _EditorIconKind.previousMatch => 'go-up-symbolic',
      _EditorIconKind.nextMatch => 'go-down-symbolic',
      _EditorIconKind.zoomIn => 'zoom-in-symbolic',
      _EditorIconKind.zoomOut => 'zoom-out-symbolic',
      _EditorIconKind.sidebar => 'sidebar-show-symbolic',
      _EditorIconKind.check => 'object-select-symbolic',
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

class _EditorFallbackIconPainter extends CustomPainter {
  final _EditorIconKind kind;
  final Color color;

  const _EditorFallbackIconPainter({
    required this.kind,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (kind) {
      case _EditorIconKind.open:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.14, h * 0.28, w * 0.72, h * 0.54),
            Radius.circular(w * 0.08),
          ),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.14, h * 0.36)
            ..lineTo(w * 0.14, h * 0.2)
            ..lineTo(w * 0.44, h * 0.2)
            ..lineTo(w * 0.54, h * 0.28),
          paint,
        );
      case _EditorIconKind.newTab:
      case _EditorIconKind.zoomIn:
        canvas.drawLine(
            Offset(w * 0.5, h * 0.22), Offset(w * 0.5, h * 0.78), paint);
        canvas.drawLine(
            Offset(w * 0.22, h * 0.5), Offset(w * 0.78, h * 0.5), paint);
      case _EditorIconKind.save:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.18, h * 0.16, w * 0.64, h * 0.68),
            Radius.circular(w * 0.06),
          ),
          paint,
        );
        canvas.drawLine(
            Offset(w * 0.32, h * 0.16), Offset(w * 0.32, h * 0.4), paint);
        canvas.drawLine(
            Offset(w * 0.68, h * 0.16), Offset(w * 0.68, h * 0.4), paint);
        canvas.drawLine(
            Offset(w * 0.32, h * 0.4), Offset(w * 0.68, h * 0.4), paint);
      case _EditorIconKind.search:
        canvas.drawCircle(Offset(w * 0.44, h * 0.44), w * 0.26, paint);
        canvas.drawLine(
            Offset(w * 0.64, h * 0.64), Offset(w * 0.84, h * 0.84), paint);
      case _EditorIconKind.menu:
        for (final y in const [0.28, 0.5, 0.72]) {
          canvas.drawLine(
              Offset(w * 0.2, h * y), Offset(w * 0.8, h * y), paint);
        }
      case _EditorIconKind.close:
        canvas.drawLine(
            Offset(w * 0.25, h * 0.25), Offset(w * 0.75, h * 0.75), paint);
        canvas.drawLine(
            Offset(w * 0.75, h * 0.25), Offset(w * 0.25, h * 0.75), paint);
      case _EditorIconKind.replace:
        canvas.drawLine(
            Offset(w * 0.2, h * 0.35), Offset(w * 0.8, h * 0.35), paint);
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.64, h * 0.2)
            ..lineTo(w * 0.8, h * 0.35)
            ..lineTo(w * 0.64, h * 0.5),
          paint,
        );
        canvas.drawLine(
            Offset(w * 0.8, h * 0.65), Offset(w * 0.2, h * 0.65), paint);
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.36, h * 0.5)
            ..lineTo(w * 0.2, h * 0.65)
            ..lineTo(w * 0.36, h * 0.8),
          paint,
        );
      case _EditorIconKind.back:
        canvas.drawPath(
          Path()
            ..moveTo(w * (10.5 / 16.0), h * (3.5 / 16.0))
            ..lineTo(w * (5.5 / 16.0), h * (8.0 / 16.0))
            ..lineTo(w * (10.5 / 16.0), h * (12.5 / 16.0)),
          paint,
        );
      case _EditorIconKind.previousMatch:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.24, h * 0.62)
            ..lineTo(w * 0.5, h * 0.36)
            ..lineTo(w * 0.76, h * 0.62),
          paint,
        );
      case _EditorIconKind.nextMatch:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.24, h * 0.38)
            ..lineTo(w * 0.5, h * 0.64)
            ..lineTo(w * 0.76, h * 0.38),
          paint,
        );
      case _EditorIconKind.zoomOut:
        canvas.drawLine(
            Offset(w * 0.22, h * 0.5), Offset(w * 0.78, h * 0.5), paint);
      case _EditorIconKind.sidebar:
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(w * 0.1, h * 0.14, w * 0.34, h * 0.72),
            topLeft: Radius.circular(w * 0.1),
            bottomLeft: Radius.circular(w * 0.1),
          ),
          Paint()..color = color.withValues(alpha: 0.25),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.1, h * 0.14, w * 0.8, h * 0.72),
            Radius.circular(w * 0.1),
          ),
          paint,
        );
        canvas.drawLine(
            Offset(w * 0.44, h * 0.14), Offset(w * 0.44, h * 0.86), paint);
      case _EditorIconKind.check:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.2, h * 0.54)
            ..lineTo(w * 0.42, h * 0.76)
            ..lineTo(w * 0.82, h * 0.28),
          paint,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _EditorFallbackIconPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}

/// Placement of [AdwTextEditorFindBar] inside [AdwTextEditorView].
enum AdwFindBarPosition { top, bottom }

/// Configuration for [AdwTextEditorView] and its atomic child widgets.
/// Configurable UI labels for [AdwTextEditorView].
@immutable
class AdwTextEditorLabels {
  final String defaultTitle;
  final String newTabLabel;
  final String Function(int count)? tabCountLabelBuilder;
  final String showAllTabsLabel;
  final String openLabel;
  final String saveLabel;
  final String saveAsLabel;
  final String findReplaceLabel;
  final String displayLineNumbersLabel;
  final String textWrappingLabel;
  final String highlightCurrentLineLabel;
  final String displayRightMarginLabel;
  final String findPlaceholder;
  final String replacePlaceholder;
  final String replaceLabel;
  final String replaceAllLabel;
  final String saveChangesTitle;
  final String cancelLabel;
  final String discardLabel;
  final String modifiedLabel;

  const AdwTextEditorLabels({
    this.defaultTitle = 'Text Editor',
    this.newTabLabel = 'New Tab',
    this.tabCountLabelBuilder,
    this.showAllTabsLabel = 'Show All Tabs',
    this.openLabel = 'Open…',
    this.saveLabel = 'Save',
    this.saveAsLabel = 'Save As…',
    this.findReplaceLabel = 'Find & Replace',
    this.displayLineNumbersLabel = 'Display Line Numbers',
    this.textWrappingLabel = 'Text Wrapping',
    this.highlightCurrentLineLabel = 'Highlight Current Line',
    this.displayRightMarginLabel = 'Display Right Margin',
    this.findPlaceholder = 'Find',
    this.replacePlaceholder = 'Replace with',
    this.replaceLabel = 'Replace',
    this.replaceAllLabel = 'Replace All',
    this.saveChangesTitle = 'Save Changes?',
    this.cancelLabel = 'Cancel',
    this.discardLabel = 'Discard',
    this.modifiedLabel = 'Modified',
  });
}

@immutable
class AdwTextEditorConfig {
  final bool showHeaderBar;
  final bool? showWindowControls;
  final bool showTabBar;
  final bool showStatusBar;
  final AdwFindBarPosition findBarPosition;
  final bool showLineNumbers;
  final bool highlightCurrentLine;
  final bool wordWrap;
  final bool showRightMargin;
  final int rightMarginColumn;
  final bool insertSpacesInsteadOfTabs;
  final int tabWidth;
  final double baseFontSize;
  final int minZoomPercent;
  final int maxZoomPercent;
  final bool useMonospaceFont;
  final bool readOnly;
  final bool autofocus;
  final bool enablePortalOpenSave;
  final bool enableFindReplace;
  final bool enableMultipleTabs;
  final String untitledDocumentPrefix;
  final AdwTextEditorLabels labels;
  final TextSpan Function(
          BuildContext context, String text, TextStyle baseStyle)?
      syntaxHighlighter;
  final AdwTextEditorIcons icons;
  final List<Widget> Function(
    BuildContext context,
    AdwTextEditorController controller,
    AdwPopoverHandle popover,
  )? extraMenuItems;

  const AdwTextEditorConfig({
    this.showHeaderBar = true,
    this.showWindowControls,
    this.showTabBar = true,
    this.showStatusBar = true,
    this.findBarPosition = AdwFindBarPosition.bottom,
    this.showLineNumbers = true,
    this.highlightCurrentLine = true,
    this.wordWrap = true,
    this.showRightMargin = false,
    this.rightMarginColumn = 80,
    this.insertSpacesInsteadOfTabs = true,
    this.tabWidth = 2,
    this.baseFontSize = 14.0,
    this.minZoomPercent = 50,
    this.maxZoomPercent = 250,
    this.useMonospaceFont = true,
    this.readOnly = false,
    this.autofocus = true,
    this.enablePortalOpenSave = true,
    this.enableFindReplace = true,
    this.enableMultipleTabs = true,
    this.untitledDocumentPrefix = 'Untitled Document',
    this.syntaxHighlighter,
    this.labels = const AdwTextEditorLabels(),
    this.icons = const AdwTextEditorIcons(),
    this.extraMenuItems,
  });

  AdwTextEditorConfig copyWith({
    bool? showHeaderBar,
    bool? showWindowControls,
    bool? showTabBar,
    bool? showStatusBar,
    AdwFindBarPosition? findBarPosition,
    bool? showLineNumbers,
    bool? highlightCurrentLine,
    bool? wordWrap,
    bool? showRightMargin,
    int? rightMarginColumn,
    bool? insertSpacesInsteadOfTabs,
    int? tabWidth,
    double? baseFontSize,
    int? minZoomPercent,
    int? maxZoomPercent,
    bool? useMonospaceFont,
    bool? readOnly,
    bool? autofocus,
    bool? enablePortalOpenSave,
    bool? enableFindReplace,
    bool? enableMultipleTabs,
    String? untitledDocumentPrefix,
    TextSpan Function(BuildContext context, String text, TextStyle baseStyle)?
        syntaxHighlighter,
    AdwTextEditorIcons? icons,
    List<Widget> Function(
      BuildContext context,
      AdwTextEditorController controller,
      AdwPopoverHandle popover,
    )? extraMenuItems,
  }) {
    return AdwTextEditorConfig(
      showHeaderBar: showHeaderBar ?? this.showHeaderBar,
      showWindowControls: showWindowControls ?? this.showWindowControls,
      showTabBar: showTabBar ?? this.showTabBar,
      showStatusBar: showStatusBar ?? this.showStatusBar,
      findBarPosition: findBarPosition ?? this.findBarPosition,
      showLineNumbers: showLineNumbers ?? this.showLineNumbers,
      highlightCurrentLine: highlightCurrentLine ?? this.highlightCurrentLine,
      wordWrap: wordWrap ?? this.wordWrap,
      showRightMargin: showRightMargin ?? this.showRightMargin,
      rightMarginColumn: rightMarginColumn ?? this.rightMarginColumn,
      insertSpacesInsteadOfTabs:
          insertSpacesInsteadOfTabs ?? this.insertSpacesInsteadOfTabs,
      tabWidth: tabWidth ?? this.tabWidth,
      baseFontSize: baseFontSize ?? this.baseFontSize,
      minZoomPercent: minZoomPercent ?? this.minZoomPercent,
      maxZoomPercent: maxZoomPercent ?? this.maxZoomPercent,
      useMonospaceFont: useMonospaceFont ?? this.useMonospaceFont,
      readOnly: readOnly ?? this.readOnly,
      autofocus: autofocus ?? this.autofocus,
      enablePortalOpenSave: enablePortalOpenSave ?? this.enablePortalOpenSave,
      enableFindReplace: enableFindReplace ?? this.enableFindReplace,
      enableMultipleTabs: enableMultipleTabs ?? this.enableMultipleTabs,
      untitledDocumentPrefix:
          untitledDocumentPrefix ?? this.untitledDocumentPrefix,
      syntaxHighlighter: syntaxHighlighter ?? this.syntaxHighlighter,
      icons: icons ?? this.icons,
      extraMenuItems: extraMenuItems ?? this.extraMenuItems,
    );
  }
}
