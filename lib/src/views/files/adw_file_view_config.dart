import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import '../../adw_icon_bridge.dart';
import 'adw_file_entry.dart';
import 'adw_file_view_controller.dart';

/// Sort column for [AdwFileView].
enum AdwFileSortColumn {
  name,
  size,
  modified,
  type,
}

/// Controls how discovered desktop system actions (e.g. GNOME Nautilus scripts,
/// KDE KIO Service Menus) are surfaced inside [AdwFileView] context menus.
enum AdwFileSystemMenuMode {
  /// Do not automatically show discovered system actions in menus.
  none,

  /// Group discovered system actions under a collapsible "System Actions" section.
  submenu,

  /// Show discovered system actions directly inline in the context menu.
  inline,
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
  final Widget? usbIcon;
  final Widget? ejectIcon;
  final Widget? opticalIcon;
  final Widget? networkIcon;
  final Widget? refreshIcon;
  final Widget? trashIcon;
  final Widget? trashFullIcon;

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
    this.usbIcon,
    this.ejectIcon,
    this.opticalIcon,
    this.networkIcon,
    this.refreshIcon,
    this.trashIcon,
    this.trashFullIcon,
    this.entryIconBuilder,
  });

  AdwFileViewIcons copyWith({
    Widget? backIcon,
    Widget? forwardIcon,
    Widget? menuIcon,
    Widget? moreIcon,
    Widget? searchIcon,
    Widget? viewGridIcon,
    Widget? viewListIcon,
    Widget? folderIcon,
    Widget? documentIcon,
    Widget? homeIcon,
    Widget? phoneIcon,
    Widget? driveIcon,
    Widget? checkIcon,
    Widget? warningIcon,
    Widget? newTabIcon,
    Widget? tabsIcon,
    Widget? closeIcon,
    Widget? sidebarIcon,
    Widget? zoomInIcon,
    Widget? zoomOutIcon,
    Widget? usbIcon,
    Widget? ejectIcon,
    Widget? opticalIcon,
    Widget? networkIcon,
    Widget? refreshIcon,
    Widget? trashIcon,
    Widget? trashFullIcon,
    Widget Function(BuildContext context, AdwFileEntry entry, double size)?
        entryIconBuilder,
  }) {
    return AdwFileViewIcons(
      backIcon: backIcon ?? this.backIcon,
      forwardIcon: forwardIcon ?? this.forwardIcon,
      menuIcon: menuIcon ?? this.menuIcon,
      moreIcon: moreIcon ?? this.moreIcon,
      searchIcon: searchIcon ?? this.searchIcon,
      viewGridIcon: viewGridIcon ?? this.viewGridIcon,
      viewListIcon: viewListIcon ?? this.viewListIcon,
      folderIcon: folderIcon ?? this.folderIcon,
      documentIcon: documentIcon ?? this.documentIcon,
      homeIcon: homeIcon ?? this.homeIcon,
      phoneIcon: phoneIcon ?? this.phoneIcon,
      driveIcon: driveIcon ?? this.driveIcon,
      checkIcon: checkIcon ?? this.checkIcon,
      warningIcon: warningIcon ?? this.warningIcon,
      newTabIcon: newTabIcon ?? this.newTabIcon,
      tabsIcon: tabsIcon ?? this.tabsIcon,
      closeIcon: closeIcon ?? this.closeIcon,
      sidebarIcon: sidebarIcon ?? this.sidebarIcon,
      zoomInIcon: zoomInIcon ?? this.zoomInIcon,
      zoomOutIcon: zoomOutIcon ?? this.zoomOutIcon,
      usbIcon: usbIcon ?? this.usbIcon,
      ejectIcon: ejectIcon ?? this.ejectIcon,
      opticalIcon: opticalIcon ?? this.opticalIcon,
      networkIcon: networkIcon ?? this.networkIcon,
      refreshIcon: refreshIcon ?? this.refreshIcon,
      trashIcon: trashIcon ?? this.trashIcon,
      trashFullIcon: trashFullIcon ?? this.trashFullIcon,
      entryIconBuilder: entryIconBuilder ?? this.entryIconBuilder,
    );
  }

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
      sidebarIcon ?? _fallback(context, _FileIconKind.sidebar, 16);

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

  Widget resolveUsb(BuildContext context, {double size = 15}) =>
      usbIcon ?? _fallback(context, _FileIconKind.usb, size);

  Widget resolveEject(BuildContext context, {double size = 14}) =>
      ejectIcon ?? _fallback(context, _FileIconKind.eject, size);

  Widget resolveOptical(BuildContext context, {double size = 15}) =>
      opticalIcon ?? _fallback(context, _FileIconKind.optical, size);

  Widget resolveNetwork(BuildContext context, {double size = 15}) =>
      networkIcon ?? _fallback(context, _FileIconKind.network, size);

  Widget resolveRefresh(BuildContext context, {double size = 15}) =>
      refreshIcon ?? _fallback(context, _FileIconKind.refresh, size);

  Widget resolveTrash(
    BuildContext context, {
    bool full = false,
    double size = 15,
  }) =>
      full
          ? (trashFullIcon ?? _fallback(context, _FileIconKind.trashFull, size))
          : (trashIcon ?? _fallback(context, _FileIconKind.trash, size));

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
    final fallback = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _FileFallbackIconPainter(kind: kind, color: color),
      ),
    );
    final xdgName = switch (kind) {
      _FileIconKind.back => 'go-previous-symbolic',
      _FileIconKind.forward => 'go-next-symbolic',
      _FileIconKind.menu => 'open-menu-symbolic',
      _FileIconKind.more => 'view-more-symbolic',
      _FileIconKind.search => 'edit-find-symbolic',
      _FileIconKind.grid => 'view-grid-symbolic',
      _FileIconKind.list => 'view-list-symbolic',
      _FileIconKind.folder => 'folder-symbolic',
      _FileIconKind.document => 'text-x-generic-symbolic',
      _FileIconKind.home => 'user-home-symbolic',
      _FileIconKind.drive => 'drive-harddisk-symbolic',
      _FileIconKind.check => 'object-select-symbolic',
      _FileIconKind.warning => 'dialog-warning-symbolic',
      _FileIconKind.plus => 'zoom-in-symbolic',
      _FileIconKind.minus => 'zoom-out-symbolic',
      _FileIconKind.tabs => 'tab-new-symbolic',
      _FileIconKind.close => 'window-close-symbolic',
      _FileIconKind.sidebar => 'sidebar-show-symbolic',
      _FileIconKind.usb => 'drive-removable-media-symbolic',
      _FileIconKind.eject => 'media-eject-symbolic',
      _FileIconKind.optical => 'drive-optical-symbolic',
      _FileIconKind.network => 'network-server-symbolic',
      _FileIconKind.refresh => 'view-refresh-symbolic',
      _FileIconKind.trash => 'user-trash-symbolic',
      _FileIconKind.trashFull => 'user-trash-full-symbolic',
    };
    return AdwIconBridge.resolveByXdgName(
      context,
      xdgName,
      size: size,
      color: color,
      fallback: fallback,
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
  sidebar,
  usb,
  eject,
  optical,
  network,
  refresh,
  trash,
  trashFull,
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
          canvas.drawLine(
              Offset(w * 0.2, h * y), Offset(w * 0.8, h * y), paint);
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
        canvas.drawLine(
            Offset(w * 0.5, h * 0.4), Offset(w * 0.5, h * 0.6), paint);
        canvas.drawCircle(Offset(w * 0.5, h * 0.72), w * 0.025, paint);
      case _FileIconKind.plus:
        canvas.drawLine(
            Offset(w * 0.5, h * 0.22), Offset(w * 0.5, h * 0.78), paint);
        canvas.drawLine(
            Offset(w * 0.22, h * 0.5), Offset(w * 0.78, h * 0.5), paint);
      case _FileIconKind.minus:
        canvas.drawLine(
            Offset(w * 0.22, h * 0.5), Offset(w * 0.78, h * 0.5), paint);
      case _FileIconKind.tabs:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.18, h * 0.22, w * 0.64, h * 0.56),
            Radius.circular(w * 0.08),
          ),
          paint,
        );
      case _FileIconKind.close:
        canvas.drawLine(
            Offset(w * 0.25, h * 0.25), Offset(w * 0.75, h * 0.75), paint);
        canvas.drawLine(
            Offset(w * 0.75, h * 0.25), Offset(w * 0.25, h * 0.75), paint);
      case _FileIconKind.sidebar:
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
      case _FileIconKind.usb:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.28, h * 0.34, w * 0.44, h * 0.5),
            Radius.circular(w * 0.08),
          ),
          paint,
        );
        canvas.drawRect(
          Rect.fromLTWH(w * 0.36, h * 0.14, w * 0.28, h * 0.2),
          paint,
        );
      case _FileIconKind.eject:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.2, h * 0.56)
            ..lineTo(w * 0.5, h * 0.22)
            ..lineTo(w * 0.8, h * 0.56)
            ..close(),
          paint,
        );
        canvas.drawLine(
          Offset(w * 0.2, h * 0.76),
          Offset(w * 0.8, h * 0.76),
          paint,
        );
      case _FileIconKind.optical:
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.34, paint);
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.1, paint);
      case _FileIconKind.network:
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.34, paint);
        canvas.drawLine(
            Offset(w * 0.16, h * 0.5), Offset(w * 0.84, h * 0.5), paint);
        canvas.drawLine(
            Offset(w * 0.5, h * 0.16), Offset(w * 0.5, h * 0.84), paint);
      case _FileIconKind.refresh:
        canvas.drawArc(
          Rect.fromLTWH(w * 0.18, h * 0.18, w * 0.64, h * 0.64),
          -0.4,
          4.7,
          false,
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.74, h * 0.14)
            ..lineTo(w * 0.82, h * 0.36)
            ..lineTo(w * 0.58, h * 0.36),
          paint,
        );
      case _FileIconKind.trash:
      case _FileIconKind.trashFull:
        canvas.drawLine(
          Offset(w * 0.2, h * 0.28),
          Offset(w * 0.8, h * 0.28),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.38, h * 0.28)
            ..lineTo(w * 0.42, h * 0.16)
            ..lineTo(w * 0.58, h * 0.16)
            ..lineTo(w * 0.62, h * 0.28),
          paint,
        );
        final body = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.26, h * 0.28, w * 0.48, h * 0.56),
          Radius.circular(w * 0.08),
        );
        if (kind == _FileIconKind.trashFull) {
          canvas.drawRRect(
            body,
            Paint()
              ..color = color
              ..style = PaintingStyle.fill,
          );
        } else {
          canvas.drawRRect(body, paint);
        }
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

