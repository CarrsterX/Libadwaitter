import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/widgets.dart';

import '../../adw_drag_drop.dart';
import '../../adw_portal.dart';
import 'adw_file_dialogs.dart';
import 'adw_file_menus.dart';
import 'adw_file_view_config.dart';
import 'adw_file_view_controller.dart';
import 'adw_file_view_scope.dart';

/// Atomic header bar + inline tab bar + virtual banner for [AdwFileView].
///
/// {@category Universal Views}
class AdwFileHeaderBar extends StatefulWidget {
  final AdwFileViewController? controller;
  final AdwFileViewConfig? config;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;
  final bool isMobileLayout;
  final bool sidebarCollapsed;
  final bool sidebarSideBySide;
  final AdwSplitButton? viewSplitButton;
  final Widget? titleWidget;
  final List<Widget> extraStartActions;
  final List<Widget> extraEndActions;

  const AdwFileHeaderBar({
    super.key,
    this.controller,
    this.config,
    this.windowHandle,
    this.onClose,
    this.isMobileLayout = false,
    this.sidebarCollapsed = false,
    this.sidebarSideBySide = false,
    this.viewSplitButton,
    this.titleWidget,
    this.extraStartActions = const [],
    this.extraEndActions = const [],
  });

  @override
  State<AdwFileHeaderBar> createState() => _AdwFileHeaderBarState();
}

