import 'dart:math' as math;

import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import '../../adw_icon_bridge.dart';

/// Active mode of [AdwDocumentSidebar].
enum AdwDocumentSidebarMode {
  /// Shows the document list and Table of Contents outline.
  contents,

  /// Shows page thumbnails for navigating paginated documents.
  pages,
}

/// Icon-agnostic overrides for [AdwDocumentView] with built-in vector fallbacks.
@immutable
class AdwDocumentViewIcons {
  final Widget? backIcon;
  final Widget? sidebarIcon;
  final Widget? tocIcon;
  final Widget? pagesIcon;
  final Widget? searchIcon;
  final Widget? openIcon;
  final Widget? zoomInIcon;
  final Widget? zoomOutIcon;
  final Widget? zoomResetIcon;
  final Widget? copyIcon;
  final Widget? copiedIcon;
  final Widget? closeIcon;
  final Widget? menuIcon;
  final Widget? documentIcon;
  final Widget? emptyIcon;

  const AdwDocumentViewIcons({
    this.backIcon,
    this.sidebarIcon,
    this.tocIcon,
    this.pagesIcon,
    this.searchIcon,
    this.openIcon,
    this.zoomInIcon,
    this.zoomOutIcon,
    this.zoomResetIcon,
    this.copyIcon,
    this.copiedIcon,
    this.closeIcon,
    this.menuIcon,
    this.documentIcon,
    this.emptyIcon,
  });

  AdwDocumentViewIcons copyWith({
    Widget? backIcon,
    Widget? sidebarIcon,
    Widget? tocIcon,
    Widget? pagesIcon,
    Widget? searchIcon,
    Widget? openIcon,
    Widget? zoomInIcon,
    Widget? zoomOutIcon,
    Widget? zoomResetIcon,
    Widget? copyIcon,
    Widget? copiedIcon,
    Widget? closeIcon,
    Widget? menuIcon,
    Widget? documentIcon,
    Widget? emptyIcon,
  }) {
    return AdwDocumentViewIcons(
      backIcon: backIcon ?? this.backIcon,
      sidebarIcon: sidebarIcon ?? this.sidebarIcon,
      tocIcon: tocIcon ?? this.tocIcon,
      pagesIcon: pagesIcon ?? this.pagesIcon,
      searchIcon: searchIcon ?? this.searchIcon,
      openIcon: openIcon ?? this.openIcon,
      zoomInIcon: zoomInIcon ?? this.zoomInIcon,
      zoomOutIcon: zoomOutIcon ?? this.zoomOutIcon,
      zoomResetIcon: zoomResetIcon ?? this.zoomResetIcon,
      copyIcon: copyIcon ?? this.copyIcon,
      copiedIcon: copiedIcon ?? this.copiedIcon,
      closeIcon: closeIcon ?? this.closeIcon,
      menuIcon: menuIcon ?? this.menuIcon,
      documentIcon: documentIcon ?? this.documentIcon,
      emptyIcon: emptyIcon ?? this.emptyIcon,
    );
  }

  Widget resolveBack(BuildContext context, {double size = 16}) =>
      backIcon ?? _fallback(context, _DocIconKind.back, size: size);

  Widget resolveSidebar(BuildContext context, {double size = 16}) =>
      sidebarIcon ?? _fallback(context, _DocIconKind.sidebar, size: size);

  Widget resolveToc(BuildContext context, {double size = 16}) =>
      tocIcon ?? _fallback(context, _DocIconKind.toc, size: size);

  Widget resolvePages(BuildContext context, {double size = 16}) =>
      pagesIcon ?? _fallback(context, _DocIconKind.pages, size: size);

  Widget resolveSearch(BuildContext context, {double size = 16}) =>
      searchIcon ?? _fallback(context, _DocIconKind.search, size: size);

  Widget resolveOpen(BuildContext context, {double size = 16}) =>
      openIcon ?? _fallback(context, _DocIconKind.open, size: size);

  Widget resolveZoomIn(BuildContext context, {double size = 16}) =>
      zoomInIcon ?? _fallback(context, _DocIconKind.zoomIn, size: size);