/// Configurable UI labels for [AdwFileView] and its sub-widgets.
@immutable
class AdwFileViewLabels {
  final String defaultTitle;
  final String emptyFolderTitle;
  final String emptyFolderDescription;
  final String searchEmptyTitle;
  final String searchEmptyDescription;
  final String newFolderLabel;
  final String newDocumentLabel;
  final String renameLabel;
  final String deleteLabel;
  final String propertiesLabel;
  final String showHiddenLabel;
  final String cancelLabel;
  final String createLabel;
  final String saveLabel;
  final String iconSizeLabel;
  final String sortLabel;
  final String openLabel;
  final String openInNewTabLabel;
  final String exportLabel;
  final String shareLabel;
  final String selectAllLabel;
  final String copyLabel;
  final String cutLabel;
  final String pasteLabel;
  final String placesLabel;
  final String trashLabel;
  final String restoreFromTrashLabel;
  final String emptyTrashLabel;
  final String emptyTrashDialogTitle;
  final String emptyTrashDialogBody;
  final String sizeLabel;
  final String modifiedLabel;
  final String newFolderTitle;
  final String renameTitle;
  final String unableToOpenFolderTitle;
  final String retryLabel;
  final String browseVirtualFolderLabel;
  final String folderNameLabel;
  final String typeLabel;
  final String contentsLabel;
  final String parentFolderLabel;
  final String newTabLabel;
  final String showAllTabsLabel;
  final String importFilesLabel;
  final String openFolderLabel;
  final String openWithLabel;
  final String reloadLabel;
  final String lastModifiedLabel;
  final String firstModifiedLabel;
  final String internalStorageLabel;
  final String limitedStorageBannerTitle;
  final String limitedStorageBannerAction;
  final String systemActionsLabel;
  final String openInTerminalLabel;
  final String showInFileManagerLabel;
  final String loadingActionsLabel;
  final String noAppsAvailableLabel;
  final String noSystemActionsLabel;
  final String Function(int count)? tabCountLabelBuilder;