class _AdwFileHeaderBarState extends State<AdwFileHeaderBar>
    with WidgetsBindingObserver {
  final GlobalKey _pathMenuButtonKey = GlobalKey();
  bool _hasAllFilesAccess = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAllFilesAccess();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_hasAllFilesAccess) {
      _checkAllFilesAccess(reloadOnGrant: true);
    }
  }

  Future<void> _checkAllFilesAccess({bool reloadOnGrant = false}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final granted = await AdwPortal.hasAllFilesAccess();
    if (!mounted) return;
    if (granted != _hasAllFilesAccess) {
      setState(() => _hasAllFilesAccess = granted);
      if (granted && reloadOnGrant) {
        final controller =
            widget.controller ?? AdwFileViewScope.maybeOf(context)?.controller;
        final page = controller?.tabController.selectedPage;
        final tab = controller?.activeTab;
        if (controller != null && page != null && tab != null) {
          controller.navigateTabTo(page, tab, tab.currentPath);
        }
      }
    }
  }

  final GlobalKey _menuButtonKey = GlobalKey();

  void _showPrimaryMenu(
    BuildContext context,
    AdwFileViewController controller,
    AdwFileViewConfig config,
  ) {
    showAdwFilePrimaryMenu(
      context,
      anchorKey: _menuButtonKey,
      controller: controller,
      config: config,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = AdwFileViewScope.maybeOf(context);
    final controller = widget.controller ?? scope!.controller;
    final config = widget.config ?? scope?.config ?? const AdwFileViewConfig();
    final windowHandle = widget.windowHandle ?? scope?.windowHandle;
    final onClose = widget.onClose ?? scope?.onClose;
    final splitScope = AdwNavigationSplitViewScope.maybeOf(context);
    final bool isCollapsed = splitScope?.isCollapsed ?? false;
    final bool isMobilePlatform = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final activeTab = controller.activeTab;
    if (activeTab != null) {
      return ListenableBuilder(
        listenable: activeTab,
        builder: (context, _) => _buildHeader(
          context,
          controller: controller,
          config: config,
          windowHandle: windowHandle,
          onClose: onClose,
          splitScope: splitScope,
          isCollapsed: isCollapsed,
          isMobilePlatform: isMobilePlatform,
        ),
      );
    }
    return _buildHeader(
      context,
      controller: controller,
      config: config,
      windowHandle: windowHandle,
      onClose: onClose,
      splitScope: splitScope,
      isCollapsed: isCollapsed,
      isMobilePlatform: isMobilePlatform,
    );
  }

  Widget _buildHeader(
    BuildContext context, {
    required AdwFileViewController controller,
    required AdwFileViewConfig config,
    required AdwSubWindowHandle? windowHandle,
    required VoidCallback? onClose,
    required AdwNavigationSplitViewScope? splitScope,
    required bool isCollapsed,
    required bool isMobilePlatform,
  }) {
    final activeTab = controller.activeTab;
    final currentPath = activeTab?.currentPath ?? controller.backend.homePath;

    final pathBarWidget = AdwPathBar(
      controller: controller.pathBarController,
      location: currentPath,
      allowLocationEditing: config.enableLocationEditing,
      progress: (activeTab?.loading ?? false) ? 0.65 : null,
      selectAllOnFocus: true,
      editOnCurrentSegmentTap: true,
      searchPlaceholder: config.searchPlaceholder,
      segments: controller.backend
          .buildBreadcrumbs(
            currentPath,
            (path, isHome) => isHome
                ? (isMobilePlatform
                    ? config.icons.resolvePhone(context, size: 15)
                    : config.icons.resolveHome(context, size: 15))
                : config.icons.resolveDrive(context, size: 15),
          )
          .map(
            (segment) => segment.label == 'Internal Storage'
                ? AdwPathSegment(
                    label: config.labels.internalStorageLabel,
                    value: segment.value,
                    icon: segment.icon,
                    isRoot: segment.isRoot,
                  )
                : segment,
          )
          .toList(),
      suffix: GestureDetector(
        key: _pathMenuButtonKey,
        behavior: HitTestBehavior.opaque,
        onTap: () => showAdwFileFolderMenu(
          context,
          anchorKey: _pathMenuButtonKey,
          controller: controller,
          config: config,
        ),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: config.icons.resolveMore(context),
        ),
      ),
      onSegmentPressed: (segment) {
        final page = controller.tabController.selectedPage;
        final tab = controller.activeTab;
        if (page != null && tab != null) {
          controller.navigateTabTo(page, tab, segment.value);
        }
      },
      onLocationSubmitted: (value) {
        controller.handleLocationSubmitted(value);
        controller.activeTab?.itemViewController.requestFocus();
      },
      onSearchChanged: (value) {
        final tab = controller.activeTab;
        if (tab == null) return;
        tab.filterQuery = value;
        tab.notify();
      },
      onSearchClosed: () {
        final tab = controller.activeTab;
        if (tab == null) return;
        tab.filterVisible = false;
        tab.filterQuery = '';
        tab.notify();
        tab.itemViewController.requestFocus();
      },
    );

    final pathBar = config.enableDragAndDrop
        ? AdwDropTarget(
            onDragMove: (globalPos) {
              final hitSegment = controller.pathBarController
                  .segmentAtGlobalPosition(globalPos);
              final nextValue = (hitSegment != null &&
                      hitSegment.value != currentPath &&
                      !controller.activeDraggedPaths.contains(hitSegment.value))
                  ? hitSegment.value
                  : null;
              controller.pathBarController.dropTargetSegmentValue = nextValue;
            },
            onDragStateChanged: (over) {
              controller.pathBarDraggingOver = over;
              if (!over) {
                if (!controller.gridDraggingOver) {
                  controller.activeDraggedPaths = const <String>{};
                }
                controller.pathBarController.dropTargetSegmentValue = null;
              }
            },
            onDropAt: (files, text, globalPos) {
              final tab = controller.activeTab;
              if (tab == null) return;
              final hitSegment = controller.pathBarController
                  .segmentAtGlobalPosition(globalPos);
              final targetValue = hitSegment?.value ??
                  controller.pathBarController.dropTargetSegmentValue;
              if (targetValue == null || targetValue == tab.currentPath) {
                return;
              }
              final targetLabel = hitSegment?.label ??
                  (targetValue
                          .split(controller.backend.pathSeparator)
                          .where((s) => s.isNotEmpty)
                          .lastOrNull ??
                      targetValue);
              controller.handleDrop(
                tab,
                files,
                text,
                targetDir: targetValue,
                targetLabel: targetLabel,
              );
            },
            child: pathBarWidget,
          )
        : pathBarWidget;

    final effectiveViewSplitButton = widget.viewSplitButton ??
        AdwSplitButton(
          isFlat: true,
          icon: controller.viewMode == AdwItemViewMode.grid
              ? config.icons.resolveViewList(context)
              : config.icons.resolveViewGrid(context),
          onPressed: controller.toggleViewMode,
          menuBuilder: (popoverContext, handle) => buildAdwFileViewOptionsMenu(
            popoverContext,
            handle,
            controller: controller,
            config: config,
          ),
        );

    final searchButton = AdwButton(
      style: (activeTab?.filterVisible ?? false)
          ? AdwButtonStyle.standard
          : AdwButtonStyle.flat,
      width: 34,
      height: 34,
      padding: EdgeInsets.zero,
      onPressed: controller.toggleFilterBar,
      child: config.icons.resolveSearch(context),
    );

    final bool hasSubWindow = windowHandle != null || onClose != null;
    final bool isNativeSubWindow = windowHandle?.windowController != null;
    final VoidCallback? closeAction = onClose ?? windowHandle?.close;
    final bool showWindowControls =
        config.showWindowControls ?? (hasSubWindow ? isNativeSubWindow : true);
    final bool showStartWindowControls = widget.sidebarSideBySide
        ? false
        : (hasSubWindow ? showWindowControls : isCollapsed);
    final bool showEndWindowControls = showWindowControls;
    final bool showMobileBackClose = widget.isMobileLayout &&
        hasSubWindow &&
        !showWindowControls &&
        closeAction != null;
    final bool showOverlayCloseButton = !widget.isMobileLayout &&
        hasSubWindow &&
        !showWindowControls &&
        closeAction != null;

    final mobileStartActions = <Widget>[
      if (showMobileBackClose)
        AdwButton.flat(
          width: 34,
          height: 34,
          padding: EdgeInsets.zero,
          onPressed: closeAction,
          child: config.icons.resolveBack(context),
        )
      else if (isCollapsed && splitScope != null)
        AdwButton.flat(
          width: 34,
          height: 34,
          padding: EdgeInsets.zero,
          onPressed: splitScope.showSidebarPage,
          child: config.icons.resolveSidebar(context),
        ),
      if (config.showSidebar && !widget.sidebarSideBySide)
        AdwButton.flat(
          width: 34,
          height: 34,
          padding: EdgeInsets.zero,
          onPressed: () =>
              controller.toggleSidebar(collapsed: widget.sidebarCollapsed),
          child: config.icons.resolveSidebar(context),
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AdwHeaderBar(
          isFlat: true,
          showWindowControls: showWindowControls,
          showStartWindowControls: showStartWindowControls,
          showEndWindowControls: showEndWindowControls,
          start: widget.isMobileLayout
              ? (mobileStartActions.isEmpty
                  ? null
                  : (mobileStartActions.length == 1
                      ? mobileStartActions.first
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: mobileStartActions,
                        )))
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (config.showSidebar && !widget.sidebarSideBySide) ...[
                      AdwButton.flat(
                        width: 34,
                        height: 34,
                        padding: EdgeInsets.zero,
                        onPressed: () => controller.toggleSidebar(
                          collapsed: widget.sidebarCollapsed,
                        ),
                        child: config.icons.resolveSidebar(context),
                      ),
                      const SizedBox(width: 2),
                    ],
                    AdwButton.flat(
                      width: 34,
                      height: 34,
                      padding: EdgeInsets.zero,
                      onPressed: (activeTab?.canGoBack ?? false)
                          ? controller.goBack
                          : null,
                      child: config.icons.resolveBack(context),
                    ),
                    const SizedBox(width: 2),
                    AdwButton.flat(
                      width: 34,
                      height: 34,
                      padding: EdgeInsets.zero,
                      onPressed: (activeTab?.canGoForward ?? false)
                          ? controller.goForward
                          : null,
                      child: config.icons.resolveForward(context),
                    ),
                    ...widget.extraStartActions,
                  ],
                ),
          titleWidget: widget.titleWidget ?? pathBar,
          end: widget.isMobileLayout
              ? (config.enableSearch ? searchButton : null)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (config.enableSearch) ...[
                      searchButton,
                      const SizedBox(width: 4),
                    ],
                    effectiveViewSplitButton,
                    ...widget.extraEndActions,
                    if (!widget.sidebarSideBySide &&
                        (config.enableTabs ||
                            config.extraMenuItems != null)) ...[
                      const SizedBox(width: 4),
                      AdwButton.flat(
                        key: _menuButtonKey,
                        width: 34,
                        height: 34,
                        padding: EdgeInsets.zero,
                        onPressed: () =>
                            _showPrimaryMenu(context, controller, config),
                        child: config.icons.resolveMenu(context),
                      ),
                    ],
                    if (showOverlayCloseButton) ...[
                      const SizedBox(width: AdwMetrics.spacingSmall),
                      AdwWindowControlButton(
                        type: AdwWindowButtonType.close,
                        onPressed: closeAction,
                      ),
                    ],
                  ],
                ),
        ),
        if (!widget.isMobileLayout && config.enableTabs)
          AdwTabBar(
            controller: controller.tabController,
            autohide: true,
            isInline: true,
          ),
        if (config.showVirtualModeBanner && controller.backend.isVirtual)
          AdwBanner(
            title: Text(
              kIsWeb
                  ? 'Web demo mode — browsing a virtual in-memory filesystem'
                  : 'Virtual demo mode — browsing an in-memory filesystem',
            ),
            revealed: true,
          ),
        if (!kIsWeb &&
            defaultTargetPlatform == TargetPlatform.android &&
            !controller.backend.isVirtual &&
            !_hasAllFilesAccess)
          AdwBanner(
            title: Text(config.labels.limitedStorageBannerTitle),
            buttonLabel: config.labels.limitedStorageBannerAction,
            onButtonPressed: () {
              AdwPortal.requestAllFilesAccess();
            },
            revealed: true,
          ),
        if (!controller.backend.isVirtual &&
            controller.activeTab?.currentPath == 'trash:///' &&
            controller.trashHasItems)
          AdwBanner(
            title: const SizedBox.shrink(),
            buttonLabel: config.labels.emptyTrashLabel,
            onButtonPressed: () async {
              final confirmed =
                  await showAdwEmptyTrashConfirmationDialog(context);
              if (confirmed == true) {
                await controller.emptyTrash();
              }
            },
            revealed: true,
          ),
      ],
    );
  }
}
