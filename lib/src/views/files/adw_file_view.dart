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

  void _wireController(AdwFileViewController controller) {
    controller.tabBodyBuilder = (context, tab) {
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
    };
    controller.tabController.onEmpty = () {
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
    };
    controller.onToast = (message) {
      if (!mounted) return;
      AdwToastOverlay.maybeOf(context)?.addToast(
        AdwToast(title: Text(message)),
      );
    };
  }

  @override
  void didUpdateWidget(covariant AdwFileView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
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
    _ownedController?.dispose();
    super.dispose();
  }

  Future<void> _promptNewFolder() async {
    final tab = _effectiveController.activeTab;
    if (tab == null) return;
    final existing = {for (final e in tab.rawEntries) e.name};
    final name = await showAdwNewFolderDialog(
      context,
      existingNames: existing,
    );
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
                        widget.windowHandle?.windowController != null;
                    final bool showOverviewWindowControls =
                        config.showWindowControls ??
                            (hasSubWindow ? isNativeSubWindow : true);
                    final bool effectiveShowSidebar =
                        controller.isSidebarOpen(collapsed: sidebarCollapsed);
                    final bool sidebarSideBySide = config.showSidebar &&
                        effectiveShowSidebar &&
                        !sidebarCollapsed;

                    final toolbarView = AdwToolbarView(
                      topBarStyle: config.isHeaderFlat
                          ? AdwToolbarStyle.flat
                          : AdwToolbarStyle.raised,
                      bottomSafeArea: !isMobileLayout,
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
                      bottomBar: widget.bottomBar ??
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
                                      child:
                                          config.icons.resolveForward(context),
                                    ),
                                  ],
                                  endActions: [
                                    viewSplitButton,
                                  ],
                                )
                              : null),
                      content: AdwTabView(
                        controller: controller.tabController,
                        onNewTabShortcut: controller.openNewTab,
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

                    if (widget.controller != null) {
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
