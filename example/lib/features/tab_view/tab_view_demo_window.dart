import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

/// Opens a secondary native [AdwWindow] showcasing `AdwTabView`, `AdwTabBar`,
/// `AdwTabOverview`, and `AdwTabButton` with 1:1 parity to `adwaita-1-demo`.
AdwTabViewController openTabViewDemoWindow(
  BuildContext context, {
  bool createInitialTab = true,
}) {
  final initialTitle = AppLocalizations.of(context)!.tabViewDemoTitle;
  return _openTabViewDemoWindow(
    context: context,
    initialTitle: initialTitle,
    createInitialTab: createInitialTab,
  );
}

AdwTabViewController _openTabViewDemoWindow({
  BuildContext? context,
  required String initialTitle,
  bool createInitialTab = true,
}) {
  final tabController = AdwTabViewController();
  late final AdwSubWindowHandle windowHandle;
  tabController.onEmpty = () {
    windowHandle.close();
  };
  tabController.onCreateWindow = (page) {
    return _openTabViewDemoWindow(
      initialTitle: initialTitle,
      createInitialTab: false,
    );
  };

  windowHandle = AdwSubWindowManager.instance.openWindow(
    context: context,
    size: const Size(800, 600),
    title: initialTitle,
    builder: (windowContext, handle) => _TabViewDemoWindowContent(
      controller: tabController,
      windowHandle: handle,
      createInitialTab: createInitialTab,
      onOpenNewWindow: ({bool createInitialTab = true}) =>
          _openTabViewDemoWindow(
        context: windowContext,
        initialTitle: AppLocalizations.of(windowContext)!.tabViewDemoTitle,
        createInitialTab: createInitialTab,
      ),
    ),
  );
  return tabController;
}

class _TabPageMeta {
  int colorIndex;
  bool hasIcon;
  int iconIndex;
  bool hasIndicator;
  bool isMuted;

  _TabPageMeta({
    required this.colorIndex,
    this.hasIcon = true,
    required this.iconIndex,
    this.hasIndicator = false,
    this.isMuted = false,
  });
}

class _TabViewDemoWindowContent extends StatefulWidget {
  final AdwTabViewController controller;
  final AdwSubWindowHandle windowHandle;
  final bool createInitialTab;
  final AdwTabViewController Function({bool createInitialTab}) onOpenNewWindow;

  const _TabViewDemoWindowContent({
    required this.controller,
    required this.windowHandle,
    required this.createInitialTab,
    required this.onOpenNewWindow,
  });

  @override
  State<_TabViewDemoWindowContent> createState() =>
      _TabViewDemoWindowContentState();
}

class _TabViewDemoWindowContentState extends State<_TabViewDemoWindowContent> {
  static int _globalTabCounter = 1;
  static int _globalColorCounter = 0;

  static const List<DemoIconType> _demoSymbolicIcons = <DemoIconType>[
    DemoIconType.clockWorld,
    DemoIconType.clockAlarm,
    DemoIconType.clockStopwatch,
    DemoIconType.clockTimer,
    DemoIconType.viewSwitcher,
    DemoIconType.tabView,
  ];

  bool _initialized = false;
  bool _disposed = false;
  bool _overviewOpen = false;
  AdwPopoverHandle? _contextMenuHandle;

