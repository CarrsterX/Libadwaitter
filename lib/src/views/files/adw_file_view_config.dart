import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_file_entry.dart';

/// Sort column for [AdwFileView].
enum AdwFileSortColumn {
  name,
  size,
  modified,
  type,
}

/// Icon configuration for [AdwFileView] and its atomic sub-widgets.
///
/// Any [Widget] (such as an `Icon` from `adwaitter_icons`, `Icons`, or a
/// custom vector widget) can be supplied. When a field is `null`, a crisp
/// built-in vector fallback is rendered using [AdwTheme].
@immutable
class AdwFileViewIcons {
  final Widget? backIcon;
  final Widget? forwardIcon;
  final Widget? menuIcon;
  final Widget? moreIcon;
  final Widget? searchIcon;
  final Widget? viewGridIcon;
  final Widget? viewListIcon;
  final Widget? folderIcon;
  final Widget? documentIcon;
  final Widget? homeIcon;
  final Widget? phoneIcon;
  final Widget? driveIcon;
  final Widget? checkIcon;
  final Widget? warningIcon;
  final Widget? newTabIcon;
  final Widget? tabsIcon;
  final Widget? closeIcon;
  final Widget? sidebarIcon;
  final Widget? zoomInIcon;
  final Widget? zoomOutIcon;

  /// Optional builder for file/folder icons in the grid, list, and properties.
  final Widget Function(BuildContext context, AdwFileEntry entry, double size)?
      entryIconBuilder;

  const AdwFileViewIcons({
    this.backIcon,
    this.forwardIcon,
    this.menuIcon,
    this.moreIcon,
    this.searchIcon,
    this.viewGridIcon,
    this.viewListIcon,
    this.folderIcon,
    this.documentIcon,
    this.homeIcon,
    this.phoneIcon,
    this.driveIcon,
    this.checkIcon,
    this.warningIcon,
    this.newTabIcon,
    this.tabsIcon,
    this.closeIcon,
    this.sidebarIcon,
    this.zoomInIcon,
    this.zoomOutIcon,
    this.entryIconBuilder,
  });

  Widget resolveBack(BuildContext context) =>
      backIcon ?? _fallback(context, _FileIconKind.back, 16);

  Widget resolveForward(BuildContext context) =>
      forwardIcon ?? _fallback(context, _FileIconKind.forward, 16);

  Widget resolveMenu(BuildContext context) =>
      menuIcon ?? _fallback(context, _FileIconKind.menu, 16);

  Widget resolveMore(BuildContext context) =>
      moreIcon ?? _fallback(context, _FileIconKind.more, 15);

  Widget resolveSearch(BuildContext context) =>
      searchIcon ??
      _SearchFolderIcon(
        size: 19,
        color: AdwTheme.of(context).colors.windowForeground,
      );

  Widget resolveSidebar(BuildContext context) =>
      sidebarIcon ?? _fallback(context, _FileIconKind.list, 16);

  Widget resolveZoomIn(BuildContext context) =>
      zoomInIcon ?? _fallback(context, _FileIconKind.plus, 15);

  Widget resolveZoomOut(BuildContext context) =>
      zoomOutIcon ?? _fallback(context, _FileIconKind.minus, 15);

  Widget resolveViewGrid(BuildContext context) =>
      viewGridIcon ?? _fallback(context, _FileIconKind.grid, 16);

  Widget resolveViewList(BuildContext context) =>
      viewListIcon ?? _fallback(context, _FileIconKind.list, 16);

  Widget resolveFolder(BuildContext context, {double size = 16}) =>
      folderIcon ?? _fallback(context, _FileIconKind.folder, size);

  Widget resolveDocument(BuildContext context, {double size = 16}) =>
      documentIcon ?? _fallback(context, _FileIconKind.document, size);

  Widget resolveHome(BuildContext context, {double size = 15}) =>
      homeIcon ?? _fallback(context, _FileIconKind.home, size);

  Widget resolvePhone(BuildContext context, {double size = 15}) =>
      phoneIcon ?? _fallback(context, _FileIconKind.home, size);

  Widget resolveDrive(BuildContext context, {double size = 15}) =>
      driveIcon ?? _fallback(context, _FileIconKind.drive, size);

  Widget resolveCheck(BuildContext context) =>
      checkIcon ?? _fallback(context, _FileIconKind.check, 15);

  Widget resolveWarning(BuildContext context, {double size = 72}) =>
      warningIcon ?? _fallback(context, _FileIconKind.warning, size);

