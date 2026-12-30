import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../adw_file_actions.dart';
import '../../adw_portal.dart';
import '../../adw_storage.dart';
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
        color: theme.colors.popoverForeground.withValues(
          alpha: theme.colors.isHighContrast ? 0.90 : 0.55,
        ),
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
                  trailing: Text(adwFormatShortcut('T'), style: shortcutStyle),
                  onTap: () {
                    handle.dismiss();
                    controller.openNewTab();
                  },
                ),
                AdwPopoverMenuItem(
                  label: config.labels.showAllTabsLabel,
                  trailing: Text(
                    adwFormatShortcut('O', shift: true),
                    style: shortcutStyle,
                  ),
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
  final shortcutStyle = theme.typography.body.copyWith(
    color: theme.colors.popoverForeground.withValues(
      alpha: theme.colors.isHighContrast ? 0.90 : 0.55,
    ),
  );
  final tab = controller.activeTab;
  if (tab == null) return;
  final isInTrash = AdwFileViewController.isTrashPath(tab.currentPath);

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
              if (!isInTrash && config.enableNewFolder)
                AdwPopoverMenuItem(
                  label: config.labels.newFolderLabel,
                  trailing: Text(
                    adwFormatShortcut('N', shift: true),
                    style: shortcutStyle,
                  ),
                  onTap: () async {
                    handle.dismiss();
                    if (!context.mounted) return;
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
              if (!isInTrash && config.enableNewDocument)
                AdwPopoverMenuItem(
                  label: config.labels.newDocumentLabel,
                  onTap: () {
                    handle.dismiss();
                    controller.createNewDocument();
                  },
                ),
              if (!isInTrash && config.enableImportExport) ...[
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
              if (!isInTrash &&
                  !controller.backend.isVirtual &&
                  config.enableOpenInTerminal &&
                  AdwFileActions.isSupported)
                AdwPopoverMenuItem(
                  label: config.labels.openInTerminalLabel,
                  onTap: () {
                    handle.dismiss();
                    AdwFileActions.openInTerminal(tab.currentPath);
                  },
                ),
              if (!isInTrash &&
                  !controller.backend.isVirtual &&
                  config.enableShowInFileManager &&
                  AdwFileActions.isSupported)
                AdwPopoverMenuItem(
                  label: config.labels.showInFileManagerLabel,
                  onTap: () {
                    handle.dismiss();
                    AdwFileActions.revealInFileManager(tab.currentPath);
                  },
                ),
              if (!isInTrash &&
                  !controller.backend.isVirtual &&
                  config.enableOpenWithSystem &&
                  AdwFileActions.isSupported)
                AdwPopoverMenuItem(
                  label: config.labels.openWithLabel,
                  onTap: () {
                    handle.dismiss();
                    AdwFileActions.showOpenWithDialog([tab.currentPath]);
                  },
                ),
              if (config.extraFolderMenuItems != null)
                ...config.extraFolderMenuItems!(popoverContext, handle),
              if (!isInTrash || config.extraFolderMenuItems != null)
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
    color: theme.colors.popoverForeground.withValues(
      alpha: theme.colors.isHighContrast ? 0.90 : 0.55,
    ),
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
                  Text(adwFormatShortcut('H'), style: shortcutStyle),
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
    final selected = tab.selectedKeys.whereType<String>().toSet();
    final targets = selected.contains(entry.path)
        ? tab.rawEntries.where((e) => selected.contains(e.path)).toList()
        : <AdwFileEntry>[entry];
    final isMultiTrash = targets.length > 1;
    return [
      AdwPopoverMenuItem(
        label: config.labels.restoreFromTrashLabel,
        onTap: () {
          handle.dismiss();
          controller.restoreEntriesFromTrash(targets);
        },
      ),
      if (config.enableProperties && !isMultiTrash) ...[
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
  final selectedPaths = () {
    final selected = tab.selectedKeys.whereType<String>().toList();
    return selected.contains(entry.path) ? selected : <String>[entry.path];
  }();
  final isMultiSelection = selectedPaths.length > 1;
  final showNativeActions =
      !controller.backend.isVirtual && AdwFileActions.isSupported;
  final supportsNativeShare = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.windows);
  final shareFilePaths = () {
    if (!supportsNativeShare ||
        controller.backend.isVirtual ||
        !config.enableShare) {
      return const <String>[];
    }
    final selected = tab.selectedKeys.whereType<String>().toSet();
    final targets = selected.contains(entry.path)
        ? tab.rawEntries.where((e) => selected.contains(e.path)).toList()
        : <AdwFileEntry>[entry];
    return targets.where((e) => !e.isDirectory).map((e) => e.path).toList();
  }();

  final bool hasTopSection =
      !isMultiSelection || (showNativeActions && config.enableOpenWithSystem);
  final bool hasMiddleSection = config.enableRename ||
      (!isMultiSelection &&
          ((!entry.isDirectory && config.enableImportExport) ||
              config.enableProperties)) ||
      shareFilePaths.isNotEmpty ||
      (showNativeActions &&
          config.systemMenuMode != AdwFileSystemMenuMode.none) ||
      config.extraItemMenuItems != null;

  final rootItems = <Widget>[
    if (!isMultiSelection &&
        showNativeActions &&
        !entry.isDirectory &&
        config.enableRunExecutable)
      _AdwOpenOrRunMenuItem(
        path: entry.path,
        openLabel: config.labels.openLabel,
        runLabel: config.labels.runLabel,
        runAsAdminLabel: config.labels.runAsAdminLabel,
        runInTerminalLabel: config.labels.runInTerminalLabel,
        runInTerminalAsAdminLabel: config.labels.runInTerminalAsAdminLabel,
        onOpen: onOpenEntry,
        handle: handle,
      )
    else if (!isMultiSelection)
      AdwPopoverMenuItem(
        label: config.labels.openLabel,
        onTap: () {
          handle.dismiss();
          onOpenEntry();
        },
      ),
    if (showNativeActions && config.enableOpenWithSystem)
      AdwPopoverMenuItem(
        label: config.labels.openWithLabel,
        onTap: () {
          handle.dismiss();
          AdwFileActions.showOpenWithDialog(selectedPaths);
        },
      ),
    if (!isMultiSelection && entry.isDirectory && config.enableTabs)
      AdwPopoverMenuItem(
        label: config.labels.openInNewTabLabel,
        onTap: () {
          handle.dismiss();
          controller.openNewTab(entry.path);
        },
      ),
    if (!isMultiSelection &&
        showNativeActions &&
        entry.isDirectory &&
        config.enableOpenInTerminal)
      AdwPopoverMenuItem(
        label: config.labels.openInTerminalLabel,
        onTap: () {
          handle.dismiss();
          AdwFileActions.openInTerminal(entry.path);
        },
      ),
    if (!isMultiSelection &&
        showNativeActions &&
        config.enableShowInFileManager)
      AdwPopoverMenuItem(
        label: config.labels.showInFileManagerLabel,
        onTap: () {
          handle.dismiss();
          AdwFileActions.revealInFileManager(entry.path);
        },
      ),
    if (!isMultiSelection && showNativeActions)
      AdwPopoverMenuItem(
        label: config.labels.createShortcutLabel,
        onTap: () async {
          handle.dismiss();
          final created = await AdwFileActions.createShortcut(entry.path);
          if (created != null) {
            controller.refresh();
          }
        },
      ),
    if (hasTopSection) const AdwPopoverDivider(),
    AdwPopoverMenuItem(
      label: config.labels.cutLabel,
      onTap: () {
        handle.dismiss();
        controller.cutPaths(selectedPaths);
      },
    ),
    AdwPopoverMenuItem(
      label: config.labels.copyLabel,
      onTap: () {
        handle.dismiss();
        controller.copyPaths(selectedPaths);
      },
    ),
    if (hasMiddleSection) const AdwPopoverDivider(),
    if (config.enableRename)
      AdwPopoverMenuItem(
        label: config.labels.renameLabel,
        onTap: () {
          handle.dismiss();
          onRenameEntry();
        },
      ),
    if (!isMultiSelection && !entry.isDirectory && config.enableImportExport)
      AdwPopoverMenuItem(
        label: config.labels.exportLabel,
        onTap: () {
          handle.dismiss();
          controller.exportFileWithPicker(entry);
        },
      ),
    if (shareFilePaths.isNotEmpty)
      AdwPopoverMenuItem(
        label: config.labels.shareLabel,
        onTap: () {
          handle.dismiss();
          AdwPortal.share(
            title: shareFilePaths.length == 1
                ? entry.name
                : '${shareFilePaths.length} items',
            filePaths: shareFilePaths,
          );
        },
      ),
    if (!isMultiSelection && config.enableProperties)
      AdwPopoverMenuItem(
        label: config.labels.propertiesLabel,
        onTap: () {
          handle.dismiss();
          onShowProperties();
        },
      ),
    if (showNativeActions &&
        config.systemMenuMode != AdwFileSystemMenuMode.none)
      _AdwSystemActionsSection(
        paths: selectedPaths,
        currentDirectory: tab.currentPath,
        isBackground: false,
        mode: config.systemMenuMode,
        label: config.labels.systemActionsLabel,
        loadingLabel: config.labels.loadingActionsLabel,
        emptyLabel: config.labels.noSystemActionsLabel,
        handle: handle,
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

  return [
    AdwDrilldownMenu(rootItems: rootItems),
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
  final isInTrash = AdwFileViewController.isTrashPath(tab.currentPath);
  if (isInTrash) {
    final trashItems = <Widget>[
      AdwPopoverMenuItem(
        label: config.labels.reloadLabel,
        onTap: () {
          handle.dismiss();
          controller.refresh();
        },
      ),
      if (entries.isNotEmpty)
        AdwPopoverMenuItem(
          label: config.labels.selectAllLabel,
          onTap: () {
            handle.dismiss();
            tab.selectedKeys = {for (final e in entries) e.path};
            tab.notify();
          },
        ),
      if (!controller.backend.isVirtual && controller.trashHasItems) ...[
        const AdwPopoverDivider(),
        AdwPopoverMenuItem(
          label: config.labels.emptyTrashLabel,
          onTap: () async {
            handle.dismiss();
            if (!context.mounted) return;
            final confirmed =
                await showAdwEmptyTrashConfirmationDialog(context);
            if (confirmed == true) {
              await controller.emptyTrash();
            }
          },
        ),
      ],
    ];
    return [
      AdwDrilldownMenu(rootItems: trashItems),
    ];
  }
  final showNativeActions =
      !controller.backend.isVirtual && AdwFileActions.isSupported;
  final rootItems = <Widget>[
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
    if (showNativeActions && config.enableOpenInTerminal)
      AdwPopoverMenuItem(
        label: config.labels.openInTerminalLabel,
        onTap: () {
          handle.dismiss();
          AdwFileActions.openInTerminal(tab.currentPath);
        },
      ),
    if (showNativeActions &&
        config.systemMenuMode != AdwFileSystemMenuMode.none)
      _AdwSystemActionsSection(
        paths: [tab.currentPath],
        currentDirectory: tab.currentPath,
        isBackground: true,
        mode: config.systemMenuMode,
        label: config.labels.systemActionsLabel,
        loadingLabel: config.labels.loadingActionsLabel,
        emptyLabel: config.labels.noSystemActionsLabel,
        handle: handle,
      ),
    if (config.extraBackgroundMenuItems != null)
      ...config.extraBackgroundMenuItems!(context, handle),
  ];

  return [
    AdwDrilldownMenu(rootItems: rootItems),
  ];
}

/// Builds context menu items for a sidebar [place] (Places section).
List<Widget> buildAdwFilePlaceContextMenu(
  BuildContext context, {
  required AdwFileViewController controller,
  required AdwFileViewConfig config,
  required AdwFilePlace place,
  required String displayLabel,
  required AdwPopoverHandle handle,
  required VoidCallback onOpen,
  VoidCallback? onRename,
  VoidCallback? onRemove,
  VoidCallback? onShowProperties,
}) {
  final isTrash = place.kind == AdwFilePlaceKind.trash;
  final showOpenInTerminal = !isTrash &&
      !controller.backend.isVirtual &&
      config.enableOpenInTerminal &&
      AdwFileActions.isSupported;
  final canRename = config.enableRename &&
      onRename != null &&
      place.kind != AdwFilePlaceKind.home &&
      place.kind != AdwFilePlaceKind.drive &&
      place.kind != AdwFilePlaceKind.trash;
  final canRemove = place.isBookmark && onRemove != null;
  final showEmptyTrash = isTrash && !controller.backend.isVirtual;
  final showProperties = !isTrash &&
      !controller.backend.isVirtual &&
      config.enableProperties &&
      onShowProperties != null;

  final hasMiddleSection =
      showOpenInTerminal || canRename || canRemove || showEmptyTrash;

  return [
    AdwPopoverMenuItem(
      label: config.labels.openLabel,
      onTap: () {
        handle.dismiss();
        onOpen();
      },
    ),
    if (config.enableTabs)
      AdwPopoverMenuItem(
        label: config.labels.openInNewTabLabel,
        onTap: () {
          handle.dismiss();
          controller.openNewTab(place.path);
        },
      ),
    if (hasMiddleSection) const AdwPopoverDivider(),
    if (showOpenInTerminal)
      AdwPopoverMenuItem(
        label: config.labels.openInTerminalLabel,
        onTap: () {
          handle.dismiss();
          AdwFileActions.openInTerminal(place.path);
        },
      ),
    if (canRename)
      AdwPopoverMenuItem(
        label: config.labels.renameLabel,
        onTap: () {
          handle.dismiss();
          onRename();
        },
      ),
    if (canRemove)
      AdwPopoverMenuItem(
        label: config.labels.removeLabel,
        onTap: () {
          handle.dismiss();
          onRemove();
        },
      ),
    if (showEmptyTrash)
      AdwPopoverMenuItem(
        label: config.labels.emptyTrashLabel,
        enabled: controller.trashHasItems,
        onTap: controller.trashHasItems
            ? () async {
                handle.dismiss();
                if (!context.mounted) return;
                final confirmed =
                    await showAdwEmptyTrashConfirmationDialog(context);
                if (confirmed == true) {
                  await controller.emptyTrash();
                }
              }
            : null,
      ),
    if (showProperties) ...[
      const AdwPopoverDivider(),
      AdwPopoverMenuItem(
        label: config.labels.propertiesLabel,
        onTap: () {
          handle.dismiss();
          onShowProperties();
        },
      ),
    ],
  ];
}

/// Builds context menu items for a sidebar storage [volume] (Devices section).
List<Widget> buildAdwFileVolumeContextMenu(
  BuildContext context, {
  required AdwFileViewController controller,
  required AdwFileViewConfig config,
  required AdwStorageVolume volume,
  required AdwPopoverHandle handle,
  required VoidCallback onOpen,
  VoidCallback? onShowProperties,
}) {
  final mountPoint = volume.mountPoint;
  final hasMountPoint = mountPoint != null && mountPoint.isNotEmpty;
  final showMount = !volume.isMounted && volume.canMount;
  final showUnmount = volume.isMounted && volume.canUnmount;
  final showEject = volume.canEject;
  final showOpenInTerminal = volume.isMounted &&
      hasMountPoint &&
      !controller.backend.isVirtual &&
      config.enableOpenInTerminal &&
      AdwFileActions.isSupported;
  final showProperties = volume.isMounted &&
      hasMountPoint &&
      !controller.backend.isVirtual &&
      config.enableProperties &&
      onShowProperties != null;

  final hasActionSection =
      showMount || showUnmount || showEject || showOpenInTerminal;

  return [
    AdwPopoverMenuItem(
      label: config.labels.openLabel,
      onTap: () {
        handle.dismiss();
        onOpen();
      },
    ),
    if (config.enableTabs && hasMountPoint)
      AdwPopoverMenuItem(
        label: config.labels.openInNewTabLabel,
        onTap: () {
          handle.dismiss();
          controller.openNewTab(mountPoint);
        },
      ),
    if (hasActionSection) const AdwPopoverDivider(),
    if (showMount)
      AdwPopoverMenuItem(
        label: config.labels.mountLabel,
        onTap: () {
          handle.dismiss();
          controller.mountAndOpenVolume(volume);
        },
      ),
    if (showUnmount)
      AdwPopoverMenuItem(
        label: config.labels.unmountLabel,
        onTap: () {
          handle.dismiss();
          controller.unmountVolume(volume);
        },
      ),
    if (showEject)
      AdwPopoverMenuItem(
        label: config.labels.ejectLabel,
        onTap: () {
          handle.dismiss();
          controller.ejectVolume(volume);
        },
      ),
    if (showOpenInTerminal)
      AdwPopoverMenuItem(
        label: config.labels.openInTerminalLabel,
        onTap: () {
          handle.dismiss();
          AdwFileActions.openInTerminal(mountPoint);
        },
      ),
    if (showProperties) ...[
      const AdwPopoverDivider(),
      AdwPopoverMenuItem(
        label: config.labels.propertiesLabel,
        onTap: () {
          handle.dismiss();
          onShowProperties();
        },
      ),
    ],
  ];
}

class _AdwSystemActionsSection extends StatefulWidget {
  final List<String> paths;
  final String currentDirectory;
  final bool isBackground;
  final AdwFileSystemMenuMode mode;
  final String label;
  final String loadingLabel;
  final String emptyLabel;
  final AdwPopoverHandle handle;

  const _AdwSystemActionsSection({
    required this.paths,
    required this.currentDirectory,
    required this.isBackground,
    required this.mode,
    required this.label,
    required this.loadingLabel,
    required this.emptyLabel,
    required this.handle,
  });

  @override
  State<_AdwSystemActionsSection> createState() =>
      _AdwSystemActionsSectionState();
}

class _AdwSystemActionsSectionState extends State<_AdwSystemActionsSection> {
  List<AdwFileSystemAction>? _actions;
  Future<List<AdwFileSystemAction>>? _inFlight;

  @override
  void initState() {
    super.initState();
    _ensureLoaded();
  }

  Future<List<AdwFileSystemAction>> _ensureLoaded() {
    final existing = _actions;
    if (existing != null) return Future.value(existing);
    final pending = _inFlight;
    if (pending != null) return pending;
    final future = AdwFileActions.getSystemActions(
      widget.paths,
      isBackground: widget.isBackground,
    ).then((actions) {
      if (mounted) {
        setState(() {
          _actions = actions;
          _inFlight = null;
        });
      }
      return actions;
    }).catchError((Object _) {
      if (mounted) {
        setState(() {
          _actions = const <AdwFileSystemAction>[];
          _inFlight = null;
        });
      }
      return const <AdwFileSystemAction>[];
    });
    _inFlight = future;
    return future;
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    if (widget.mode == AdwFileSystemMenuMode.inline) {
      final actions = _actions;
      if (actions == null || actions.isEmpty) {
        return const SizedBox.shrink();
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AdwPopoverDivider(),
          ..._buildSystemActionRows(
            context,
            actions,
            widget.paths,
            widget.currentDirectory,
            widget.handle,
          ),
        ],
      );
    }

    final actions = _actions;
    if (actions == null || actions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AdwPopoverDivider(),
        AdwPopoverMenuItem(
          label: widget.label,
          trailing: SizedBox(
            width: 16,
            height: 16,
            child: CustomPaint(
              painter: AdwChevronPainter(
                direction: AdwGlyphDirection.right,
                color: theme.colors.secondaryForeground,
              ),
            ),
          ),
          onTap: () {
            final drilldown = AdwDrilldownMenuScope.maybeOf(context);
            if (drilldown == null) return;
            final future = _ensureLoaded();
            drilldown.push(
              widget.label,
              (_) => _AdwSystemActionsPage(
                actionsFuture: future,
                initialActions: _actions,
                paths: widget.paths,
                currentDirectory: widget.currentDirectory,
                loadingLabel: widget.loadingLabel,
                emptyLabel: widget.emptyLabel,
                handle: widget.handle,
              ),
            );
          },
        ),
      ],
    );
  }
}

List<Widget> _buildSystemActionRows(
  BuildContext context,
  List<AdwFileSystemAction> actions,
  List<String> paths,
  String currentDirectory,
  AdwPopoverHandle handle,
) {
  final theme = AdwTheme.of(context);
  final ungrouped = <AdwFileSystemAction>[];
  final grouped = <String, List<AdwFileSystemAction>>{};
  for (final action in actions) {
    if (action.group.isEmpty) {
      ungrouped.add(action);
    } else {
      grouped.putIfAbsent(action.group, () => []).add(action);
    }
  }

  return [
    for (final entry in grouped.entries)
      AdwPopoverMenuItem(
        label: entry.key,
        trailing: SizedBox(
          width: 16,
          height: 16,
          child: CustomPaint(
            painter: AdwChevronPainter(
              direction: AdwGlyphDirection.right,
              color: theme.colors.secondaryForeground,
            ),
          ),
        ),
        onTap: () {
          final drilldown = AdwDrilldownMenuScope.maybeOf(context);
          if (drilldown == null) return;
          drilldown.push(
            entry.key,
            (_) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final action in entry.value)
                  AdwPopoverMenuItem(
                    label: action.label,
                    onTap: () {
                      handle.dismiss();
                      AdwFileActions.runSystemAction(
                        action,
                        paths,
                        currentDirectory: currentDirectory,
                      );
                    },
                  ),
              ],
            ),
          );
        },
      ),
    for (final action in ungrouped)
      AdwPopoverMenuItem(
        label: action.label,
        onTap: () {
          handle.dismiss();
          AdwFileActions.runSystemAction(
            action,
            paths,
            currentDirectory: currentDirectory,
          );
        },
      ),
  ];
}

class _AdwSystemActionsPage extends StatefulWidget {
  final Future<List<AdwFileSystemAction>> actionsFuture;
  final List<AdwFileSystemAction>? initialActions;
  final List<String> paths;
  final String currentDirectory;
  final String loadingLabel;
  final String emptyLabel;
  final AdwPopoverHandle handle;

  const _AdwSystemActionsPage({
    required this.actionsFuture,
    required this.initialActions,
    required this.paths,
    required this.currentDirectory,
    required this.loadingLabel,
    required this.emptyLabel,
    required this.handle,
  });

  @override
  State<_AdwSystemActionsPage> createState() => _AdwSystemActionsPageState();
}

class _AdwSystemActionsPageState extends State<_AdwSystemActionsPage> {
  List<AdwFileSystemAction>? _actions;

  @override
  void initState() {
    super.initState();
    _actions = widget.initialActions;
    if (_actions == null) {
      widget.actionsFuture.then((actions) {
        if (!mounted) return;
        setState(() => _actions = actions);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final actions = _actions;
    if (actions == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Text(
          widget.loadingLabel,
          style: theme.typography.caption.copyWith(
            color: theme.colors.secondaryForeground,
          ),
        ),
      );
    }
    if (actions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Text(
          widget.emptyLabel,
          style: theme.typography.caption.copyWith(
            color: theme.colors.secondaryForeground,
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _buildSystemActionRows(
        context,
        actions,
        widget.paths,
        widget.currentDirectory,
        widget.handle,
      ),
    );
  }
}

bool _isKnownWindowsExecutablePath(String path) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) {
    return false;
  }
  final lower = path.toLowerCase();
  const exts = <String>[
    '.exe',
    '.com',
    '.bat',
    '.cmd',
    '.msi',
    '.ps1',
    '.vbs',
    '.js',
    '.wsf',
    '.msc',
    '.scr',
  ];
  for (final ext in exts) {
    if (lower.endsWith(ext)) return true;
  }
  return false;
}

class _AdwOpenOrRunMenuItem extends StatefulWidget {
  final String path;
  final String openLabel;
  final String runLabel;
  final String runAsAdminLabel;
  final String runInTerminalLabel;
  final String runInTerminalAsAdminLabel;
  final VoidCallback onOpen;
  final AdwPopoverHandle handle;

  const _AdwOpenOrRunMenuItem({
    required this.path,
    required this.openLabel,
    required this.runLabel,
    required this.runAsAdminLabel,
    required this.runInTerminalLabel,
    required this.runInTerminalAsAdminLabel,
    required this.onOpen,
    required this.handle,
  });

  @override
  State<_AdwOpenOrRunMenuItem> createState() => _AdwOpenOrRunMenuItemState();
}

class _AdwOpenOrRunMenuItemState extends State<_AdwOpenOrRunMenuItem> {
  late bool _isExecutable;
  bool _elevationSupported = false;

  @override
  void initState() {
    super.initState();
    _isExecutable = _isKnownWindowsExecutablePath(widget.path);
    _check();
  }

  Future<void> _check() async {
    final exec = await AdwFileActions.isExecutable(widget.path);
    var elevationOk = false;
    if (exec) {
      final support = await AdwPortal.checkElevationSupport();
      elevationOk = support.isGranted && support.value == true;
    }
    if (!mounted) return;
    if (exec != _isExecutable || elevationOk != _elevationSupported) {
      setState(() {
        _isExecutable = exec;
        _elevationSupported = elevationOk;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isExecutable) {
      return AdwPopoverMenuItem(
        label: widget.openLabel,
        onTap: () {
          widget.handle.dismiss();
          widget.onOpen();
        },
      );
    }
    final theme = AdwTheme.of(context);
    return AdwPopoverMenuItem(
      label: widget.runLabel,
      trailing: SizedBox(
        width: 16,
        height: 16,
        child: CustomPaint(
          painter: AdwChevronPainter(
            direction: AdwGlyphDirection.right,
            color: theme.colors.secondaryForeground,
          ),
        ),
      ),
      onTap: () {
        final drilldown = AdwDrilldownMenuScope.maybeOf(context);
        if (drilldown == null) return;
        drilldown.push(
          widget.runLabel,
          (_) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AdwPopoverMenuItem(
                label: widget.runLabel,
                onTap: () {
                  widget.handle.dismiss();
                  AdwFileActions.runExecutable(widget.path);
                },
              ),
              if (_elevationSupported)
                AdwPopoverMenuItem(
                  label: widget.runAsAdminLabel,
                  onTap: () {
                    widget.handle.dismiss();
                    AdwFileActions.runExecutable(widget.path, asAdmin: true);
                  },
                ),
              AdwPopoverMenuItem(
                label: widget.runInTerminalLabel,
                onTap: () {
                  widget.handle.dismiss();
                  AdwFileActions.runExecutable(widget.path, inTerminal: true);
                },
              ),
              if (_elevationSupported)
                AdwPopoverMenuItem(
                  label: widget.runInTerminalAsAdminLabel,
                  onTap: () {
                    widget.handle.dismiss();
                    AdwFileActions.runExecutable(
                      widget.path,
                      inTerminal: true,
                      asAdmin: true,
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}
