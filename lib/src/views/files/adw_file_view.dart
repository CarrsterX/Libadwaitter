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

  /// Optional extra keyboard shortcuts merged into this view's
  /// [CallbackShortcuts] bindings (overrides matching defaults).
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
    this.extraShortcuts,
  });

  @override
  State<AdwFileView> createState() => _AdwFileViewState();
}

class _AdwFileViewState extends State<AdwFileView> {
  AdwFileViewController? _ownedController;

  AdwFileViewController get _effectiveController =>
      widget.controller ?? _ownedController!;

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
              child: CallbackShortcuts(
                bindings: <ShortcutActivator, VoidCallback>{
                  if (config.enableLocationEditing)
                    const SingleActivator(LogicalKeyboardKey.keyL,
                            control: true):
                        () => controller.pathBarController.beginEditing(
                              controller.activeTab?.currentPath ??
                                  controller.backend.homePath,
                            ),
                  if (config.enableSearch)
                    const SingleActivator(LogicalKeyboardKey.keyF,
                        control: true): controller.toggleFilterBar,
                  const SingleActivator(LogicalKeyboardKey.keyH, control: true):
                      controller.toggleShowHidden,
                  if (config.enableNewFolder)
                    const SingleActivator(
                      LogicalKeyboardKey.keyN,
                      control: true,
                      shift: true,
                    ): _promptNewFolder,
                  const SingleActivator(LogicalKeyboardKey.arrowLeft,
                      alt: true): controller.goBack,
                  const SingleActivator(LogicalKeyboardKey.arrowRight,
                      alt: true): controller.goForward,
                  const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true):
                      controller.goUp,
                  const SingleActivator(LogicalKeyboardKey.f5):
                      controller.refresh,
                  const SingleActivator(LogicalKeyboardKey.keyR, control: true):
                      controller.refresh,
                  if (config.enableTabs) ...{
                    const SingleActivator(LogicalKeyboardKey.keyT,
                        control: true): controller.openNewTab,
                    const SingleActivator(
                      LogicalKeyboardKey.keyO,
                      control: true,
                      shift: true,
                    ): controller.showAllTabs,
                    const SingleActivator(LogicalKeyboardKey.keyW,
                        control: true): () {
                      final page = controller.tabController.selectedPage;
                      if (page != null && controller.tabController.nPages > 1) {
                        controller.tabController.closePage(page);
                      }
                    },
                  },
                  const SingleActivator(LogicalKeyboardKey.keyC, control: true):
                      controller.copySelected,
                  const SingleActivator(LogicalKeyboardKey.keyX, control: true):
                      controller.cutSelected,
                  const SingleActivator(LogicalKeyboardKey.keyV, control: true):
                      controller.pasteIntoCurrentFolder,
                  const SingleActivator(LogicalKeyboardKey.equal,
                      control: true): controller.zoomIn,
                  const SingleActivator(LogicalKeyboardKey.minus,
                      control: true): controller.zoomOut,
                  const SingleActivator(LogicalKeyboardKey.digit0,
                      control: true): controller.resetZoom,
                  ...?widget.extraShortcuts,
                },
                child: Focus(
                  autofocus: true,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final bool sidebarCollapsed = constraints.maxWidth <
                          config.sidebarCollapseBreakpoint;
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
                                        onPressed:
                                            (activeTab?.canGoBack ?? false)
                                                ? controller.goBack
                                                : null,
                                        child:
                                            config.icons.resolveBack(context),
                                      ),
                                      AdwButton.flat(
                                        width: 34,
                                        height: 34,
                                        padding: EdgeInsets.zero,
                                        onPressed:
                                            (activeTab?.canGoForward ?? false)
                                                ? controller.goForward
                                                : null,
                                        child: config.icons
                                            .resolveForward(context),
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