  Widget resolveNewTab(BuildContext context) =>
      newTabIcon ?? _fallback(context, _FileIconKind.plus, 16);

  Widget resolveTabs(BuildContext context) =>
      tabsIcon ?? _fallback(context, _FileIconKind.tabs, 16);

  Widget resolveClose(BuildContext context) =>
      closeIcon ?? _fallback(context, _FileIconKind.close, 16);

  Widget resolveEntryIcon(
    BuildContext context,
    AdwFileEntry entry,
    double size,
  ) {
    if (entryIconBuilder != null) {
      return entryIconBuilder!(context, entry, size);
    }
    return entry.isDirectory
        ? _fallback(context, _FileIconKind.folder, size)
        : _fallback(context, _FileIconKind.document, size);
  }

  Widget _fallback(BuildContext context, _FileIconKind kind, double size) {
    final theme = AdwTheme.of(context);
    final color = kind == _FileIconKind.folder
        ? theme.colors.accentColor
        : (kind == _FileIconKind.warning
            ? theme.colors.statusIconColor
            : theme.colors.foreground);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _FileFallbackIconPainter(kind: kind, color: color),
      ),
    );
  }
}

enum _FileIconKind {
  back,
  forward,
  menu,
  more,
  search,
  grid,
  list,
  folder,
  document,
  home,
  drive,
  check,
  warning,
  plus,
  minus,
  tabs,
  close,
}

class _FileFallbackIconPainter extends CustomPainter {
  final _FileIconKind kind;
  final Color color;

  const _FileFallbackIconPainter({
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
      ..strokeWidth = (w * 0.1).clamp(1.3, 3.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (kind) {
      case _FileIconKind.back:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.65, h * 0.2)
            ..lineTo(w * 0.35, h * 0.5)
            ..lineTo(w * 0.65, h * 0.8),
          paint,
        );
      case _FileIconKind.forward:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.35, h * 0.2)
            ..lineTo(w * 0.65, h * 0.5)
            ..lineTo(w * 0.35, h * 0.8),
          paint,
        );
      case _FileIconKind.menu:
        for (final y in const [0.28, 0.5, 0.72]) {
          canvas.drawLine(Offset(w * 0.2, h * y), Offset(w * 0.8, h * y), paint);
        }
      case _FileIconKind.more:
        final dotPaint = Paint()..color = color;
        for (final y in const [0.25, 0.5, 0.75]) {
          canvas.drawCircle(Offset(w * 0.5, h * y), w * 0.08, dotPaint);
        }
      case _FileIconKind.search:
        canvas.drawCircle(Offset(w * 0.44, h * 0.44), w * 0.26, paint);
        canvas.drawLine(
          Offset(w * 0.64, h * 0.64),
          Offset(w * 0.84, h * 0.84),
          paint,
        );
      case _FileIconKind.grid:
        for (final x in const [0.2, 0.56]) {
          for (final y in const [0.2, 0.56]) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(w * x, h * y, w * 0.24, h * 0.24),
                Radius.circular(w * 0.04),
              ),
              paint,
            );
          }
        }
      case _FileIconKind.list:
        for (final y in const [0.28, 0.5, 0.72]) {
          canvas.drawLine(
            Offset(w * 0.2, h * y),
            Offset(w * 0.8, h * y),
            paint,
          );
        }
      case _FileIconKind.folder:
        final fill = Paint()..color = color.withValues(alpha: 0.88);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.1, h * 0.26, w * 0.8, h * 0.58),
            Radius.circular(w * 0.08),
          ),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.1, h * 0.16, w * 0.36, h * 0.18),
            Radius.circular(w * 0.06),
          ),
          fill,
        );
      case _FileIconKind.document:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.2, h * 0.12, w * 0.6, h * 0.76),
            Radius.circular(w * 0.06),
          ),
          paint,
        );
      case _FileIconKind.home:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.16, h * 0.5)
            ..lineTo(w * 0.5, h * 0.2)
            ..lineTo(w * 0.84, h * 0.5)
            ..moveTo(w * 0.26, h * 0.44)
            ..lineTo(w * 0.26, h * 0.82)
            ..lineTo(w * 0.74, h * 0.82)
            ..lineTo(w * 0.74, h * 0.44),
          paint,
        );
      case _FileIconKind.drive:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.16, h * 0.26, w * 0.68, h * 0.48),
            Radius.circular(w * 0.08),
          ),
          paint,
        );
      case _FileIconKind.check:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.2, h * 0.54)
            ..lineTo(w * 0.42, h * 0.76)
            ..lineTo(w * 0.82, h * 0.28),
          paint,
        );
      case _FileIconKind.warning:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.5, h * 0.16)
            ..lineTo(w * 0.86, h * 0.82)
            ..lineTo(w * 0.14, h * 0.82)
            ..close(),
          paint,
        );
        canvas.drawLine(Offset(w * 0.5, h * 0.4), Offset(w * 0.5, h * 0.6), paint);
        canvas.drawCircle(Offset(w * 0.5, h * 0.72), w * 0.025, paint);
      case _FileIconKind.plus:
        canvas.drawLine(Offset(w * 0.5, h * 0.22), Offset(w * 0.5, h * 0.78), paint);
        canvas.drawLine(Offset(w * 0.22, h * 0.5), Offset(w * 0.78, h * 0.5), paint);
      case _FileIconKind.minus:
        canvas.drawLine(Offset(w * 0.22, h * 0.5), Offset(w * 0.78, h * 0.5), paint);
      case _FileIconKind.tabs:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.18, h * 0.22, w * 0.64, h * 0.56),
            Radius.circular(w * 0.08),
          ),
          paint,
        );
      case _FileIconKind.close:
        canvas.drawLine(Offset(w * 0.25, h * 0.25), Offset(w * 0.75, h * 0.75), paint);
        canvas.drawLine(Offset(w * 0.75, h * 0.25), Offset(w * 0.25, h * 0.75), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _FileFallbackIconPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}

