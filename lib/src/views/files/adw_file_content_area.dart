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
      AdwPortal.openUri(Uri.file(entry.path).toString());
    } else {
      controller.showToast('Opened "${entry.name}"');
    }
  }

  void _promptRename(
    BuildContext context,
    AdwFileViewController controller,
    AdwFileEntry entry,
  ) {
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
  }

  Future<void> _confirmDelete(
    BuildContext context,
    AdwFileViewController controller,
    AdwFileEntry entry,
  ) async {
    final isInTrash = tab.currentPath == 'trash:///';
    if (!isInTrash &&
        !controller.backend.isVirtual &&
        (defaultTargetPlatform == TargetPlatform.linux ||
            defaultTargetPlatform == TargetPlatform.windows)) {
      final trashed = await controller.moveToTrash(entry);
      if (trashed || !context.mounted) return;
    }
    final confirmed = await showAdwDeleteConfirmationDialog(
      context,
      entry: entry,
    );
    if (confirmed == true) {
      await controller.deleteEntry(entry);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AdwFileViewScope.maybeOf(context);
    final controller = this.controller ?? scope!.controller;
    final config = this.config ?? scope?.config ?? const AdwFileViewConfig();
    final entries = controller.sortedEntries(tab);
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
          config.icons.resolveEntryIcon(context, entry, iconSize),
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
      onItemDragStart: config.enableDragAndDrop
          ? (entry, globalPos) =>
              controller.startItemDrag(tab, entry, globalPos)
          : null,
      columns: [
        AdwItemViewColumn<AdwFileEntry>(
          label: (AdwFileViewScope.maybeOf(context)?.config ??
                  const AdwFileViewConfig())
              .labels
              .sizeLabel,
          width: 96,
          cellBuilder: (context, entry) => Text(
            entry.isDirectory ? '—' : formatAdwFileSize(entry.sizeBytes),
          ),
        ),
        AdwItemViewColumn<AdwFileEntry>(
          label: (AdwFileViewScope.maybeOf(context)?.config ??
                  const AdwFileViewConfig())
              .labels
              .modifiedLabel,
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
          Positioned(
            right: 0,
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
