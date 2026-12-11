import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'adw_file_backend.dart';
import 'adw_file_content_area.dart';
import 'adw_file_dialogs.dart';
import 'adw_file_header_bar.dart';
import 'adw_file_menus.dart';
import 'adw_file_view_config.dart';
import 'adw_file_view_controller.dart';
import 'adw_file_view_scope.dart';

/// Universal ready-to-use GNOME Files (`Nautilus`) view built from atomic widgets.
///
/// Composes [AdwFileViewScope], [AdwToolbarView], [AdwFileHeaderBar],
/// [AdwTabView], and [AdwFileContentArea] wired to [AdwFileViewController].
class AdwFileView extends StatefulWidget {
  final AdwFileViewController? controller;
  final AdwFileViewConfig config;
  final AdwFileBackend? backend;
  final String? initialPath;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;
  final Widget? headerBar;

  const AdwFileView({
    super.key,
    this.controller,
    this.config = const AdwFileViewConfig(),
    this.backend,
    this.initialPath,
    this.windowHandle,
    this.onClose,
    this.headerBar,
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
      final content = AdwFileContentArea(tab: tab);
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
        if (controller.activeTab != null) controller.activeTab!,
      ]),
      builder: (context, _) {
        final bool interceptBack =
            controller.overviewOpen.value ||
            (controller.activeTab?.canGoBack ?? false);
        return PopScope(
          canPop: !interceptBack,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (controller.overviewOpen.value) {
              controller.setOverviewOpen(false);
            } else if (controller.activeTab?.canGoBack ?? false) {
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
              const SingleActivator(LogicalKeyboardKey.keyL, control: true):
                  () => controller.pathBarController.beginEditing(
                        controller.activeTab?.currentPath ??
                            controller.backend.homePath,
                      ),
            if (config.enableSearch)
              const SingleActivator(LogicalKeyboardKey.keyF, control: true):
                  controller.toggleFilterBar,
            const SingleActivator(LogicalKeyboardKey.keyH, control: true):
                controller.toggleShowHidden,
            if (config.enableNewFolder)
              const SingleActivator(
                LogicalKeyboardKey.keyN,
                control: true,
                shift: true,
              ): _promptNewFolder,
            const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
                controller.goBack,
            const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true):
                controller.goForward,
            const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true):
                controller.goUp,
            const SingleActivator(LogicalKeyboardKey.f5): controller.refresh,
            const SingleActivator(LogicalKeyboardKey.keyR, control: true):
                controller.refresh,
            if (config.enableTabs)
              const SingleActivator(
                LogicalKeyboardKey.keyO,
                control: true,
                shift: true,
              ): controller.showAllTabs,
            const SingleActivator(LogicalKeyboardKey.equal, control: true):
                controller.zoomIn,
            const SingleActivator(LogicalKeyboardKey.minus, control: true):
                controller.zoomOut,
            const SingleActivator(LogicalKeyboardKey.digit0, control: true):
                controller.resetZoom,
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isMobileLayout = constraints.maxWidth <= 600.0;
              final activeTab = controller.activeTab;
              final isCollapsed =
                  AdwNavigationSplitViewScope.maybeOf(context)?.isCollapsed ??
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

              final toolbarView = AdwToolbarView(
                bottomSafeArea: !isMobileLayout,
                topBar: config.showHeaderBar
                    ? (widget.headerBar ??
                        AdwFileHeaderBar(
                          isMobileLayout: isMobileLayout,
                          viewSplitButton: viewSplitButton,
                        ))
                    : null,
                bottomBar: (isMobileLayout && config.enableTabs)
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
                            onPressed: (activeTab?.canGoForward ?? false)
                                ? controller.goForward
                                : null,
                            child: config.icons.resolveForward(context),
                          ),
                        ],
                        endActions: [
                          viewSplitButton,
                        ],
                      )
                    : null,
                content: AdwTabView(
                  controller: controller.tabController,
                  onNewTabShortcut: controller.openNewTab,
                ),
              );

              if (widget.controller != null) {
                return toolbarView;
              }

              return ValueListenableBuilder<bool>(
                valueListenable: controller.overviewOpen,
                builder: (context, overviewOpen, _) => AdwTabOverview(
                  controller: controller.tabController,
                  open: overviewOpen,
                  onOpenChanged: controller.setOverviewOpen,
                  enableNewTab: true,
                  onCreateTab: controller.openNewTab,
                  showThumbnailIcons: false,
                  showStartWindowControls: isCollapsed,
                  showEndWindowControls: true,
                  child: toolbarView,
                ),
              );
            },
          ),
        ),
        ),
        );
      },
    );
  }
}