class _SearchFolderIcon extends StatelessWidget {
  final double size;
  final Color color;

  const _SearchFolderIcon({
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _SearchFolderIconPainter(color: color),
      ),
    );
  }
}

class _SearchFolderIconPainter extends CustomPainter {
  final Color color;

  const _SearchFolderIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 16.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final folder = Path()
      ..moveTo(7.1 * s, 12.8 * s)
      ..lineTo(3.0 * s, 12.8 * s)
      ..quadraticBezierTo(2.0 * s, 12.8 * s, 2.0 * s, 11.8 * s)
      ..lineTo(2.0 * s, 3.8 * s)
      ..quadraticBezierTo(2.0 * s, 2.8 * s, 3.0 * s, 2.8 * s)
      ..lineTo(6.2 * s, 2.8 * s)
      ..lineTo(7.7 * s, 4.4 * s)
      ..lineTo(12.8 * s, 4.4 * s)
      ..quadraticBezierTo(13.8 * s, 4.4 * s, 13.8 * s, 5.4 * s)
      ..lineTo(13.8 * s, 7.6 * s);
    canvas.drawPath(folder, paint);

    canvas.drawCircle(Offset(10.7 * s, 10.5 * s), 2.35 * s, paint);
    canvas.drawLine(
      Offset(12.4 * s, 12.2 * s),
      Offset(14.3 * s, 14.1 * s),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _SearchFolderIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Configuration for [AdwFileView] and its atomic sub-widgets.
@immutable
class AdwFileViewConfig {
  final AdwItemViewMode initialMode;
  final AdwItemZoomLevel initialZoomLevel;
  final AdwFileSortColumn initialSortColumn;
  final bool initialSortAscending;
  final bool initialShowHidden;
  final bool showHeaderBar;
  final bool isHeaderFlat;
  final bool showStatusBar;
  final bool showVirtualModeBanner;
  final bool? showWindowControls;
  final bool enableTabs;
  final bool enableDragAndDrop;
  final bool enableDirectoryWatcher;
  final bool enableSearch;
  final bool enableLocationEditing;
  final bool enableNewFolder;
  final bool enableNewDocument;
  final bool enableRename;
  final bool enableDelete;
  final bool enableImportExport;
  final bool enableProperties;
  final String searchPlaceholder;
  final String untitledDocumentName;
  final AdwFileViewIcons icons;
  final void Function(BuildContext context, AdwFileEntry entry)? onFileOpen;
  final List<Widget> Function(
    BuildContext context,
    AdwFileEntry entry,
    AdwPopoverHandle handle,
  )? extraItemMenuItems;
  final List<Widget> Function(
    BuildContext context,
    AdwPopoverHandle handle,
  )? extraBackgroundMenuItems;
  final List<Widget> Function(
    BuildContext context,
    AdwPopoverHandle handle,
  )? extraFolderMenuItems;

  const AdwFileViewConfig({
    this.initialMode = AdwItemViewMode.grid,
    this.initialZoomLevel = AdwItemZoomLevel.medium,
    this.initialSortColumn = AdwFileSortColumn.name,
    this.initialSortAscending = true,
    this.initialShowHidden = false,
    this.showHeaderBar = true,
    this.isHeaderFlat = true,
    this.showStatusBar = true,
    this.showVirtualModeBanner = true,
    this.showWindowControls,
    this.enableTabs = true,
    this.enableDragAndDrop = true,
    this.enableDirectoryWatcher = true,
    this.enableSearch = true,
    this.enableLocationEditing = true,
    this.enableNewFolder = true,
    this.enableNewDocument = true,
    this.enableRename = true,
    this.enableDelete = true,
    this.enableImportExport = true,
    this.enableProperties = true,
    this.searchPlaceholder = 'Search current folder…',
    this.untitledDocumentName = 'Untitled Document',
    this.icons = const AdwFileViewIcons(),
    this.onFileOpen,
    this.extraItemMenuItems,
    this.extraBackgroundMenuItems,
    this.extraFolderMenuItems,
  });

  AdwFileViewConfig copyWith({
    AdwItemViewMode? initialMode,
    AdwItemZoomLevel? initialZoomLevel,
    AdwFileSortColumn? initialSortColumn,
    bool? initialSortAscending,
    bool? initialShowHidden,
    bool? showHeaderBar,
    bool? isHeaderFlat,
    bool? showStatusBar,
    bool? showVirtualModeBanner,
    bool? showWindowControls,
    bool? enableTabs,
    bool? enableDragAndDrop,
    bool? enableDirectoryWatcher,
    bool? enableSearch,
    bool? enableLocationEditing,
    bool? enableNewFolder,
    bool? enableNewDocument,
    bool? enableRename,
    bool? enableDelete,
    bool? enableImportExport,
    bool? enableProperties,
    String? searchPlaceholder,
    String? untitledDocumentName,
    AdwFileViewIcons? icons,
    void Function(BuildContext context, AdwFileEntry entry)? onFileOpen,
    List<Widget> Function(
      BuildContext context,
      AdwFileEntry entry,
      AdwPopoverHandle handle,
    )? extraItemMenuItems,
    List<Widget> Function(
      BuildContext context,
      AdwPopoverHandle handle,
    )? extraBackgroundMenuItems,
    List<Widget> Function(
      BuildContext context,
      AdwPopoverHandle handle,
    )? extraFolderMenuItems,
  }) {
    return AdwFileViewConfig(
      initialMode: initialMode ?? this.initialMode,
      initialZoomLevel: initialZoomLevel ?? this.initialZoomLevel,
      initialSortColumn: initialSortColumn ?? this.initialSortColumn,
      initialSortAscending: initialSortAscending ?? this.initialSortAscending,
      initialShowHidden: initialShowHidden ?? this.initialShowHidden,
      showHeaderBar: showHeaderBar ?? this.showHeaderBar,
      isHeaderFlat: isHeaderFlat ?? this.isHeaderFlat,
      showStatusBar: showStatusBar ?? this.showStatusBar,
      showVirtualModeBanner:
          showVirtualModeBanner ?? this.showVirtualModeBanner,
      showWindowControls: showWindowControls ?? this.showWindowControls,
      enableTabs: enableTabs ?? this.enableTabs,
      enableDragAndDrop: enableDragAndDrop ?? this.enableDragAndDrop,
      enableDirectoryWatcher:
          enableDirectoryWatcher ?? this.enableDirectoryWatcher,
      enableSearch: enableSearch ?? this.enableSearch,
      enableLocationEditing:
          enableLocationEditing ?? this.enableLocationEditing,
      enableNewFolder: enableNewFolder ?? this.enableNewFolder,
      enableNewDocument: enableNewDocument ?? this.enableNewDocument,
      enableRename: enableRename ?? this.enableRename,
      enableDelete: enableDelete ?? this.enableDelete,
      enableImportExport: enableImportExport ?? this.enableImportExport,
      enableProperties: enableProperties ?? this.enableProperties,
      searchPlaceholder: searchPlaceholder ?? this.searchPlaceholder,
      untitledDocumentName: untitledDocumentName ?? this.untitledDocumentName,
      icons: icons ?? this.icons,
      onFileOpen: onFileOpen ?? this.onFileOpen,
      extraItemMenuItems: extraItemMenuItems ?? this.extraItemMenuItems,
      extraBackgroundMenuItems:
          extraBackgroundMenuItems ?? this.extraBackgroundMenuItems,
      extraFolderMenuItems: extraFolderMenuItems ?? this.extraFolderMenuItems,
    );
  }
}