  const AdwFileViewLabels({
    this.defaultTitle = 'Files',
    this.emptyFolderTitle = 'Folder is Empty',
    this.emptyFolderDescription = 'There are no items in this folder',
    this.searchEmptyTitle = 'No Results Found',
    this.searchEmptyDescription = 'Try a different search',
    this.newFolderLabel = 'New Folder…',
    this.newDocumentLabel = 'New Document',
    this.renameLabel = 'Rename…',
    this.deleteLabel = 'Delete',
    this.propertiesLabel = 'Properties',
    this.showHiddenLabel = 'Show Hidden Files',
    this.cancelLabel = 'Cancel',
    this.createLabel = 'Create',
    this.saveLabel = 'Save',
    this.iconSizeLabel = 'Icon Size',
    this.sortLabel = 'Sort',
    this.openLabel = 'Open',
    this.openInNewTabLabel = 'Open in New Tab',
    this.exportLabel = 'Export…',
    this.shareLabel = 'Share…',
    this.selectAllLabel = 'Select All',
    this.copyLabel = 'Copy',
    this.cutLabel = 'Cut',
    this.pasteLabel = 'Paste',
    this.placesLabel = 'Places',
    this.trashLabel = 'Trash',
    this.restoreFromTrashLabel = 'Restore from Trash',
    this.emptyTrashLabel = 'Empty Trash',
    this.emptyTrashDialogTitle = 'Empty Trash?',
    this.emptyTrashDialogBody =
        'All items in the Trash will be permanently deleted.',
    this.sizeLabel = 'Size',
    this.modifiedLabel = 'Modified',
    this.newFolderTitle = 'New Folder',
    this.renameTitle = 'Rename',
    this.unableToOpenFolderTitle = 'Unable to Open Folder',
    this.retryLabel = 'Retry',
    this.browseVirtualFolderLabel = 'Browse Virtual Folder',
    this.folderNameLabel = 'Folder Name',
    this.typeLabel = 'Type',
    this.contentsLabel = 'Contents',
    this.parentFolderLabel = 'Parent Folder',
    this.newTabLabel = 'New Tab',
    this.showAllTabsLabel = 'Show All Tabs',
    this.importFilesLabel = 'Import Files…',
    this.openFolderLabel = 'Open Folder…',
    this.openWithLabel = 'Open With…',
    this.reloadLabel = 'Reload',
    this.lastModifiedLabel = 'Last Modified',
    this.firstModifiedLabel = 'First Modified',
    this.internalStorageLabel = 'Internal Storage',
    this.limitedStorageBannerTitle =
        'Limited storage access — only folders are visible',
    this.limitedStorageBannerAction = 'Grant Access',
    this.systemActionsLabel = 'System Actions',
    this.openInTerminalLabel = 'Open in Terminal',
    this.showInFileManagerLabel = 'Show in File Manager',
    this.loadingActionsLabel = 'Loading…',
    this.noAppsAvailableLabel = 'No applications found',
    this.noSystemActionsLabel = 'No actions found',
    this.tabCountLabelBuilder,
  });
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
  final bool showSidebar;
  final bool enableStorageVolumes;
  final bool showVolumeCapacity;
  final bool showVolumeSpaceBar;
  final double? sidebarWidth;
  final double minSidebarWidth;
  final double maxSidebarWidth;
  final double sidebarWidthFraction;
  final double sidebarCollapseBreakpoint;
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
  final bool enableShare;
  final bool enableProperties;
  final AdwFileSystemMenuMode systemMenuMode;
  final bool enableOpenWithSystem;
  final bool enableOpenInTerminal;
  final bool enableShowInFileManager;
  final String searchPlaceholder;
  final String untitledDocumentName;
  final AdwFileViewLabels labels;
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
  final List<Widget> Function(
    BuildContext context,
    AdwFileViewController controller,
    AdwPopoverHandle handle,
  )? extraMenuItems;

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
    this.showSidebar = true,
    this.enableStorageVolumes = true,
    this.showVolumeCapacity = false,
    this.showVolumeSpaceBar = false,
    this.sidebarWidth,
    this.minSidebarWidth = 180.0,
    this.maxSidebarWidth = 280.0,
    this.sidebarWidthFraction = 0.25,
    this.sidebarCollapseBreakpoint = 600.0,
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
    this.enableShare = true,
    this.enableProperties = true,
    this.systemMenuMode = AdwFileSystemMenuMode.submenu,
    this.enableOpenWithSystem = true,
    this.enableOpenInTerminal = true,
    this.enableShowInFileManager = true,
    this.searchPlaceholder = 'Search current folder…',
    this.untitledDocumentName = 'Untitled Document',
    this.labels = const AdwFileViewLabels(),
    this.icons = const AdwFileViewIcons(),
    this.onFileOpen,
    this.extraItemMenuItems,
    this.extraBackgroundMenuItems,
    this.extraFolderMenuItems,
    this.extraMenuItems,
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
    bool? showSidebar,
    bool? enableStorageVolumes,
    bool? showVolumeCapacity,
    bool? showVolumeSpaceBar,
    double? sidebarWidth,
    double? minSidebarWidth,
    double? maxSidebarWidth,
    double? sidebarWidthFraction,
    double? sidebarCollapseBreakpoint,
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
    bool? enableShare,
    bool? enableProperties,
    AdwFileSystemMenuMode? systemMenuMode,
    bool? enableOpenWithSystem,
    bool? enableOpenInTerminal,
    bool? enableShowInFileManager,
    String? searchPlaceholder,
    String? untitledDocumentName,
    AdwFileViewLabels? labels,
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
    List<Widget> Function(
      BuildContext context,
      AdwFileViewController controller,
      AdwPopoverHandle handle,
    )? extraMenuItems,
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
      showSidebar: showSidebar ?? this.showSidebar,
      enableStorageVolumes: enableStorageVolumes ?? this.enableStorageVolumes,
      showVolumeCapacity: showVolumeCapacity ?? this.showVolumeCapacity,
      showVolumeSpaceBar: showVolumeSpaceBar ?? this.showVolumeSpaceBar,
      sidebarWidth: sidebarWidth ?? this.sidebarWidth,
      minSidebarWidth: minSidebarWidth ?? this.minSidebarWidth,
      maxSidebarWidth: maxSidebarWidth ?? this.maxSidebarWidth,
      sidebarWidthFraction: sidebarWidthFraction ?? this.sidebarWidthFraction,
      sidebarCollapseBreakpoint:
          sidebarCollapseBreakpoint ?? this.sidebarCollapseBreakpoint,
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
      enableShare: enableShare ?? this.enableShare,
      enableProperties: enableProperties ?? this.enableProperties,
      systemMenuMode: systemMenuMode ?? this.systemMenuMode,
      enableOpenWithSystem: enableOpenWithSystem ?? this.enableOpenWithSystem,
      enableOpenInTerminal: enableOpenInTerminal ?? this.enableOpenInTerminal,
      enableShowInFileManager:
          enableShowInFileManager ?? this.enableShowInFileManager,
      searchPlaceholder: searchPlaceholder ?? this.searchPlaceholder,
      untitledDocumentName: untitledDocumentName ?? this.untitledDocumentName,
      labels: labels ?? this.labels,
      icons: icons ?? this.icons,
      onFileOpen: onFileOpen ?? this.onFileOpen,
      extraItemMenuItems: extraItemMenuItems ?? this.extraItemMenuItems,
      extraBackgroundMenuItems:
          extraBackgroundMenuItems ?? this.extraBackgroundMenuItems,
      extraFolderMenuItems: extraFolderMenuItems ?? this.extraFolderMenuItems,
      extraMenuItems: extraMenuItems ?? this.extraMenuItems,
    );
  }
}
