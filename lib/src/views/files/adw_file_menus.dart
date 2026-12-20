import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import '../../adw_portal.dart';
import 'adw_file_dialogs.dart';
import 'adw_file_entry.dart';
import 'adw_file_view_config.dart';
import 'adw_file_view_controller.dart';

/// Shows the primary 3-line menu popover anchored to [anchorKey].
void showAdwFilePrimaryMenu(
  BuildContext context, {
  required GlobalKey anchorKey,
  required AdwFileViewController controller,
  required AdwFileViewConfig config,
}) {
  final box = anchorKey.currentContext?.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return;
  final anchorRect = box.localToGlobal(Offset.zero) & box.size;

  showAdwPopover(
    context: context,
    anchorRect: anchorRect,
    owner: anchorKey,
    parentAnchor: AdwPopoverAnchor.bottom,
    childAnchor: AdwPopoverAnchor.top,
    offset: const Offset(0, 4),
    constraints: const BoxConstraints(minWidth: 220, maxWidth: 250),
    builder: (popoverContext, handle) {
      final theme = AdwTheme.of(popoverContext);
      final shortcutStyle = theme.typography.body.copyWith(
        color: theme.colors.secondaryForeground,
        fontSize: 13.0,
      );
      return AdwPopoverSurface(
        arrowSide: AdwPopoverArrowSide.top,
        child: SizedBox(
          width: 220,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (config.enableTabs) ...[
                AdwPopoverMenuItem(
                  label: config.labels.newTabLabel,
                  trailing: Text('Ctrl+T', style: shortcutStyle),
                  onTap: () {
                    handle.dismiss();
                    controller.openNewTab();
                  },
                ),
                AdwPopoverMenuItem(
                  label: config.labels.showAllTabsLabel,
                  trailing: Text('Shift+Ctrl+O', style: shortcutStyle),
                  onTap: () {
                    handle.dismiss();
                    controller.showAllTabs();
                  },
                ),
              ],
              if (config.extraMenuItems != null) ...[
                if (config.enableTabs) const AdwPopoverDivider(),
                ...config.extraMenuItems!(
                  popoverContext,
                  controller,
                  handle,
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// Shows the folder actions popover anchored to [anchorKey].
void showAdwFileFolderMenu(
  BuildContext context, {
  required GlobalKey anchorKey,
  required AdwFileViewController controller,
  required AdwFileViewConfig config,
}) {
  final box = anchorKey.currentContext?.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return;
  final anchorRect = box.localToGlobal(Offset.zero) & box.size;
  final theme = AdwTheme.of(context);
  final shortcutStyle = theme.typography.caption.copyWith(
    color: theme.colors.secondaryForeground,
  );
  final tab = controller.activeTab;
  if (tab == null) return;

  showAdwPopover(
    context: context,
    anchorRect: anchorRect,
    owner: anchorKey,
    parentAnchor: AdwPopoverAnchor.bottom,
    childAnchor: AdwPopoverAnchor.top,
    offset: const Offset(0, 4),
    constraints: const BoxConstraints(minWidth: 235, maxWidth: 270),
    builder: (popoverContext, handle) => AdwPopoverSurface(
      arrowSide: AdwPopoverArrowSide.top,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: SizedBox(
          width: 245,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (config.enableNewFolder)
                AdwPopoverMenuItem(
                  label: config.labels.newFolderLabel,
                  trailing: Text('Shift+Ctrl+N', style: shortcutStyle),
                  onTap: () async {
                    handle.dismiss();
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
              if (config.enableNewDocument)
                AdwPopoverMenuItem(
                  label: config.labels.newDocumentLabel,
                  onTap: () {
                    handle.dismiss();
                    controller.createNewDocument();
                  },
                ),
              if (config.enableImportExport) ...[
                AdwPopoverMenuItem(
                  label: config.labels.importFilesLabel,
                  onTap: () {
                    handle.dismiss();
                    controller.importFilesWithPicker();
                  },
                ),
                if (!controller.backend.isVirtual)
                  AdwPopoverMenuItem(
                    label: config.labels.openFolderLabel,
                    onTap: () {
                      handle.dismiss();
                      controller.openFolderWithPicker();
                    },
                  ),
              ],
              if (!controller.backend.isVirtual)
                AdwPopoverMenuItem(
                  label: config.labels.openWithLabel,
                  onTap: () {
                    handle.dismiss();
                    AdwPortal.share(
                      title: tab.folderTitle(controller.backend),
                      filePaths: [tab.currentPath],
                    );
                  },
                ),
              if (config.extraFolderMenuItems != null)
                ...config.extraFolderMenuItems!(popoverContext, handle),
              const AdwPopoverDivider(),
              AdwPopoverMenuItem(
                label: config.labels.reloadLabel,
                trailing: Text('F5', style: shortcutStyle),
                onTap: () {
                  handle.dismiss();
                  controller.refresh();
                },
              ),
              AdwPopoverMenuItem(
                label: config.labels.showHiddenLabel,
                trailing: controller.showHidden
                    ? config.icons.resolveCheck(popoverContext)
                    : null,
                onTap: () {
                  handle.dismiss();
                  controller.toggleShowHidden();
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Builds the Nautilus-style view options popover (zoom, sort, hidden files).
Widget buildAdwFileViewOptionsMenu(
  BuildContext popoverContext,
  AdwPopoverHandle handle, {
  required AdwFileViewController controller,
  required AdwFileViewConfig config,
}) {
  final theme = AdwTheme.of(popoverContext);
  final shortcutStyle = theme.typography.body.copyWith(
    color: theme.colors.secondaryForeground,
    fontSize: 13.0,
  );

  bool isSortSelected(AdwFileSortColumn col, bool asc) =>
      controller.sortColumn == col && controller.sortAscending == asc;

  return StatefulBuilder(
    builder: (context, setMenuState) => AdwPopoverSurface(
      arrowSide: AdwPopoverArrowSide.none,
      child: SizedBox(
        width: 230,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(
                children: [
                  Text(config.labels.iconSizeLabel,
                      style: theme.typography.body),
                  const Spacer(),
                  AdwButton.flat(
                    width: 28,
                    height: 28,
                    padding: EdgeInsets.zero,
                    onPressed: controller.zoomLevel.canZoomOut
                        ? () {
                            controller.zoomOut();
                            setMenuState(() {});
                          }
                        : null,
                    child: config.icons.resolveZoomOut(context),
                  ),
                  const SizedBox(width: 2),
                  AdwButton.flat(
                    width: 28,
                    height: 28,
                    padding: EdgeInsets.zero,
                    onPressed: controller.zoomLevel.canZoomIn
                        ? () {
                            controller.zoomIn();
                            setMenuState(() {});
                          }
                        : null,
                    child: config.icons.resolveZoomIn(context),
                  ),
                ],
              ),
            ),
            const AdwPopoverDivider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
              child: Text(
                config.labels.sortLabel,
                style: theme.typography.captionHeading.copyWith(
                  color: theme.colors.secondaryForeground,
                ),
              ),
            ),
            for (final (col, asc, label) in [
              (AdwFileSortColumn.name, true, 'A-Z'),
              (AdwFileSortColumn.name, false, 'Z-A'),
              (
                AdwFileSortColumn.modified,
                false,
                config.labels.lastModifiedLabel
              ),
              (
                AdwFileSortColumn.modified,
                true,
                config.labels.firstModifiedLabel
              ),
              (AdwFileSortColumn.size, false, config.labels.sizeLabel),
              (AdwFileSortColumn.type, true, config.labels.typeLabel),
            ])
              AdwPopoverRadioItem(
                label: label,
                selected: isSortSelected(col, asc),
                onTap: () {
                  controller.setSort(col, ascending: asc);
                  handle.dismiss();
                },
              ),
            const AdwPopoverDivider(),
            AdwPopoverMenuItem(
              label: config.labels.showHiddenLabel,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (controller.showHidden) ...[
                    config.icons.resolveCheck(popoverContext),
                    const SizedBox(width: 8),
                  ],
                  Text('Ctrl+H', style: shortcutStyle),
                ],
              ),
              onTap: () {
                controller.toggleShowHidden();
                handle.dismiss();
              },
            ),
          ],
        ),
      ),
    ),
  );
}

/// Builds context menu items for a right-clicked / long-pressed [entry].
List<Widget> buildAdwFileItemContextMenu(
  BuildContext context, {
  required AdwFileViewController controller,
  required AdwFileViewConfig config,
  required AdwFileTabState tab,
  required AdwFileEntry entry,
  required AdwPopoverHandle handle,
  required VoidCallback onOpenEntry,
  required VoidCallback onRenameEntry,
  required VoidCallback onDeleteEntry,
  required VoidCallback onShowProperties,
}) {
  final isInTrash = tab.currentPath == 'trash:///';
  if (isInTrash) {
    return [
      AdwPopoverMenuItem(
        label: config.labels.restoreFromTrashLabel,
        onTap: () {
          handle.dismiss();
          final selected = tab.selectedKeys.whereType<String>().toSet();
          final targets = selected.contains(entry.path)
              ? tab.rawEntries.where((e) => selected.contains(e.path)).toList()
              : <AdwFileEntry>[entry];
          for (final target in targets) {
            controller.restoreFromTrash(target);
          }
        },
      ),
      if (config.enableProperties) ...[
        const AdwPopoverDivider(),
        AdwPopoverMenuItem(
          label: config.labels.propertiesLabel,
          onTap: () {
            handle.dismiss();
            onShowProperties();
          },
        ),
      ],
      if (config.enableDelete) ...[
        const AdwPopoverDivider(),
        AdwPopoverMenuItem(
          label: config.labels.deleteLabel,
          onTap: () {
            handle.dismiss();
            onDeleteEntry();
          },
        ),
      ],
    ];
  }
  return [
    AdwPopoverMenuItem(
      label: config.labels.openLabel,
      onTap: () {
        handle.dismiss();
        onOpenEntry();
      },
    ),
    if (entry.isDirectory && config.enableTabs)
      AdwPopoverMenuItem(
        label: config.labels.openInNewTabLabel,
        onTap: () {
          handle.dismiss();
          controller.openNewTab(entry.path);
        },
      ),
    const AdwPopoverDivider(),
    AdwPopoverMenuItem(
      label: config.labels.cutLabel,
      onTap: () {
        handle.dismiss();
        final selected = tab.selectedKeys.whereType<String>().toList();
        final paths =
            selected.contains(entry.path) ? selected : <String>[entry.path];
        controller.cutPaths(paths);
      },
    ),
    AdwPopoverMenuItem(
      label: config.labels.copyLabel,
      onTap: () {
        handle.dismiss();
        final selected = tab.selectedKeys.whereType<String>().toList();
        final paths =
            selected.contains(entry.path) ? selected : <String>[entry.path];
        controller.copyPaths(paths);
      },
    ),
    const AdwPopoverDivider(),
    if (config.enableRename)
      AdwPopoverMenuItem(
        label: config.labels.renameLabel,
        onTap: () {
          handle.dismiss();
          onRenameEntry();
        },
      ),
    if (!entry.isDirectory && config.enableImportExport)
      AdwPopoverMenuItem(
        label: config.labels.exportLabel,
        onTap: () {
          handle.dismiss();
          controller.exportFileWithPicker(entry);
        },
      ),
    if (config.enableProperties)
      AdwPopoverMenuItem(
        label: config.labels.propertiesLabel,
        onTap: () {
          handle.dismiss();
          onShowProperties();
        },
      ),
    if (config.extraItemMenuItems != null)
      ...config.extraItemMenuItems!(context, entry, handle),
    if (config.enableDelete) ...[
      const AdwPopoverDivider(),
      AdwPopoverMenuItem(
        label: config.labels.deleteLabel,
        onTap: () {
          handle.dismiss();
          onDeleteEntry();
        },
      ),
    ],
  ];
}

/// Builds context menu items for empty folder background space.
List<Widget> buildAdwFileBackgroundContextMenu(
  BuildContext context, {
  required AdwFileViewController controller,
  required AdwFileViewConfig config,
  required AdwFileTabState tab,
  required List<AdwFileEntry> entries,
  required AdwPopoverHandle handle,
  required VoidCallback onNewFolder,
}) {
  return [
    if (config.enableNewFolder)
      AdwPopoverMenuItem(
        label: config.labels.newFolderLabel,
        onTap: () {
          handle.dismiss();
          onNewFolder();
        },
      ),
    if (config.enableNewDocument)
      AdwPopoverMenuItem(
        label: config.labels.newDocumentLabel,
        onTap: () {
          handle.dismiss();
          controller.createNewDocument();
        },
      ),
    if (config.enableImportExport)
      AdwPopoverMenuItem(
        label: config.labels.importFilesLabel,
        onTap: () {
          handle.dismiss();
          controller.importFilesWithPicker();
        },
      ),
    AdwPopoverMenuItem(
      label: config.labels.pasteLabel,
      onTap: () {
        handle.dismiss();
        controller.pasteIntoCurrentFolder();
      },
    ),
    const AdwPopoverDivider(),
    AdwPopoverMenuItem(
      label: config.labels.reloadLabel,
      onTap: () {
        handle.dismiss();
        controller.refresh();
      },
    ),
    AdwPopoverMenuItem(
      label: config.labels.selectAllLabel,
      onTap: () {
        handle.dismiss();
        tab.selectedKeys = {for (final e in entries) e.path};
        tab.notify();
      },
    ),
    if (config.extraBackgroundMenuItems != null)
      ...config.extraBackgroundMenuItems!(context, handle),
  ];
}
