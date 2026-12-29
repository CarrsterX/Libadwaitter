import 'dart:math' as math;

import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../adw_storage.dart';
import 'adw_file_backend.dart';
import 'adw_file_content_area.dart';
import 'adw_file_dialogs.dart';
import 'adw_file_entry.dart';
import 'adw_file_header_bar.dart';
import 'adw_file_menus.dart';
import 'adw_file_sidebar.dart';
import 'adw_file_view_config.dart';
import 'adw_file_view_controller.dart';
import 'adw_file_view_scope.dart';

/// Configurable keyboard shortcuts for [AdwFileView].
///
/// Each field defaults to [adwDefaultShortcut], which uses the platform-aware
/// GNOME Files default (`Cmd` on macOS, `Ctrl` elsewhere). Pass a custom
/// [ShortcutActivator] to replace a binding, or `null` to disable it.
class AdwFileViewShortcuts {
  final ShortcutActivator? focusLocation;
  final ShortcutActivator? search;
  final ShortcutActivator? toggleHidden;
  final ShortcutActivator? newFolder;
  final ShortcutActivator? goBack;
  final ShortcutActivator? goForward;
  final ShortcutActivator? goUp;
  final ShortcutActivator? refresh;
  final ShortcutActivator? refreshAlt;
  final ShortcutActivator? newTab;
  final ShortcutActivator? showAllTabs;
  final ShortcutActivator? closeTab;
  final ShortcutActivator? copy;
  final ShortcutActivator? cut;
  final ShortcutActivator? paste;
  final ShortcutActivator? zoomIn;
  final ShortcutActivator? zoomOut;
  final ShortcutActivator? resetZoom;

  const AdwFileViewShortcuts({
    this.focusLocation = adwDefaultShortcut,
    this.search = adwDefaultShortcut,
    this.toggleHidden = adwDefaultShortcut,
    this.newFolder = adwDefaultShortcut,
    this.goBack = adwDefaultShortcut,
    this.goForward = adwDefaultShortcut,
    this.goUp = adwDefaultShortcut,
    this.refresh = adwDefaultShortcut,
    this.refreshAlt = adwDefaultShortcut,
    this.newTab = adwDefaultShortcut,
    this.showAllTabs = adwDefaultShortcut,
    this.closeTab = adwDefaultShortcut,
    this.copy = adwDefaultShortcut,
    this.cut = adwDefaultShortcut,
    this.paste = adwDefaultShortcut,
    this.zoomIn = adwDefaultShortcut,
    this.zoomOut = adwDefaultShortcut,
    this.resetZoom = adwDefaultShortcut,
  });
}

/// Universal ready-to-use GNOME Files (`Nautilus`) view built from atomic widgets.
///
/// Composes [AdwFileViewScope], [AdwToolbarView], [AdwFileHeaderBar],
/// [AdwFileSidebar], [AdwPathBar], [AdwTabView], and [AdwFileContentArea]
/// (`AdwItemView` in list, grid, or column mode) wired to
/// [AdwFileViewController], [AdwFileBackend], and [AdwStorage].
///
/// **Use cases:** Local file browsers, cloud/remote storage explorers (via a
/// custom [AdwFileBackend]), asset pickers, or workspace managers.
///
/// ```dart
/// const AdwFileView()
/// ```
///
/// {@category Universal Views}
class AdwFileView extends StatefulWidget {
  final AdwFileViewController? controller;
  final AdwFileViewConfig config;
  final AdwFileBackend? backend;
  final AdwStorageProvider? storageProvider;
  final String? initialPath;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;
  final Widget? headerBar;
  final Widget? bottomBar;
  final Widget? sidebar;
  final Widget Function(
    BuildContext context,
    AdwFileTabState tab,
    Widget defaultContent,
  )? contentBuilder;
  final Widget Function(
    BuildContext context,
    AdwFileTabState tab,
    List<AdwFileEntry> entries,
  )? statusBarBuilder;
  final Widget Function(BuildContext context, AdwStorageVolume volume)?
      volumeTileBuilder;
  final List<Widget> extraHeaderStartActions;
  final List<Widget> extraHeaderEndActions;