  Widget resolveZoomOut(BuildContext context, {double size = 16}) =>
      zoomOutIcon ?? _fallback(context, _DocIconKind.zoomOut, size: size);

  Widget resolveZoomReset(BuildContext context, {double size = 16}) =>
      zoomResetIcon ?? _fallback(context, _DocIconKind.zoomReset, size: size);

  Widget resolveClose(BuildContext context, {double size = 16}) =>
      closeIcon ?? _fallback(context, _DocIconKind.close, size: size);

  Widget resolveMenu(BuildContext context, {double size = 16}) =>
      menuIcon ?? _fallback(context, _DocIconKind.menu, size: size);

  Widget resolveDocument(BuildContext context, {double size = 16}) =>
      documentIcon ?? _fallback(context, _DocIconKind.document, size: size);

  Widget resolveEmpty(
    BuildContext context, {
    double size = 96,
    Color? color,
  }) =>
      emptyIcon ??
      _fallback(
        context,
        _DocIconKind.document,
        size: size,
        color: color ?? AdwTheme.of(context).colors.statusIconColor,
      );

  Widget _fallback(
    BuildContext context,
    _DocIconKind kind, {
    double size = 16,
    Color? color,
  }) {
    final resolvedColor = color ??
        IconTheme.of(context).color ??
        AdwTheme.of(context).colors.foreground;
    final fallback = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _DocFallbackIconPainter(kind: kind, color: resolvedColor),
      ),
    );
    final xdgName = switch (kind) {
      _DocIconKind.back => 'go-previous-symbolic',
      _DocIconKind.sidebar => 'sidebar-show-symbolic',
      _DocIconKind.toc => 'view-list-symbolic',
      _DocIconKind.pages => 'view-grid-symbolic',
      _DocIconKind.search => 'edit-find-symbolic',
      _DocIconKind.open => 'document-open-symbolic',
      _DocIconKind.zoomIn => 'zoom-in-symbolic',
      _DocIconKind.zoomOut => 'zoom-out-symbolic',
      _DocIconKind.zoomReset => 'zoom-original-symbolic',
      _DocIconKind.close => 'window-close-symbolic',
      _DocIconKind.menu => 'open-menu-symbolic',
      _DocIconKind.document => 'help-contents-symbolic',
    };
    return AdwIconBridge.resolveByXdgName(
      context,
      xdgName,
      size: size,
      color: resolvedColor,
      fallback: fallback,
    );
  }
}

/// Localizable UI labels for [AdwDocumentView] and its atoms.
@immutable
class AdwDocumentViewLabels {
  final String defaultTitle;
  final String documentsTitle;
  final String outlineTitle;
  final String emptyTitle;
  final String emptyDescription;
  final String searchPlaceholder;
  final String noOutline;
  final String openFileAction;
  final String resetZoomAction;
  final String matchesLabel;
  final String unsupportedBinaryTitle;
  final String unsupportedBinaryDescription;
  final String openExternalAction;
  final String markdownOnlyMessage;
  final String contentsTabLabel;
  final String pagesTabLabel;
  final String noPages;
  final String pageLabelPrefix;
  final String searchResultsTitle;
  final String noSearchResults;
  final String searchEmptyQuery;

  const AdwDocumentViewLabels({
    this.defaultTitle = 'Document Viewer',
    this.documentsTitle = 'Documents',
    this.outlineTitle = 'On This Page',
    this.emptyTitle = 'No Document Open',
    this.emptyDescription =
        'Open a Markdown document or select one from the sidebar',
    this.searchPlaceholder = 'Search in document…',
    this.noOutline = 'No headings in this document',
    this.openFileAction = 'Open File…',
    this.resetZoomAction = 'Reset Zoom',
    this.matchesLabel = 'matches',
    this.unsupportedBinaryTitle = 'Unsupported File Format',
    this.unsupportedBinaryDescription =
        'This file is not a UTF-8 Markdown or plain text document.',
    this.openExternalAction = 'Open with System App',
    this.markdownOnlyMessage = 'Only Markdown (.md) files are supported',
    this.contentsTabLabel = 'Contents',
    this.pagesTabLabel = 'Pages',
    this.noPages = 'No pages available',
    this.pageLabelPrefix = 'Page',
    this.searchResultsTitle = 'Search Results',
    this.noSearchResults = 'No results found',
    this.searchEmptyQuery = 'Type to search',
  });

