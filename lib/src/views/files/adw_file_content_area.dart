import 'dart:ui' show PathMetric;

import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/widgets.dart';

import '../../adw_drag_drop.dart';
import '../../adw_portal.dart';
import 'adw_file_dialogs.dart';
import 'adw_file_entry.dart';
import 'adw_file_menus.dart';
import 'adw_file_status_bar.dart';
import 'adw_file_view_config.dart';
import 'adw_file_view_controller.dart';
import 'adw_file_view_scope.dart';

/// Atomic file grid/list content area with drag-and-drop, context menus,
/// error/empty states, and floating selection status bar.
///
/// {@category Universal Views}
class AdwFileContentArea extends StatelessWidget {
  final AdwFileTabState tab;
  final AdwFileViewController? controller;
  final AdwFileViewConfig? config;
  final Widget Function(
    BuildContext context,
    AdwFileTabState tab,
    List<AdwFileEntry> entries,
  )? statusBarBuilder;

  const AdwFileContentArea({
    super.key,
    required this.tab,
    this.controller,
    this.config,
    this.statusBarBuilder,
  });

  void _openEntry(
    BuildContext context,
    AdwFileViewController controller,
    AdwFileViewConfig config,
    AdwFileEntry entry,
  ) {
    if (AdwFileViewController.isTrashPath(tab.currentPath)) {
      return;
    }
    if (entry.isDirectory) {
      final page =
          controller.tabController.pages.cast<AdwTabPage?>().firstWhere(
                (p) => p?.userData == tab,
                orElse: () => null,
              );
      if (page != null) {
        controller.navigateTabTo(page, tab, entry.path);
      }
      return;
    }
    if (config.onFileOpen != null) {
      config.onFileOpen!(context, entry);
      return;
    }
    if (!controller.backend.isVirtual && !kIsWeb) {
      AdwPortal.openUri(
        Uri.file(
          entry.path,
          windows: defaultTargetPlatform == TargetPlatform.windows,
        ).toString(),
      );
    } else {
      controller.showToast(
        config.labels.toastOpenedBuilder?.call(entry.name) ??
            'Opened "${entry.name}"',
      );
    }
  }