  /// Configurable keyboard shortcuts for built-in file manager actions.
  final AdwFileViewShortcuts shortcuts;

  /// Optional extra keyboard shortcuts merged into this view's
  /// [AdwShortcutScope] bindings (overrides matching defaults).
  final Map<ShortcutActivator, VoidCallback>? extraShortcuts;

  const AdwFileView({
    super.key,
    this.controller,
    this.config = const AdwFileViewConfig(),
    this.backend,
    this.storageProvider,
    this.initialPath,
    this.windowHandle,
    this.onClose,
    this.headerBar,
    this.bottomBar,
    this.sidebar,
    this.contentBuilder,
    this.statusBarBuilder,
    this.volumeTileBuilder,
    this.extraHeaderStartActions = const [],
    this.extraHeaderEndActions = const [],
    this.shortcuts = const AdwFileViewShortcuts(),
    this.extraShortcuts,
  });

  @override
  State<AdwFileView> createState() => _AdwFileViewState();
}

class _AdwFileViewState extends State<AdwFileView> {
  AdwFileViewController? _ownedController;
  AdwFileViewController? _wiredController;
  Widget Function(BuildContext context, AdwFileTabState tab)?
      _wiredTabBodyBuilder;
  VoidCallback? _wiredOnEmpty;
  void Function(String message)? _wiredOnToast;

  AdwFileViewController get _effectiveController =>
      widget.controller ?? _ownedController!;