  AdwDocumentViewLabels copyWith({
    String? defaultTitle,
    String? documentsTitle,
    String? outlineTitle,
    String? emptyTitle,
    String? emptyDescription,
    String? searchPlaceholder,
    String? noOutline,
    String? openFileAction,
    String? resetZoomAction,
    String? matchesLabel,
    String? unsupportedBinaryTitle,
    String? unsupportedBinaryDescription,
    String? openExternalAction,
    String? markdownOnlyMessage,
    String? contentsTabLabel,
    String? pagesTabLabel,
    String? noPages,
    String? pageLabelPrefix,
    String? searchResultsTitle,
    String? noSearchResults,
    String? searchEmptyQuery,
  }) {
    return AdwDocumentViewLabels(
      defaultTitle: defaultTitle ?? this.defaultTitle,
      documentsTitle: documentsTitle ?? this.documentsTitle,
      outlineTitle: outlineTitle ?? this.outlineTitle,
      emptyTitle: emptyTitle ?? this.emptyTitle,
      emptyDescription: emptyDescription ?? this.emptyDescription,
      searchPlaceholder: searchPlaceholder ?? this.searchPlaceholder,
      noOutline: noOutline ?? this.noOutline,
      openFileAction: openFileAction ?? this.openFileAction,
      resetZoomAction: resetZoomAction ?? this.resetZoomAction,
      matchesLabel: matchesLabel ?? this.matchesLabel,
      unsupportedBinaryTitle:
          unsupportedBinaryTitle ?? this.unsupportedBinaryTitle,
      unsupportedBinaryDescription:
          unsupportedBinaryDescription ?? this.unsupportedBinaryDescription,
      openExternalAction: openExternalAction ?? this.openExternalAction,
      markdownOnlyMessage: markdownOnlyMessage ?? this.markdownOnlyMessage,
      contentsTabLabel: contentsTabLabel ?? this.contentsTabLabel,
      pagesTabLabel: pagesTabLabel ?? this.pagesTabLabel,
      noPages: noPages ?? this.noPages,
      pageLabelPrefix: pageLabelPrefix ?? this.pageLabelPrefix,
      searchResultsTitle: searchResultsTitle ?? this.searchResultsTitle,
      noSearchResults: noSearchResults ?? this.noSearchResults,
      searchEmptyQuery: searchEmptyQuery ?? this.searchEmptyQuery,
    );
  }
}

/// Configuration for [AdwDocumentView] and its atoms.
@immutable
class AdwDocumentViewConfig {
  final AdwDocumentViewIcons icons;
  final AdwDocumentViewLabels labels;
  final bool showHeaderBar;
  final bool elevatedHeaderBar;
  final bool showSidebar;
  final bool showOutline;
  final bool showPagesTab;
  final AdwDocumentSidebarMode initialSidebarMode;
  final bool autoScrollSidebarToActive;
  final bool showSearchButton;
  final bool showZoomControls;
  final bool showOpenButton;
  final bool showWindowControls;
  final bool enableKeyboardShortcuts;
  final bool selectable;
  final bool showCodeCopyButton;
  final double maxContentWidth;
  final double sidebarWidth;
  final double sidebarCollapseBreakpoint;
  final double minTextScale;
  final double maxTextScale;
  final double textScaleStep;
  final bool enablePageZoomGestures;
  final double minPageZoom;
  final double maxPageZoom;
  final double pageSpacing;
  final double maxPageWidth;
  final Set<String> allowedExtensions;
  final List<AdwPopoverMenuItem> extraMenuItems;

