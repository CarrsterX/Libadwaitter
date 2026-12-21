import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../adw_file_actions.dart';
import '../../adw_portal.dart';
import '../../adw_system_icons.dart';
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
  final shortcutStyle = theme.typography.body.copyWith(
    color: theme.colors.popoverForeground.withValues(
      alpha: theme.colors.isHighContrast ? 0.90 : 0.55,
    ),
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
              if (!controller.backend.isVirtual &&
                  config.enableOpenInTerminal &&
                  AdwFileActions.isSupported)
                AdwPopoverMenuItem(
                  label: config.labels.openInTerminalLabel,
                  onTap: () {
                    handle.dismiss();
                    AdwFileActions.openInTerminal(tab.currentPath);
                  },
                ),
              if (!controller.backend.isVirtual &&
                  config.enableShowInFileManager &&
                  AdwFileActions.isSupported)
                AdwPopoverMenuItem(
                  label: config.labels.showInFileManagerLabel,
                  onTap: () {
                    handle.dismiss();
                    AdwFileActions.revealInFileManager(tab.currentPath);
                  },
                ),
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
  final selectedPaths = () {
    final selected = tab.selectedKeys.whereType<String>().toList();
    return selected.contains(entry.path) ? selected : <String>[entry.path];
  }();
  final showNativeActions =
      !controller.backend.isVirtual && AdwFileActions.isSupported;
  final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final shareFilePaths = () {
    if (!isAndroid || controller.backend.isVirtual || !config.enableShare) {
      return const <String>[];
    }
    final selected = tab.selectedKeys.whereType<String>().toSet();
    final targets = selected.contains(entry.path)
        ? tab.rawEntries.where((e) => selected.contains(e.path)).toList()
        : <AdwFileEntry>[entry];
    return targets.where((e) => !e.isDirectory).map((e) => e.path).toList();
  }();

  final rootItems = <Widget>[
    AdwPopoverMenuItem(
      label: config.labels.openLabel,
      onTap: () {
        handle.dismiss();
        onOpenEntry();
      },
    ),
    if (showNativeActions && config.enableOpenWithSystem)
      _AdwOpenWithAppsSection(
        paths: selectedPaths,
        label: config.labels.openWithLabel,
        loadingLabel: config.labels.loadingActionsLabel,
        emptyLabel: config.labels.noAppsAvailableLabel,
        handle: handle,
      ),
    if (entry.isDirectory && config.enableTabs)
      AdwPopoverMenuItem(
        label: config.labels.openInNewTabLabel,
        onTap: () {
          handle.dismiss();
          controller.openNewTab(entry.path);
        },
      ),
    if (showNativeActions && entry.isDirectory && config.enableOpenInTerminal)
      AdwPopoverMenuItem(
        label: config.labels.openInTerminalLabel,
        onTap: () {
          handle.dismiss();
          AdwFileActions.openInTerminal(entry.path);
        },
      ),
    if (showNativeActions && config.enableShowInFileManager)
      AdwPopoverMenuItem(
        label: config.labels.showInFileManagerLabel,
        onTap: () {
          handle.dismiss();
          AdwFileActions.revealInFileManager(entry.path);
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
    if (shareFilePaths.isNotEmpty)
      AdwPopoverMenuItem(
        label: config.labels.shareLabel,
        onTap: () {
          handle.dismiss();
          AdwPortal.share(
            title: entry.name,
            filePaths: shareFilePaths,
          );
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
    _AdwDrilldownMenuHost(rootItems: rootItems),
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
    _AdwDrilldownMenuHost(rootItems: rootItems),
  ];
}

class _AdwMenuPage {
  final String? title;
  final WidgetBuilder builder;

  const _AdwMenuPage({
    this.title,
    required this.builder,
  });
}

class _AdwDrilldownScope extends InheritedWidget {
  final void Function(String title, WidgetBuilder builder) push;
  final VoidCallback pop;

  const _AdwDrilldownScope({
    required this.push,
    required this.pop,
    required super.child,
  });

  static _AdwDrilldownScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AdwDrilldownScope>();

  @override
  bool updateShouldNotify(covariant _AdwDrilldownScope oldWidget) => false;
}

class _AdwDrilldownMenuHost extends StatefulWidget {
  final List<Widget> rootItems;

  const _AdwDrilldownMenuHost({required this.rootItems});

  @override
  State<_AdwDrilldownMenuHost> createState() => _AdwDrilldownMenuHostState();
}

class _AdwDrilldownMenuHostState extends State<_AdwDrilldownMenuHost>
    with SingleTickerProviderStateMixin {
  final List<_AdwMenuPage> _stack = [];
  late final AnimationController _controller;
  late final Animation<double> _progress;
  _AdwMenuPage? _outgoing;
  Widget? _outgoingWidget;
  bool _popping = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      value: 1.0,
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted && _outgoing != null) {
        setState(() {
          _outgoing = null;
          _outgoingWidget = null;
        });
      }
    });
    _stack.add(
      _AdwMenuPage(
        builder: (_) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: widget.rootItems,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _push(String title, WidgetBuilder builder) {
    final prevPage = _stack.last;
    final prevDepth = _stack.length;
    final prevWidget = _buildPage(context, prevPage, prevDepth);
    setState(() {
      _outgoing = prevPage;
      _outgoingWidget = prevWidget;
      _popping = false;
      _stack.add(_AdwMenuPage(title: title, builder: builder));
    });
    _controller.forward(from: 0.0);
  }

  void _pop() {
    if (_stack.length <= 1) return;
    final prevPage = _stack.last;
    final prevDepth = _stack.length;
    final prevWidget = _buildPage(context, prevPage, prevDepth);
    setState(() {
      _outgoing = prevPage;
      _outgoingWidget = prevWidget;
      _popping = true;
      _stack.removeLast();
    });
    _controller.forward(from: 0.0);
  }

  Widget _buildPage(BuildContext context, _AdwMenuPage page, int depth) {
    final theme = AdwTheme.of(context);
    return KeyedSubtree(
      key: ValueKey<String>('menu_depth_${depth}_${page.title ?? ''}'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (page.title != null)
            AdwPopoverMenuItem(
              label: page.title!,
              leading: _AdwMenuChevron(
                direction: _AdwChevronDirection.left,
                color: theme.colors.secondaryForeground,
              ),
              onTap: _pop,
            ),
          Builder(builder: page.builder),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = _stack.last;
    final currentDepth = _stack.length;
    final outgoingWidget = _outgoingWidget;

    final currentWidget = RepaintBoundary(
      child: _buildPage(context, current, currentDepth),
    );

    // Keep the Stack and child[0] slot stable across animation start/end so
    // the active page's State (e.g. async Open With / System Actions loaders)
    // is never torn down and re-mounted when the outgoing page clears.
    return _AdwDrilldownScope(
      push: _push,
      pop: _pop,
      child: ClipRect(
        child: AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              AnimatedBuilder(
                animation: _progress,
                builder: (context, child) {
                  final inDx = outgoingWidget == null
                      ? 0.0
                      : (_popping
                          ? (_progress.value - 1.0)
                          : (1.0 - _progress.value));
                  return FractionalTranslation(
                    translation: Offset(inDx, 0.0),
                    child: child,
                  );
                },
                child: currentWidget,
              ),
              if (outgoingWidget != null)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _progress,
                      builder: (context, child) {
                        final t = _progress.value;
                        final outDx = _popping ? t : -t;
                        return FractionalTranslation(
                          translation: Offset(outDx, 0.0),
                          child: child,
                        );
                      },
                      child: RepaintBoundary(
                        child: outgoingWidget,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _AdwChevronDirection { left, right }

class _AdwMenuChevron extends StatelessWidget {
  final _AdwChevronDirection direction;
  final Color color;

  const _AdwMenuChevron({
    required this.direction,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 16,
      height: 16,
      child: CustomPaint(
        painter: _AdwMenuChevronPainter(
          direction: direction,
          color: color,
        ),
      ),
    );
  }
}

class _AdwMenuChevronPainter extends CustomPainter {
  final _AdwChevronDirection direction;
  final Color color;

  const _AdwMenuChevronPainter({
    required this.direction,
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

    final path = Path();
    if (direction == _AdwChevronDirection.left) {
      path
        ..moveTo(w * 0.62, h * 0.22)
        ..lineTo(w * 0.34, h * 0.5)
        ..lineTo(w * 0.62, h * 0.78);
    } else {
      path
        ..moveTo(w * 0.38, h * 0.22)
        ..lineTo(w * 0.66, h * 0.5)
        ..lineTo(w * 0.38, h * 0.78);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _AdwMenuChevronPainter oldDelegate) =>
      oldDelegate.direction != direction || oldDelegate.color != color;
}

class _AdwOpenWithAppsSection extends StatelessWidget {
  final List<String> paths;
  final String label;
  final String loadingLabel;
  final String emptyLabel;
  final AdwPopoverHandle handle;

  const _AdwOpenWithAppsSection({
    required this.paths,
    required this.label,
    required this.loadingLabel,
    required this.emptyLabel,
    required this.handle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    return AdwPopoverMenuItem(
      label: label,
      trailing: _AdwMenuChevron(
        direction: _AdwChevronDirection.right,
        color: theme.colors.secondaryForeground,
      ),
      onTap: () {
        final drilldown = _AdwDrilldownScope.maybeOf(context);
        if (drilldown == null) return;
        drilldown.push(
          label,
          (_) => _AdwOpenWithAppsPage(
            paths: paths,
            loadingLabel: loadingLabel,
            emptyLabel: emptyLabel,
            handle: handle,
          ),
        );
      },
    );
  }
}

class _AdwOpenWithAppsPage extends StatefulWidget {
  final List<String> paths;
  final String loadingLabel;
  final String emptyLabel;
  final AdwPopoverHandle handle;

  const _AdwOpenWithAppsPage({
    required this.paths,
    required this.loadingLabel,
    required this.emptyLabel,
    required this.handle,
  });

  @override
  State<_AdwOpenWithAppsPage> createState() => _AdwOpenWithAppsPageState();
}

class _AdwOpenWithAppsPageState extends State<_AdwOpenWithAppsPage> {
  List<AdwOpenWithApp>? _apps;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final apps = await AdwFileActions.getOpenWithApps(widget.paths);
    if (!mounted) return;
    setState(() => _apps = apps);
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final apps = _apps;
    if (apps == null) {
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
    if (apps.isEmpty) {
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
      children: [
        for (final app in apps.take(12))
          AdwPopoverMenuItem(
            label: app.name,
            leading: (app.iconName != null &&
                    app.iconName!.isNotEmpty &&
                    AdwSystemIcons.isSupported &&
                    AdwSystemIcons.mode != AdwSystemIconMode.adwaitter)
                ? AdwSystemIcon(app.iconName!, size: 16)
                : null,
            trailing: app.isDefault
                ? Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: theme.colors.accentColor,
                      shape: BoxShape.circle,
                    ),
                  )
                : null,
            onTap: () {
              widget.handle.dismiss();
              AdwFileActions.openWithApp(app.id, widget.paths);
            },
          ),
      ],
    );
  }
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
    // Only auto-load inline actions when the user explicitly opts into inline
    // mode. Submenu mode stays fixed in the main menu and loads on demand so
    // the popover never jumps or resizes after opening.
    if (widget.mode == AdwFileSystemMenuMode.inline) {
      _ensureLoaded();
    }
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

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AdwPopoverDivider(),
        AdwPopoverMenuItem(
          label: widget.label,
          trailing: _AdwMenuChevron(
            direction: _AdwChevronDirection.right,
            color: theme.colors.secondaryForeground,
          ),
          onTap: () {
            final drilldown = _AdwDrilldownScope.maybeOf(context);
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
        trailing: _AdwMenuChevron(
          direction: _AdwChevronDirection.right,
          color: theme.colors.secondaryForeground,
        ),
        onTap: () {
          final drilldown = _AdwDrilldownScope.maybeOf(context);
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
                    leading: (action.iconName != null &&
                            action.iconName!.isNotEmpty &&
                            AdwSystemIcons.isSupported &&
                            AdwSystemIcons.mode != AdwSystemIconMode.adwaitter)
                        ? AdwSystemIcon(action.iconName!, size: 16)
                        : null,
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
        leading: (action.iconName != null &&
                action.iconName!.isNotEmpty &&
                AdwSystemIcons.isSupported &&
                AdwSystemIcons.mode != AdwSystemIconMode.adwaitter)
            ? AdwSystemIcon(action.iconName!, size: 16)
            : null,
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