  Map<ShortcutActivator, VoidCallback> _buildShortcuts(
    AdwFileViewController controller,
    AdwFileViewConfig config,
  ) {
    final shortcuts = widget.shortcuts;
    final bindings = <ShortcutActivator, VoidCallback>{};
    if (config.enableLocationEditing) {
      addAdwShortcut(
        bindings,
        shortcuts.focusLocation,
        adwPrimaryActivator(LogicalKeyboardKey.keyL),
        () => controller.pathBarController.beginEditing(
          controller.activeTab?.currentPath ?? controller.backend.homePath,
        ),
      );
    }
    if (config.enableSearch) {
      addAdwShortcut(
        bindings,
        shortcuts.search,
        adwPrimaryActivator(LogicalKeyboardKey.keyF),
        controller.toggleFilterBar,
      );
    }
    addAdwShortcut(
      bindings,
      shortcuts.toggleHidden,
      adwPrimaryActivator(LogicalKeyboardKey.keyH),
      controller.toggleShowHidden,
    );
    if (config.enableNewFolder) {
      addAdwShortcut(
        bindings,
        shortcuts.newFolder,
        adwPrimaryActivator(LogicalKeyboardKey.keyN, shift: true),
        _promptNewFolder,
      );
    }
    addAdwShortcut(
      bindings,
      shortcuts.goBack,
      const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true),
      controller.goBack,
    );
    addAdwShortcut(
      bindings,
      shortcuts.goForward,
      const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true),
      controller.goForward,
    );
    addAdwShortcut(
      bindings,
      shortcuts.goUp,
      const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true),
      controller.goUp,
    );
    addAdwShortcut(
      bindings,
      shortcuts.refresh,
      const SingleActivator(LogicalKeyboardKey.f5),
      controller.refresh,
    );
    addAdwShortcut(
      bindings,
      shortcuts.refreshAlt,
      adwPrimaryActivator(LogicalKeyboardKey.keyR),
      controller.refresh,
    );
    if (config.enableTabs) {
      addAdwShortcut(
        bindings,
        shortcuts.newTab,
        adwPrimaryActivator(LogicalKeyboardKey.keyT),
        controller.openNewTab,
      );
      addAdwShortcut(
        bindings,
        shortcuts.showAllTabs,
        adwPrimaryActivator(LogicalKeyboardKey.keyO, shift: true),
        controller.showAllTabs,
      );
      addAdwShortcut(
        bindings,
        shortcuts.closeTab,
        adwPrimaryActivator(LogicalKeyboardKey.keyW),
        () {
          final page = controller.tabController.selectedPage;
          if (page != null && controller.tabController.nPages > 1) {
            controller.tabController.closePage(page);
          }
        },
      );
    }
    addAdwShortcut(
      bindings,
      shortcuts.copy,
      adwPrimaryActivator(LogicalKeyboardKey.keyC),
      controller.copySelected,
    );
    addAdwShortcut(
      bindings,
      shortcuts.cut,
      adwPrimaryActivator(LogicalKeyboardKey.keyX),
      controller.cutSelected,
    );
    addAdwShortcut(
      bindings,
      shortcuts.paste,
      adwPrimaryActivator(LogicalKeyboardKey.keyV),
      controller.pasteIntoCurrentFolder,
    );
    addAdwZoomShortcuts(
      bindings,
      onZoomIn: controller.zoomIn,
      onZoomOut: controller.zoomOut,
      onResetZoom: controller.resetZoom,
      zoomIn: shortcuts.zoomIn,
      zoomOut: shortcuts.zoomOut,
      resetZoom: shortcuts.resetZoom,
    );
    return bindings;
  }

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _ownedController = AdwFileViewController(
        backend: widget.backend,
        storageProvider: widget.storageProvider,
        config: widget.config,
        initialPath: widget.initialPath,
      );
    }
    _wireController(_effectiveController);
    if (!_effectiveController.isInitialized) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _effectiveController.ensureInitialized(widget.initialPath);
      });
    }
  }

  void _unwireController(AdwFileViewController? controller) {
    if (controller == null) return;
    if (identical(controller.tabBodyBuilder, _wiredTabBodyBuilder)) {
      controller.tabBodyBuilder = null;
    }
    if (identical(controller.tabController.onEmpty, _wiredOnEmpty)) {
      controller.tabController.onEmpty = null;
    }
    if (identical(controller.onToast, _wiredOnToast)) {
      controller.onToast = null;
    }
    if (identical(_wiredController, controller)) {
      _wiredController = null;
      _wiredTabBodyBuilder = null;
      _wiredOnEmpty = null;
      _wiredOnToast = null;
    }
  }

  void _wireController(AdwFileViewController controller) {
    if (!identical(_wiredController, controller)) {
      _unwireController(_wiredController);
    }
    Widget buildTabBody(BuildContext context, AdwFileTabState tab) {
      final defaultContent = AdwFileContentArea(
        tab: tab,
        statusBarBuilder: widget.statusBarBuilder,
      );
      final content = widget.contentBuilder != null
          ? widget.contentBuilder!(context, tab, defaultContent)
          : defaultContent;
      if (AdwFileViewScope.maybeOf(context) != null) {
        return content;
      }
      return AdwFileViewScope(
        controller: controller,
        config: widget.config,
        windowHandle: widget.windowHandle,
        onClose: widget.onClose,
        child: content,
      );
    }

    void handleEmpty() {
      if (!mounted) return;
      controller.setOverviewOpen(false);
      controller.setSidebarVisible(false, collapsed: true);
      final closeAction = widget.onClose ?? widget.windowHandle?.close;
      if (closeAction != null) {
        closeAction();
      } else {
        final nav = Navigator.maybeOf(context);
        if (nav != null && nav.canPop()) {
          nav.pop();
        }
      }
    }

    void handleToast(String message) {
      if (!mounted) return;
      AdwToastOverlay.maybeOf(context)?.addToast(
        AdwToast(title: Text(message)),
      );
    }

    _wiredController = controller;
    _wiredTabBodyBuilder = buildTabBody;
    _wiredOnEmpty = handleEmpty;
    _wiredOnToast = handleToast;
    controller.tabBodyBuilder = buildTabBody;
    controller.tabController.onEmpty = handleEmpty;
    controller.onToast = handleToast;
  }

  @override
  void didUpdateWidget(covariant AdwFileView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _unwireController(_wiredController);
      if (widget.controller == null && _ownedController == null) {
        _ownedController = AdwFileViewController(
          backend: widget.backend,
          storageProvider: widget.storageProvider,
          config: widget.config,
          initialPath: widget.initialPath,
        );
      } else if (widget.controller != null && _ownedController != null) {
        _ownedController!.dispose();
        _ownedController = null;
      }
      _wireController(_effectiveController);
      if (!_effectiveController.isInitialized) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _effectiveController.ensureInitialized(widget.initialPath);
        });
      }
    }
  }

  @override
  void dispose() {
    _unwireController(_wiredController);
    _ownedController?.dispose();
    super.dispose();
  }

  Future<void> _promptNewFolder() async {
    final tab = _effectiveController.activeTab;
    if (tab == null || AdwFileViewController.isTrashPath(tab.currentPath)) {
      return;
    }
    final existing = {for (final e in tab.rawEntries) e.name};
    final name = await showAdwNewFolderDialog(
      context,
      existingNames: existing,
    );
    if (!mounted) return;
    if (name != null && name.isNotEmpty) {
      await _effectiveController.createFolder(name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _effectiveController;
    final config = widget.config;

    return ListenableBuilder(
      listenable: Listenable.merge([
        controller,
        controller.overviewOpen,
        controller.tabController,
      ]),
      builder: (context, _) {
        final activeTab = controller.activeTab;
        Widget buildPopScoped(BuildContext context, Widget? _) {
          final bool interceptBack =
              controller.overlaySidebarOpen || (activeTab?.canGoBack ?? false);
          return PopScope(
            canPop: !interceptBack,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (controller.overlaySidebarOpen) {
                controller.setSidebarVisible(false, collapsed: true);
              } else if (activeTab?.canGoBack ?? false) {
                controller.goBack();
              }
            },
            child: AdwFileViewScope(
              controller: controller,
              config: config,
              windowHandle: widget.windowHandle,
              onClose: widget.onClose,
              child: AdwShortcutScope(
                debugLabel: 'AdwFileView',
                bindings: _buildShortcuts(controller, config),
                extraShortcuts: widget.extraShortcuts,
                onMouseBack: controller.overviewOpen.value
                    ? () => controller.setOverviewOpen(false)
                    : (controller.overlaySidebarOpen
                        ? () => controller.setSidebarVisible(
                              false,
                              collapsed: true,
                            )
                        : ((activeTab?.canGoBack ?? false)
                            ? controller.goBack
                            : null)),
                onMouseForward: (!controller.overviewOpen.value &&
                        !controller.overlaySidebarOpen &&
                        (activeTab?.canGoForward ?? false))
                    ? controller.goForward
                    : null,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final bool sidebarCollapsed =
                        constraints.maxWidth < config.sidebarCollapseBreakpoint;
                    final bool isMobileLayout = sidebarCollapsed;
                    final activeTab = controller.activeTab;
                    final isCollapsed =
                        AdwNavigationSplitViewScope.maybeOf(context)
                                ?.isCollapsed ??
                            false;

                    final viewSplitButton = AdwSplitButton(
                      isFlat: true,
                      icon: controller.viewMode == AdwItemViewMode.grid
                          ? config.icons.resolveViewList(context)
                          : config.icons.resolveViewGrid(context),
                      onPressed: controller.toggleViewMode,
                      menuBuilder: (popoverContext, handle) =>
                          buildAdwFileViewOptionsMenu(
                        popoverContext,
                        handle,
                        controller: controller,
                        config: config,
                      ),
                    );

                    final bool hasSubWindow =
                        widget.windowHandle != null || widget.onClose != null;
                    final bool isNativeSubWindow =
                        widget.windowHandle?.isNativeWindow ?? false;
                    final bool showOverviewWindowControls =
                        config.showWindowControls ??
                            (hasSubWindow ? isNativeSubWindow : true);
                    final bool effectiveShowSidebar =
                        controller.isSidebarOpen(collapsed: sidebarCollapsed);
                    final bool sidebarSideBySide = config.showSidebar &&
                        effectiveShowSidebar &&
                        !sidebarCollapsed;

                    final Widget? effectiveBottomBar = widget.bottomBar ??
                        ((isMobileLayout && config.enableTabs)
                            ? AdwTabBottomBar(
                                controller: controller.tabController,
                                onOverviewPressed: controller.showAllTabs,
                                startActions: [
                                  AdwButton.flat(
                                    width: 34,
                                    height: 34,
                                    padding: EdgeInsets.zero,
                                    onPressed: (activeTab?.canGoBack ?? false)
                                        ? controller.goBack
                                        : null,
                                    child: config.icons.resolveBack(context),
                                  ),
                                  AdwButton.flat(
                                    width: 34,
                                    height: 34,
                                    padding: EdgeInsets.zero,
                                    onPressed:
                                        (activeTab?.canGoForward ?? false)
                                            ? controller.goForward
                                            : null,
                                    child: config.icons.resolveForward(context),
                                  ),
                                ],
                                endActions: [
                                  viewSplitButton,
                                ],
                              )
                            : null);

                    final toolbarView = AdwToolbarView(
                      topBarStyle: config.isHeaderFlat
                          ? AdwToolbarStyle.flat
                          : AdwToolbarStyle.raised,
                      bottomSafeArea: effectiveBottomBar == null,
                      topBar: config.showHeaderBar
                          ? (widget.headerBar ??
                              AdwFileHeaderBar(
                                isMobileLayout: isMobileLayout,
                                sidebarCollapsed: sidebarCollapsed,
                                sidebarSideBySide: sidebarSideBySide,
                                viewSplitButton: viewSplitButton,
                                extraStartActions:
                                    widget.extraHeaderStartActions,
                                extraEndActions: widget.extraHeaderEndActions,
                              ))
                          : null,
                      bottomBar: effectiveBottomBar,
                      content: AdwTabView(
                        controller: controller.tabController,
                        onNewTabShortcut: controller.openNewTab,
                        enableCloseShortcut: false,
                      ),
                    );

                    final Widget mainContent = config.showSidebar
                        ? AdwOverlaySplitView(
                            showSidebar: effectiveShowSidebar,
                            collapsed: sidebarCollapsed,
                            collapseBreakpoint:
                                config.sidebarCollapseBreakpoint,
                            sidebarWidth: config.sidebarWidth,
                            minSidebarWidth: config.minSidebarWidth,
                            maxSidebarWidth: config.maxSidebarWidth,
                            sidebarWidthFraction: config.sidebarWidthFraction,
                            onShowSidebarChanged: (open) =>
                                controller.setSidebarVisible(
                              open,
                              collapsed: sidebarCollapsed,
                            ),
                            sidebar: widget.sidebar ??
                                AdwFileSidebar(
                                  showWindowControls: !sidebarCollapsed &&
                                      (hasSubWindow
                                          ? showOverviewWindowControls
                                          : isCollapsed),
                                  isOverlay: sidebarCollapsed,
                                  volumeTileBuilder: widget.volumeTileBuilder,
                                ),
                            content: toolbarView,
                          )
                        : toolbarView;

                    if (!config.enableTabs) {
                      return mainContent;
                    }

                    return ValueListenableBuilder<bool>(
                      valueListenable: controller.overviewOpen,
                      builder: (context, overviewOpen, _) => AdwTabOverview(
                        controller: controller.tabController,
                        open: overviewOpen,
                        onOpenChanged: controller.setOverviewOpen,
                        enableNewTab: true,
                        newTabLabel: config.labels.newTabLabel,
                        tabCountLabelBuilder:
                            config.labels.tabCountLabelBuilder,
                        onCreateTab: controller.openNewTab,
                        showThumbnailIcons: false,
                        showStartWindowControls: hasSubWindow
                            ? showOverviewWindowControls
                            : isCollapsed,
                        showEndWindowControls: showOverviewWindowControls,
                        thumbnailBuilder: (thumbContext, page) =>
                            _AdwFileTabThumbnail(
                          controller: controller,
                          config: config,
                          page: page,
                        ),
                        child: mainContent,
                      ),
                    );
                  },
                ),
              ),
            ),
          );
        }

        if (activeTab == null) {
          return buildPopScoped(context, null);
        }
        return ListenableBuilder(
          listenable: activeTab,
          builder: buildPopScoped,
        );
      },
    );
  }
}