  const AdwDocumentViewConfig({
    this.icons = const AdwDocumentViewIcons(),
    this.labels = const AdwDocumentViewLabels(),
    this.showHeaderBar = true,
    this.elevatedHeaderBar = true,
    this.showSidebar = true,
    this.showOutline = true,
    this.showPagesTab = true,
    this.initialSidebarMode = AdwDocumentSidebarMode.contents,
    this.autoScrollSidebarToActive = true,
    this.showSearchButton = true,
    this.showZoomControls = true,
    this.showOpenButton = true,
    this.showWindowControls = true,
    this.enableKeyboardShortcuts = true,
    this.selectable = true,
    this.showCodeCopyButton = true,
    this.maxContentWidth = 760.0,
    this.sidebarWidth = 260.0,
    this.sidebarCollapseBreakpoint = 720.0,
    this.minTextScale = 0.75,
    this.maxTextScale = 1.75,
    this.textScaleStep = 0.1,
    this.enablePageZoomGestures = true,
    this.minPageZoom = 0.5,
    this.maxPageZoom = 4.0,
    this.pageSpacing = 16.0,
    this.maxPageWidth = 860.0,
    this.allowedExtensions = const {'.md', '.markdown', '.mdown', '.mkd'},
    this.extraMenuItems = const [],
  });

  AdwDocumentViewConfig copyWith({
    AdwDocumentViewIcons? icons,
    AdwDocumentViewLabels? labels,
    bool? showHeaderBar,
    bool? elevatedHeaderBar,
    bool? showSidebar,
    bool? showOutline,
    bool? showPagesTab,
    AdwDocumentSidebarMode? initialSidebarMode,
    bool? autoScrollSidebarToActive,
    bool? showSearchButton,
    bool? showZoomControls,
    bool? showOpenButton,
    bool? showWindowControls,
    bool? enableKeyboardShortcuts,
    bool? selectable,
    bool? showCodeCopyButton,
    double? maxContentWidth,
    double? sidebarWidth,
    double? sidebarCollapseBreakpoint,
    double? minTextScale,
    double? maxTextScale,
    double? textScaleStep,
    bool? enablePageZoomGestures,
    double? minPageZoom,
    double? maxPageZoom,
    double? pageSpacing,
    double? maxPageWidth,
    Set<String>? allowedExtensions,
    List<AdwPopoverMenuItem>? extraMenuItems,
  }) {
    return AdwDocumentViewConfig(
      icons: icons ?? this.icons,
      labels: labels ?? this.labels,
      showHeaderBar: showHeaderBar ?? this.showHeaderBar,
      elevatedHeaderBar: elevatedHeaderBar ?? this.elevatedHeaderBar,
      showSidebar: showSidebar ?? this.showSidebar,
      showOutline: showOutline ?? this.showOutline,
      showPagesTab: showPagesTab ?? this.showPagesTab,
      initialSidebarMode: initialSidebarMode ?? this.initialSidebarMode,
      autoScrollSidebarToActive:
          autoScrollSidebarToActive ?? this.autoScrollSidebarToActive,
      showSearchButton: showSearchButton ?? this.showSearchButton,
      showZoomControls: showZoomControls ?? this.showZoomControls,
      showOpenButton: showOpenButton ?? this.showOpenButton,
      showWindowControls: showWindowControls ?? this.showWindowControls,
      enableKeyboardShortcuts:
          enableKeyboardShortcuts ?? this.enableKeyboardShortcuts,
      selectable: selectable ?? this.selectable,
      showCodeCopyButton: showCodeCopyButton ?? this.showCodeCopyButton,
      maxContentWidth: maxContentWidth ?? this.maxContentWidth,
      sidebarWidth: sidebarWidth ?? this.sidebarWidth,
      sidebarCollapseBreakpoint:
          sidebarCollapseBreakpoint ?? this.sidebarCollapseBreakpoint,
      minTextScale: minTextScale ?? this.minTextScale,
      maxTextScale: maxTextScale ?? this.maxTextScale,
      textScaleStep: textScaleStep ?? this.textScaleStep,
      enablePageZoomGestures:
          enablePageZoomGestures ?? this.enablePageZoomGestures,
      minPageZoom: minPageZoom ?? this.minPageZoom,
      maxPageZoom: maxPageZoom ?? this.maxPageZoom,
      pageSpacing: pageSpacing ?? this.pageSpacing,
      maxPageWidth: maxPageWidth ?? this.maxPageWidth,
      allowedExtensions: allowedExtensions ?? this.allowedExtensions,
      extraMenuItems: extraMenuItems ?? this.extraMenuItems,
    );
  }
}