  void _promptRename(
    BuildContext context,
    AdwFileViewController controller,
    AdwFileEntry entry,
  ) {
    final config = this.config ??
        AdwFileViewScope.maybeOf(context)?.config ??
        const AdwFileViewConfig();
    final selected = tab.selectedKeys.whereType<String>().toSet();
    final targets = selected.contains(entry.path)
        ? tab.rawEntries.where((e) => selected.contains(e.path)).toList()
        : <AdwFileEntry>[entry];
    if (targets.length <= 1) {
      final existing = {
        for (final e in tab.rawEntries)
          if (e.path != entry.path) e.name,
      };
      Rect? anchorRect = tab.itemViewController.itemGlobalRect(entry.path);
      if (anchorRect == null) {
        final box = context.findRenderObject() as RenderBox?;
        if (box != null && box.hasSize) {
          final center = box.localToGlobal(box.size.center(Offset.zero));
          anchorRect = Rect.fromCenter(center: center, width: 1.0, height: 1.0);
        } else {
          anchorRect = const Rect.fromLTWH(200, 200, 1, 1);
        }
      }
      showAdwRenamePopover(
        context,
        entry: entry,
        existingNames: existing,
        anchorRect: anchorRect,
        onRename: (newName) => controller.renameEntry(entry, newName),
      );
      return;
    }
    showAdwBatchRenameDialog(
      context,
      entries: targets,
      allEntries: tab.rawEntries,
      icons: config.icons,
      labels: config.labels,
      onConfirm: (renames) => controller.renameEntries(renames),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    AdwFileViewController controller,
    AdwFileEntry entry,
  ) async {
    final selected = tab.selectedKeys.whereType<String>().toSet();
    final targets = selected.contains(entry.path)
        ? tab.rawEntries.where((e) => selected.contains(e.path)).toList()
        : <AdwFileEntry>[entry];
    final isInTrash = tab.currentPath == 'trash:///';
    List<AdwFileEntry> remaining = targets;
    if (!isInTrash &&
        !controller.backend.isVirtual &&
        (defaultTargetPlatform == TargetPlatform.linux ||
            defaultTargetPlatform == TargetPlatform.windows)) {
      remaining = await controller.moveEntriesToTrash(targets);
      if (remaining.isEmpty || !context.mounted) return;
    }
    final confirmed = await showAdwDeleteConfirmationDialog(
      context,
      entry: remaining.first,
      entries: remaining,
    );
    if (confirmed == true) {
      await controller.deleteEntries(remaining);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AdwFileViewScope.maybeOf(context);
    final controller = this.controller ?? scope!.controller;
    final config = this.config ?? scope?.config ?? const AdwFileViewConfig();
    final entries = controller.sortedEntries(tab);
    final isInTrash = AdwFileViewController.isTrashPath(tab.currentPath);
    final isMobilePlatform = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);

    final itemView = AdwItemView<AdwFileEntry>(
      controller: tab.itemViewController,
      items: entries,
      itemKey: (entry) => entry.path,
      titleBuilder: (entry) => entry.name,
      subtitleBuilder: (entry) =>
          entry.isDirectory ? null : formatAdwFileSize(entry.sizeBytes),
      iconBuilder: (context, entry, iconSize) =>
          controller.cutItemPaths.contains(entry.path)
              ? _AdwCutFileIcon(
                  size: iconSize,
                  customIcon: config.icons.cutIcon,
                )
              : config.icons.resolveEntryIcon(context, entry, iconSize),
      mode: controller.viewMode,
      zoomLevel: controller.zoomLevel,
      selectedKeys: tab.selectedKeys,
      singleClickActivate: isMobilePlatform,
      onSelectionChanged: (keys) {
        tab.selectedKeys = keys;
        tab.notify();
      },
      onItemActivated: (entry) =>
          _openEntry(context, controller, config, entry),
      onItemDragStart: (config.enableDragAndDrop && !isInTrash)
          ? (entry, globalPos) =>
              controller.startItemDrag(tab, entry, globalPos)
          : null,
      columns: [
        AdwItemViewColumn<AdwFileEntry>(
          label: config.labels.sizeLabel,
          width: 96,
          cellBuilder: (context, entry) => Text(
            entry.isDirectory ? '—' : formatAdwFileSize(entry.sizeBytes),
          ),
        ),
        AdwItemViewColumn<AdwFileEntry>(
          label: config.labels.modifiedLabel,
          width: 140,
          minViewportWidth: 460,
          cellBuilder: (context, entry) => Text(
            formatAdwRelativeModified(entry.modified),
          ),
        ),
      ],
      sortColumnIndex: switch (controller.sortColumn) {
        AdwFileSortColumn.name || AdwFileSortColumn.type => 0,
        AdwFileSortColumn.size => 1,
        AdwFileSortColumn.modified => 2,
      },
      sortAscending: controller.sortAscending,
      onSortChanged: (idx, ascending) {
        final col = switch (idx) {
          1 => AdwFileSortColumn.size,
          2 => AdwFileSortColumn.modified,
          _ => AdwFileSortColumn.name,
        };
        controller.setSort(col, ascending: ascending);
      },
      itemContextMenuBuilder: (menuContext, entry, handle) =>
          buildAdwFileItemContextMenu(
        menuContext,
        controller: controller,
        config: config,
        tab: tab,
        entry: entry,
        handle: handle,
        onOpenEntry: () => _openEntry(context, controller, config, entry),
        onRenameEntry: () => _promptRename(context, controller, entry),
        onDeleteEntry: () => _confirmDelete(context, controller, entry),
        onShowProperties: () => showAdwFilePropertiesDialog(
          context,
          entry: entry,
          backend: controller.backend,
          icons: config.icons,
        ),
      ),
      backgroundContextMenuBuilder: (menuContext, handle) =>
          buildAdwFileBackgroundContextMenu(
        menuContext,
        controller: controller,
        config: config,
        tab: tab,
        entries: entries,
        handle: handle,
        onNewFolder: () async {
          if (isInTrash || !context.mounted) return;
          final existing = {for (final e in tab.rawEntries) e.name};
          final name = await showAdwNewFolderDialog(
            context,
            existingNames: existing,
          );
          if (name != null && name.isNotEmpty) {
            await controller.createFolder(name);
          }
        },
      ),
      emptyState: Center(
        child: AdwStatusPage(
          icon: config.icons.resolveFolder(context, size: 72),
          title: Text(
            tab.filterQuery.isNotEmpty
                ? config.labels.searchEmptyTitle
                : config.labels.emptyFolderTitle,
          ),
          description: Text(
            tab.filterQuery.isNotEmpty
                ? config.labels.searchEmptyDescription
                : config.labels.emptyFolderDescription,
          ),
        ),
      ),
    );

    final bodyStack = Stack(
      children: [
        if (tab.errorMessage != null)
          Center(
            child: AdwStatusPage(
              icon: config.icons.resolveWarning(context, size: 72),
              title: Text(config.labels.unableToOpenFolderTitle),
              description: Text(tab.errorMessage!),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AdwButton.pill(
                    style: AdwButtonStyle.suggested,
                    onPressed: controller.refresh,
                    child: Text(config.labels.retryLabel),
                  ),
                  const SizedBox(width: 12),
                  AdwButton.pill(
                    onPressed: controller.switchToVirtualFallback,
                    child: Text(config.labels.browseVirtualFolderLabel),
                  ),
                ],
              ),
            ),
          )
        else if (tab.loading &&
            (!tab.hasLoadedOnce ||
                tab.currentPath.toLowerCase().startsWith(r'\\wsl.localhost\') ||
                tab.currentPath.toLowerCase().startsWith(r'\\wsl$\')))
          const Center(
            child: AdwSpinner(size: 32),
          )
        else
          itemView,
        if (config.showStatusBar && tab.selectedKeys.isNotEmpty)
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: IgnorePointer(
              child: statusBarBuilder != null
                  ? statusBarBuilder!(context, tab, entries)
                  : AdwFileSelectionStatusBar(
                      tab: tab,
                      entries: entries,
                    ),
            ),
          ),
      ],
    );

    if (!config.enableDragAndDrop) return bodyStack;

    return AdwDropTarget(
      onDragMove: (globalPos) {
        if (isInTrash) return;
        tab.itemViewController.updateDragAutoScroll(globalPos);
        final hitKey =
            tab.itemViewController.itemKeyAtGlobalPosition(globalPos);
        AdwFileEntry? hitFolder;
        if (hitKey is String &&
            !controller.activeDraggedPaths.contains(hitKey)) {
          for (final e in entries) {
            if (e.path == hitKey && e.isDirectory) {
              hitFolder = e;
              break;
            }
          }
        }
        tab.itemViewController.dropTargetKey = hitFolder?.path;
      },
      onDragStateChanged: (over) {
        controller.gridDraggingOver = over;
        if (!over) {
          tab.itemViewController.stopDragAutoScroll();
          if (!controller.pathBarDraggingOver) {
            controller.activeDraggedPaths = const <String>{};
          }
          tab.itemViewController.dropTargetKey = null;
        }
      },
      onDropAt: (files, text, globalPos) {
        tab.itemViewController.stopDragAutoScroll();
        if (isInTrash) {
          controller.handleDrop(
            tab,
            files,
            text,
            targetDir: tab.currentPath,
            targetLabel: config.labels.trashLabel,
          );
          return;
        }
        final hitKey = tab.itemViewController.dropTargetKey ??
            tab.itemViewController.itemKeyAtGlobalPosition(globalPos);
        AdwFileEntry? hitFolder;
        if (hitKey is String &&
            !controller.activeDraggedPaths.contains(hitKey)) {
          for (final e in entries) {
            if (e.path == hitKey && e.isDirectory) {
              hitFolder = e;
              break;
            }
          }
        }
        controller.handleDrop(
          tab,
          files,
          text,
          targetDir: hitFolder?.path ?? tab.currentPath,
          targetLabel: hitFolder?.name ?? tab.folderTitle(controller.backend),
        );
      },
      child: bodyStack,
    );
  }
}

class _AdwCutFileIcon extends StatelessWidget {
  final double size;
  final Widget? customIcon;

  const _AdwCutFileIcon({
    required this.size,
    this.customIcon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final innerSize = size * 0.54;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _AdwCutFramePainter(
          color: theme.colors.windowForeground,
          drawScissors: customIcon == null,
        ),
        child: customIcon == null
            ? null
            : Center(
                child: Opacity(
                  opacity: 0.55,
                  child: SizedBox(
                    width: innerSize,
                    height: innerSize,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: customIcon,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _AdwCutFramePainter extends CustomPainter {
  final Color color;
  final bool drawScissors;

  const _AdwCutFramePainter({
    required this.color,
    required this.drawScissors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final inset = (w * 0.04).clamp(1.0, 4.0);
    final boxRect = Rect.fromLTWH(
      inset,
      inset,
      w - inset * 2,
      h - inset * 2,
    );
    final radius = (w * 0.14).clamp(3.0, 12.0);
    final rrect = RRect.fromRectAndRadius(boxRect, Radius.circular(radius));

    final dashPaint = Paint()
      ..color = color.withValues(alpha: 0.36)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.022).clamp(1.2, 2.2)
      ..strokeCap = StrokeCap.round;

    final fullPath = Path()..addRRect(rrect);
    final dashLen = (w * 0.095).clamp(2.5, 9.0);
    final gapLen = (w * 0.07).clamp(2.0, 6.5);
    for (final PathMetric metric in fullPath.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final end = (distance + dashLen).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), dashPaint);
        distance += dashLen + gapLen;
      }
    }

    if (!drawScissors) return;

    // Draw all scissor strokes opaque inside a single composited layer so
    // stroke intersections never double-blend to a brighter alpha.
    canvas.saveLayer(
      Offset.zero & size,
      Paint()..color = color.withValues(alpha: 0.55),
    );
    final scissorPaint = Paint()
      ..color = color.withValues(alpha: 1.0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.042).clamp(1.4, 4.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final ringRadius = w * 0.088;
    // Upper-left handle ring.
    canvas.drawCircle(Offset(w * 0.355, h * 0.395), ringRadius, scissorPaint);
    // Lower-left handle ring.
    canvas.drawCircle(Offset(w * 0.465, h * 0.675), ringRadius, scissorPaint);

    // Horizontal blade extending straight right from the bottom of the upper ring.
    canvas.drawLine(
      Offset(w * 0.355, h * 0.483),
      Offset(w * 0.725, h * 0.483),
      scissorPaint,
    );

    // Lower segment of the angled blade (from lower ring up to the horizontal bar).
    canvas.drawLine(
      Offset(w * 0.415, h * 0.60),
      Offset(w * 0.495, h * 0.483),
      scissorPaint,
    );

    // Upper segment of the angled blade (above the horizontal bar, up-right).
    canvas.drawLine(
      Offset(w * 0.545, h * 0.415),
      Offset(w * 0.625, h * 0.295),
      scissorPaint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AdwCutFramePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.drawScissors != drawScissors;
}