/// Live, read-only vector preview of an [AdwFileTabState] rendered directly
/// inside [AdwTabOverview] so thumbnails stay razor-sharp and re-layout
/// immediately across portrait/landscape rotations without raster snapshots.
class _AdwFileTabThumbnail extends StatelessWidget {
  final AdwFileViewController controller;
  final AdwFileViewConfig config;
  final AdwTabPage page;

  const _AdwFileTabThumbnail({
    required this.controller,
    required this.config,
    required this.page,
  });

  @override
  Widget build(BuildContext context) {
    final tab = page.userData as AdwFileTabState?;
    final theme = AdwTheme.of(context);
    if (tab == null) {
      return ColoredBox(color: theme.colors.windowBackground);
    }

    return ListenableBuilder(
      listenable: Listenable.merge([tab, controller.viewPrefsRevision]),
      builder: (context, _) {
        final entries = controller.sortedEntries(tab);
        if (tab.errorMessage != null) {
          return ColoredBox(
            color: theme.colors.windowBackground,
            child: Center(
              child: AdwStatusPage(
                icon: config.icons.resolveWarning(context, size: 72),
                title: Text(config.labels.unableToOpenFolderTitle),
                description: Text(tab.errorMessage!),
              ),
            ),
          );
        }
        if (tab.loading && !tab.hasLoadedOnce) {
          return ColoredBox(
            color: theme.colors.windowBackground,
            child: const Center(child: AdwSpinner(size: 32)),
          );
        }
        if (entries.isEmpty) {
          return ColoredBox(
            color: theme.colors.windowBackground,
            child: Center(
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
        }

        return ColoredBox(
          color: theme.colors.windowBackground,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const EdgeInsets padding =
                  EdgeInsets.symmetric(horizontal: 18.0, vertical: 14.0);
              final double viewportW =
                  constraints.maxWidth.isFinite ? constraints.maxWidth : 400.0;
              final double viewportH = constraints.maxHeight.isFinite
                  ? constraints.maxHeight
                  : 600.0;
              final double usableW =
                  math.max(0.0, viewportW - padding.horizontal);
              final double textScale = math.max(
                1.0,
                MediaQuery.textScalerOf(context).scale(1.0),
              );
              final double extraTextH =
                  (textScale - 1.0).clamp(0.0, 2.0) * 32.0;
              final bool isGrid = controller.viewMode == AdwItemViewMode.grid;
              final zoom = controller.zoomLevel;

              final int columnCount;
              final double trackWidth;
              final double cellWidth;
              final double cellHeight;
              final double rowSpacing;
              if (isGrid) {
                const double minGap = 16.0;
                rowSpacing = 12.0;
                final double baseTileW = zoom.gridTileWidth;
                columnCount = math.max(
                  1,
                  ((usableW + minGap) / (baseTileW + minGap)).floor(),
                );
                trackWidth = usableW / columnCount;
                cellWidth = columnCount == 1
                    ? math.min(baseTileW, usableW)
                    : math.min(baseTileW, math.max(0.0, trackWidth - 8.0));
                cellHeight = zoom.gridTileHeight + extraTextH;
              } else {
                rowSpacing = 2.0;
                columnCount = 1;
                trackWidth = usableW;
                cellWidth = usableW;
                cellHeight = zoom.listRowHeight + (extraTextH * 0.5);
              }

              final double bottomInset = adwBottomSystemInset(context);
              final int rowCount = (entries.length / columnCount).ceil();
              final double totalH = padding.vertical +
                  rowCount * cellHeight +
                  math.max(0, rowCount - 1) * rowSpacing +
                  bottomInset;
              final double maxScroll = math.max(0.0, totalH - viewportH);
              final double scrollOffset =
                  tab.itemViewController.scrollOffset.clamp(0.0, maxScroll);
              final double rowStride = cellHeight + rowSpacing;
              final int firstRow = rowStride > 0
                  ? math.max(
                      0,
                      ((scrollOffset - padding.top) / rowStride).floor(),
                    )
                  : 0;
              final int lastRow = rowStride > 0
                  ? math.max(
                      firstRow,
                      ((scrollOffset + viewportH - padding.top) / rowStride)
                          .ceil(),
                    )
                  : 0;
              final int firstIndex =
                  math.min(entries.length, firstRow * columnCount);
              final int lastIndex =
                  math.min(entries.length, (lastRow + 1) * columnCount);
              final bool isRtl =
                  Directionality.maybeOf(context) == TextDirection.rtl;
              final double horizontalInset =
                  math.max(0.0, (trackWidth - cellWidth) / 2.0);
              final double iconSize =
                  isGrid ? zoom.gridIconSize : zoom.listIconSize;
              final Color selectedBg = AdwColors.colorMixTransparent(
                theme.colors.windowForeground,
                theme.colors.isDark ? 0.14 : 0.10,
              );

              return ClipRect(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (int i = firstIndex; i < lastIndex; i++)
                      Positioned(
                        left: padding.left +
                            ((isGrid && isRtl)
                                    ? (columnCount - 1 - (i % columnCount))
                                    : (i % columnCount)) *
                                trackWidth +
                            horizontalInset,
                        top: padding.top +
                            (i ~/ columnCount) * rowStride -
                            scrollOffset,
                        width: cellWidth,
                        height: cellHeight,
                        child: _buildTile(
                          context: context,
                          theme: theme,
                          entry: entries[i],
                          isGrid: isGrid,
                          iconSize: iconSize,
                          selected: tab.selectedKeys.contains(entries[i].path),
                          selectedBg: selectedBg,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildTile({
    required BuildContext context,
    required AdwThemeData theme,
    required AdwFileEntry entry,
    required bool isGrid,
    required double iconSize,
    required bool selected,
    required Color selectedBg,
  }) {
    final icon = config.icons.resolveEntryIcon(context, entry, iconSize);
    if (isGrid) {
      return Align(
        alignment: Alignment.topCenter,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(6.0, 8.0, 6.0, 8.0),
          decoration: selected
              ? BoxDecoration(
                  color: selectedBg,
                  borderRadius: BorderRadius.circular(12.0),
                )
              : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: iconSize,
                height: iconSize,
                child: Center(child: icon),
              ),
              const SizedBox(height: 6.0),
              Text(
                entry.name,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.typography.body.copyWith(
                  fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      decoration: selected
          ? BoxDecoration(
              color: selectedBg,
              borderRadius: BorderRadius.circular(8.0),
            )
          : null,
      child: Row(
        children: [
          SizedBox(
            width: iconSize,
            height: iconSize,
            child: Center(child: icon),
          ),
          const SizedBox(width: 10.0),
          Expanded(
            child: Text(
              entry.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.typography.body.copyWith(
                fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
              ),
            ),
          ),
          if (!entry.isDirectory)
            Text(
              formatAdwFileSize(entry.sizeBytes),
              style: theme.typography.caption.copyWith(
                color: theme.colors.secondaryForeground,
              ),
            ),
        ],
      ),
    );
  }
}