enum _DocIconKind {
  back,
  sidebar,
  toc,
  pages,
  search,
  open,
  zoomIn,
  zoomOut,
  zoomReset,
  close,
  menu,
  document,
}

class _DocFallbackIconPainter extends CustomPainter {
  final _DocIconKind kind;
  final Color color;

  const _DocFallbackIconPainter({required this.kind, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, w * 0.095)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (kind) {
      case _DocIconKind.back:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.65, h * 0.22)
            ..lineTo(w * 0.35, h * 0.5)
            ..lineTo(w * 0.65, h * 0.78),
          stroke,
        );
      case _DocIconKind.sidebar:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.16, h * 0.2, w * 0.68, h * 0.6),
            Radius.circular(w * 0.1),
          ),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.42, h * 0.2),
          Offset(w * 0.42, h * 0.8),
          stroke,
        );
      case _DocIconKind.toc:
      case _DocIconKind.menu:
        for (final y in const [0.28, 0.5, 0.72]) {
          canvas.drawLine(
              Offset(w * 0.2, h * y), Offset(w * 0.8, h * y), stroke);
        }
      case _DocIconKind.pages:
        final r = Radius.circular(w * 0.08);
        for (final rect in [
          Rect.fromLTWH(w * 0.16, h * 0.16, w * 0.28, h * 0.28),
          Rect.fromLTWH(w * 0.56, h * 0.16, w * 0.28, h * 0.28),
          Rect.fromLTWH(w * 0.16, h * 0.56, w * 0.28, h * 0.28),
          Rect.fromLTWH(w * 0.56, h * 0.56, w * 0.28, h * 0.28),
        ]) {
          canvas.drawRRect(RRect.fromRectAndRadius(rect, r), stroke);
        }
      case _DocIconKind.search:
        canvas.drawCircle(Offset(w * 0.44, h * 0.44), w * 0.24, stroke);
        canvas.drawLine(
          Offset(w * 0.62, h * 0.62),
          Offset(w * 0.82, h * 0.82),
          stroke,
        );
      case _DocIconKind.open:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.16, h * 0.26, w * 0.68, h * 0.52),
            Radius.circular(w * 0.1),
          ),
          stroke,
        );
      case _DocIconKind.zoomIn:
        canvas.drawCircle(Offset(w * 0.45, h * 0.45), w * 0.25, stroke);
        canvas.drawLine(
            Offset(w * 0.35, h * 0.45), Offset(w * 0.55, h * 0.45), stroke);
        canvas.drawLine(
            Offset(w * 0.45, h * 0.35), Offset(w * 0.45, h * 0.55), stroke);
        canvas.drawLine(
            Offset(w * 0.64, h * 0.64), Offset(w * 0.82, h * 0.82), stroke);
      case _DocIconKind.zoomOut:
        canvas.drawCircle(Offset(w * 0.45, h * 0.45), w * 0.25, stroke);
        canvas.drawLine(
            Offset(w * 0.35, h * 0.45), Offset(w * 0.55, h * 0.45), stroke);
        canvas.drawLine(
            Offset(w * 0.64, h * 0.64), Offset(w * 0.82, h * 0.82), stroke);
      case _DocIconKind.zoomReset:
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.28, stroke);
      case _DocIconKind.close:
        canvas.drawLine(
            Offset(w * 0.25, h * 0.25), Offset(w * 0.75, h * 0.75), stroke);
        canvas.drawLine(
            Offset(w * 0.75, h * 0.25), Offset(w * 0.25, h * 0.75), stroke);
      case _DocIconKind.document:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.22, h * 0.14, w * 0.56, h * 0.72),
            Radius.circular(w * 0.08),
          ),
          stroke,
        );
        canvas.drawLine(
            Offset(w * 0.34, h * 0.38), Offset(w * 0.66, h * 0.38), stroke);
        canvas.drawLine(
            Offset(w * 0.34, h * 0.54), Offset(w * 0.66, h * 0.54), stroke);
        canvas.drawLine(
            Offset(w * 0.34, h * 0.7), Offset(w * 0.54, h * 0.7), stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _DocFallbackIconPainter oldDelegate) {
    return oldDelegate.kind != kind || oldDelegate.color != color;
  }
}
