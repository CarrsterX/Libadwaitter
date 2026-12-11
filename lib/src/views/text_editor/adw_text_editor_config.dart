import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_text_editor_controller.dart';

/// Icon-agnostic overrides for [AdwTextEditorView] with built-in fallbacks.
class AdwTextEditorIcons {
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

  Widget resolveOpen(BuildContext context) =>
      openIcon ?? _glyph(context, 'Open');

  Widget resolveNewTab(BuildContext context) =>
      newTabIcon ?? _glyph(context, '+');

  Widget resolveSave(BuildContext context) =>
      saveIcon ?? _glyph(context, 'Save');

  Widget resolveSearch(BuildContext context) =>
      searchIcon ?? _glyph(context, '⌕');

  Widget resolveMenu(BuildContext context) =>
      menuIcon ?? _glyph(context, '≡');

  Widget resolveClose(BuildContext context) =>
      closeIcon ?? _glyph(context, '×');

  Widget resolveReplace(BuildContext context) =>
      replaceIcon ?? _glyph(context, '⇄');

  Widget resolvePreviousMatch(BuildContext context) =>
      previousMatchIcon ?? _glyph(context, '↑');

  Widget resolveNextMatch(BuildContext context) =>
      nextMatchIcon ?? _glyph(context, '↓');

  Widget resolveZoomIn(BuildContext context) =>
      zoomInIcon ?? _glyph(context, '+');

  Widget resolveZoomOut(BuildContext context) =>
      zoomOutIcon ?? _glyph(context, '−');

  Widget resolveSidebar(BuildContext context) =>
      sidebarIcon ?? _glyph(context, '◧');

  Widget resolveCheck(BuildContext context) =>
      checkIcon ?? _glyph(context, '✓');

  static Widget _glyph(BuildContext context, String text) {
    final theme = AdwTheme.of(context);
    return Text(
      text,
      style: TextStyle(
        color: theme.colors.windowForeground,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.0,
      ),
    );
  }
}

/// Placement of [AdwTextEditorFindBar] inside [AdwTextEditorView].
enum AdwFindBarPosition { top, bottom }

/// Configuration for [AdwTextEditorView] and its atomic child widgets.
class AdwTextEditorConfig {
  final bool showHeaderBar;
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
  final TextSpan Function(BuildContext context, String text, TextStyle baseStyle)?
      syntaxHighlighter;
  final AdwTextEditorIcons icons;
  final List<Widget> Function(
    BuildContext context,
    AdwTextEditorController controller,
    AdwPopoverHandle popover,
  )? extraMenuItems;

  const AdwTextEditorConfig({
    this.showHeaderBar = true,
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
    this.icons = const AdwTextEditorIcons(),
    this.extraMenuItems,
  });
}