  @override
  void initState() {
    super.initState();
    widget.controller.onIndicatorActivated = _handleIndicatorActivated;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      if (widget.createInitialTab && widget.controller.nPages == 0) {
        _addNewTab();
        _addNewTab();
        _addNewTab();
        widget.controller.selectPage(widget.controller.pages.first);
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _contextMenuHandle?.dismiss();
    _contextMenuHandle = null;
    widget.controller.onIndicatorActivated = null;
    widget.controller.onEmpty = null;
    widget.controller.onCreateWindow = null;
    final remainingPages = List<AdwTabPage>.of(widget.controller.pages);
    widget.controller.dispose();
    for (final page in remainingPages) {
      page.dispose();
    }
    super.dispose();
  }

  static Color _resolveTabPageColor(int colorIndex, AdwThemeData theme) {
    final idx = colorIndex % 8;
    if (idx == 7) {
      return theme.colors.isDark
          ? theme.colors.dialogBackground
          : AdwColors.light1;
    }
    const hues = <double>[
      211.0,
      138.0,
      48.0,
      28.0,
      356.0,
      280.0,
      25.0,
    ];
    const sats = <double>[0.86, 0.65, 0.90, 0.92, 0.78, 0.60, 0.45];
    return HSLColor.fromAHSL(
      1.0,
      hues[idx],
      sats[idx],
      theme.colors.isDark ? 0.20 : 0.92,
    ).toColor();
  }

  void _syncPageAppearance(
    AdwTabPage page,
    AdwThemeData theme,
    AppLocalizations l10n,
  ) {
    final meta = page.userData as _TabPageMeta?;
    if (meta == null) return;
    page.thumbnailColor = _resolveTabPageColor(meta.colorIndex, theme);
    page.icon = meta.hasIcon
        ? DemoWidgetIcon(
            _demoSymbolicIcons[meta.iconIndex % _demoSymbolicIcons.length],
            size: 16,
          )
        : null;
    if (meta.hasIndicator) {
      page.indicatorIcon = AdwAudioIndicatorIcon(isMuted: meta.isMuted);
      page.indicatorTooltip =
          meta.isMuted ? l10n.tabViewUnmuteTab : l10n.tabViewMuteTab;
    } else {
      page.indicatorIcon = null;
      page.indicatorTooltip = null;
    }
  }

  void _handleIndicatorActivated(AdwTabPage page) {
    if (!mounted) return;
    final meta = page.userData as _TabPageMeta?;
    if (meta == null || !meta.hasIndicator) return;
    meta.isMuted = !meta.isMuted;
    _syncPageAppearance(
        page, AdwTheme.of(context), AppLocalizations.of(context)!);
  }

  AdwTabPage _createPage({
    required String title,
    required _TabPageMeta meta,
  }) {
    final theme = AdwTheme.of(context);
    final l10n = AppLocalizations.of(context)!;
    late final AdwTabPage page;
    page = AdwTabPage(
      title: title,
      userData: meta,
      child: Builder(
        builder: (pageContext) {
          final pageTheme = AdwTheme.of(pageContext);
          final bgColor = _resolveTabPageColor(meta.colorIndex, pageTheme);
          if (page.thumbnailColor != bgColor) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!_disposed &&
                  widget.controller.pages.contains(page) &&
                  page.thumbnailColor != bgColor) {
                page.thumbnailColor = bgColor;
              }
            });
          }
          return _TabViewDemoPageBody(
            page: page,
            backgroundColor: bgColor,
          );
        },
      ),
    );
    _syncPageAppearance(page, theme, l10n);
    return page;
  }

  void _addNewTab() {
    final l10n = AppLocalizations.of(context)!;
    final num = _globalTabCounter++;
    final colorIdx = _globalColorCounter++;
    final meta = _TabPageMeta(
      colorIndex: colorIdx,
      hasIcon: true,
      iconIndex: colorIdx,
    );
    final page = _createPage(
      title: l10n.tabViewTabLabel(num),
      meta: meta,
    );
    widget.controller.addPage(page, select: true);
  }

  void _duplicateTab(AdwTabPage source) {
    final srcMeta = source.userData as _TabPageMeta?;
    final meta = _TabPageMeta(
      colorIndex: srcMeta?.colorIndex ?? (_globalColorCounter++),
      hasIcon: srcMeta?.hasIcon ?? true,
      iconIndex: srcMeta?.iconIndex ?? 0,
      hasIndicator: srcMeta?.hasIndicator ?? false,
      isMuted: srcMeta?.isMuted ?? false,
    );
    final copy = _createPage(title: source.title, meta: meta)
      ..loading = source.loading
      ..needsAttention = source.needsAttention;
    final idx = widget.controller.pages.indexOf(source);
    widget.controller.insertPage(copy, idx + 1, select: true);
  }

  void _showContextMenu(
    BuildContext context,
    AdwTabPage page,
    Offset globalPosition,
  ) {
    _dismissContextMenu();
    final theme = AdwTheme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final meta = page.userData as _TabPageMeta?;

    final handle = showAdwPopover(
      context: context,
      anchorRect: Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
      parentAnchor: AdwPopoverAnchor.bottomLeft,
      childAnchor: AdwPopoverAnchor.topLeft,
      offset: Offset.zero,
      constraints: const BoxConstraints(
        minWidth: 220,
        maxWidth: 220,
        maxHeight: 520,
      ),
      onDismiss: () {
        if (mounted) {
          _contextMenuHandle = null;
        }
      },
      builder: (popoverContext, handle) {
        return AdwPopoverSurface(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!page.pinned) ...[
                  AdwPopoverMenuItem(
                    label: l10n.tabViewMoveToNewWindow,
                    enabled: widget.controller.nPages > 1,
                    onTap: () {
                      handle.dismiss();
                      final target =
                          widget.onOpenNewWindow(createInitialTab: false);
                      widget.controller.transferPage(page, target);
                    },
                  ),
                  AdwPopoverMenuItem(
                    label: l10n.tabViewDuplicate,
                    onTap: () {
                      handle.dismiss();
                      _duplicateTab(page);
                    },
                  ),
                  const AdwPopoverDivider(),
                ],
                AdwPopoverMenuItem(
                  label:
                      page.pinned ? l10n.tabViewUnpinTab : l10n.tabViewPinTab,
                  onTap: () {
                    handle.dismiss();
                    widget.controller.setPagePinned(page, !page.pinned);
                  },
                ),
                const AdwPopoverDivider(),
                AdwPopoverMenuItem(
                  label: l10n.tabViewIcon,
                  checked: meta?.hasIcon ?? false,
                  onTap: () {
                    if (meta != null) {
                      meta.hasIcon = !meta.hasIcon;
                      _syncPageAppearance(page, theme, l10n);
                    }
                    handle.dismiss();
                  },
                ),
                AdwPopoverMenuItem(
                  label: l10n.tabViewRefreshIcon,
                  enabled: meta?.hasIcon ?? false,
                  onTap: () {
                    if (meta != null) {
                      meta.iconIndex++;
                      _syncPageAppearance(page, theme, l10n);
                    }
                    handle.dismiss();
                  },
                ),
                const AdwPopoverDivider(),
                AdwPopoverMenuItem(
                  label: l10n.tabViewLoading,
                  checked: page.loading,
                  onTap: () {
                    page.loading = !page.loading;
                    handle.dismiss();
                  },
                ),
                AdwPopoverMenuItem(
                  label: l10n.tabViewNeedsAttention,
                  checked: page.needsAttention,
                  onTap: () {
                    page.needsAttention = !page.needsAttention;
                    handle.dismiss();
                  },
                ),
                AdwPopoverMenuItem(
                  label: l10n.tabViewIndicator,
                  checked: meta?.hasIndicator ?? false,
                  onTap: () {
                    if (meta != null) {
                      meta.hasIndicator = !meta.hasIndicator;
                      _syncPageAppearance(page, theme, l10n);
                    }
                    handle.dismiss();
                  },
                ),
                if (!page.pinned) ...[
                  const AdwPopoverDivider(),
                  AdwPopoverMenuItem(
                    label: l10n.tabViewCloseOtherTabs,
                    enabled: widget.controller.unpinnedPages.length > 1,
                    onTap: () {
                      handle.dismiss();
                      widget.controller.closeOtherPages(page);
                    },
                  ),
                  AdwPopoverMenuItem(
                    label: l10n.tabViewCloseLeft,
                    enabled: widget.controller.unpinnedPages.indexOf(page) > 0,
                    onTap: () {
                      handle.dismiss();
                      widget.controller.closePagesBefore(page);
                    },
                  ),
                  AdwPopoverMenuItem(
                    label: l10n.tabViewCloseRight,
                    enabled: widget.controller.unpinnedPages.indexOf(page) <
                        widget.controller.unpinnedPages.length - 1,
                    onTap: () {
                      handle.dismiss();
                      widget.controller.closePagesAfter(page);
                    },
                  ),
                  const AdwPopoverDivider(),
                  AdwPopoverMenuItem(
                    label: l10n.tabViewClose,
                    onTap: () {
                      handle.dismiss();
                      widget.controller.closePage(page);
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );

    if (mounted && handle.isOpen) {
      _contextMenuHandle = handle;
    } else {
      handle.dismiss();
    }
  }

  void _dismissContextMenu() {
    _contextMenuHandle?.dismiss();
    _contextMenuHandle = null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final fg = theme.colors.windowForeground;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth <= 600;

        return AdwTabOverview(
          controller: widget.controller,
          open: _overviewOpen,
          onOpenChanged: (open) => setState(() => _overviewOpen = open),
          enableNewTab: true,
          newTabLabel: l10n.shortcutsNewTab,
          tabCountLabelBuilder: (count) => l10n.tabViewCount(count),
          onCreateTab: _addNewTab,
          onContextMenu: (_, page, pos) => _showContextMenu(context, page, pos),
          thumbnailBuilder: (thumbContext, page) {
            final meta = page.userData as _TabPageMeta?;
            final bgColor = meta != null
                ? _resolveTabPageColor(
                    meta.colorIndex, AdwTheme.of(thumbContext))
                : (page.thumbnailColor ??
                    AdwTheme.of(thumbContext).colors.windowBackground);
            return ColoredBox(
              color: bgColor,
              child: Center(
                child: Container(
                  width: 192,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AdwTheme.of(thumbContext)
                        .colors
                        .windowForeground
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    page.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AdwTheme.of(thumbContext).typography.body,
                  ),
                ),
              ),
            );
          },
          child: AdwToolbarView(
            topBarStyle: AdwToolbarStyle.raised,
            bottomBarStyle: AdwToolbarStyle.raised,
            bottomSafeArea: isNarrow,
            bottomBarBackgroundColor:
                isNarrow ? theme.colors.headerBarBackground : null,
            bottomBar: isNarrow
                ? AdwTabBottomBar(
                    controller: widget.controller,
                    onOverviewPressed: () =>
                        setState(() => _overviewOpen = true),
                    showNewTabButton: true,
                    onNewTabPressed: _addNewTab,
                    showTopBorder: false,
                    respectBottomSafeArea: false,
                  )
                : null,
            topBar: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AdwHeaderBar(
                  isFlat: true,
                  showWindowControls: widget.windowHandle.isNativeWindow,
                  title: Text(l10n.tabViewDemoTitle),
                  start: !widget.windowHandle.isNativeWindow
                      ? AdwButton.flat(
                          width: 34,
                          height: 34,
                          padding: EdgeInsets.zero,
                          onPressed: () => widget.windowHandle.close(),
                          child: AdwIcon(
                            AdwIcons.go_previous_symbolic,
                            size: 16,
                            color: fg,
                          ),
                        )
                      : AdwButton.flat(
                          width: 34,
                          height: 34,
                          padding: EdgeInsets.zero,
                          onPressed: () => widget.onOpenNewWindow(
                            createInitialTab: true,
                          ),
                          child: AdwWindowNewIcon(size: 16, color: fg),
                        ),
                  end: isNarrow
                      ? null
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AdwButton.flat(
                              width: 34,
                              height: 34,
                              padding: EdgeInsets.zero,
                              onPressed: _addNewTab,
                              child: AdwTabNewIcon(size: 16, color: fg),
                            ),
                            const SizedBox(width: 6),
                            AdwButton.flat(
                              width: 34,
                              height: 34,
                              padding: EdgeInsets.zero,
                              onPressed: () =>
                                  setState(() => _overviewOpen = true),
                              child: AdwViewGridIcon(size: 16, color: fg),
                            ),
                          ],
                        ),
                ),
                if (!isNarrow)
                  AdwTabBar(
                    controller: widget.controller,
                    autohide: true,
                    isInline: true,
                    onContextMenu: (_, page, pos) =>
                        _showContextMenu(context, page, pos),
                  ),
              ],
            ),
            content: AdwTabView(
              controller: widget.controller,
              onNewTabShortcut: _addNewTab,
              onNewWindowShortcut: () =>
                  widget.onOpenNewWindow(createInitialTab: true),
            ),
          ),
        );
      },
    );
  }
}

class _TabViewDemoPageBody extends StatefulWidget {
  final AdwTabPage page;
  final Color backgroundColor;

  const _TabViewDemoPageBody({
    required this.page,
    required this.backgroundColor,
  });

  @override
  State<_TabViewDemoPageBody> createState() => _TabViewDemoPageBodyState();
}

class _TabViewDemoPageBodyState extends State<_TabViewDemoPageBody> {
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.page.title);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: widget.backgroundColor,
      child: Center(
        child: SizedBox(
          width: 192,
          child: AdwEntry(
            controller: _textController,
            onChanged: (val) => widget.page.title = val,
          ),
        ),
      ),
    );
  }
}
