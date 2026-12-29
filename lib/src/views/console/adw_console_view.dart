import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'adw_console_config.dart';
import 'adw_console_controller.dart';
import 'adw_console_header_bar.dart';
import 'adw_console_scope.dart';

/// Universal ready-to-use GNOME Console view built from atomic widgets.
///
/// Composes [AdwConsoleScope], [AdwToolbarView], [AdwConsoleHeaderBar], and
/// [AdwTerminalView] wired to [AdwConsoleController] and [AdwPty].
///
/// **Use cases:** Drop-in terminal emulator tabs, developer consoles, SSH/CLI
/// frontends, or as a starting point you can customize by replacing
/// [headerBar], [bottomBar], or individual sub-widgets.
///
/// ```dart
/// const AdwConsoleView()
/// ```
///
/// Configurable keyboard shortcuts for [AdwConsoleView].
///
/// Each field defaults to [adwDefaultShortcut], which uses the platform-aware
/// GNOME Console default (`Cmd` on macOS, `Ctrl` elsewhere). Pass a custom
/// [ShortcutActivator] to replace a binding, or `null` to disable it.
class AdwConsoleShortcuts {
  final ShortcutActivator? newTab;
  final ShortcutActivator? showAllTabs;
  final ShortcutActivator? closeTab;
  final ShortcutActivator? zoomIn;
  final ShortcutActivator? zoomOut;
  final ShortcutActivator? resetZoom;

  const AdwConsoleShortcuts({
    this.newTab = adwDefaultShortcut,
    this.showAllTabs = adwDefaultShortcut,
    this.closeTab = adwDefaultShortcut,
    this.zoomIn = adwDefaultShortcut,
    this.zoomOut = adwDefaultShortcut,
    this.resetZoom = adwDefaultShortcut,
  });
}

/// {@category Universal Views}
class AdwConsoleView extends StatefulWidget {
  final AdwConsoleController? controller;
  final AdwConsoleConfig config;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;
  final Widget? headerBar;
  final Widget? bottomBar;
  final Widget Function(
    BuildContext context,
    AdwConsoleController controller,
    Widget defaultTerminal,
  )? terminalBuilder;
  final List<Widget> extraHeaderStartActions;
  final List<Widget> extraHeaderEndActions;

  /// Configurable keyboard shortcuts for built-in console actions.
  final AdwConsoleShortcuts shortcuts;

  /// Optional extra keyboard shortcuts merged into this view's bindings.
  final Map<ShortcutActivator, VoidCallback>? extraShortcuts;

  const AdwConsoleView({
    super.key,
    this.controller,
    this.config = const AdwConsoleConfig(),
    this.windowHandle,
    this.onClose,
    this.headerBar,
    this.bottomBar,
    this.terminalBuilder,
    this.extraHeaderStartActions = const [],
    this.extraHeaderEndActions = const [],
    this.shortcuts = const AdwConsoleShortcuts(),
    this.extraShortcuts,
  });

  @override
  State<AdwConsoleView> createState() => _AdwConsoleViewState();
}

class _AdwConsoleViewState extends State<AdwConsoleView> {
  final AdwTabViewController _tabController = AdwTabViewController();
  final ValueNotifier<bool> _overviewOpen = ValueNotifier<bool>(false);
  final Map<AdwTabPage, AdwConsoleController> _tabSessions =
      <AdwTabPage, AdwConsoleController>{};
  final Map<AdwTabPage, VoidCallback> _tabListenerDisposers =
      <AdwTabPage, VoidCallback>{};
  final Set<AdwConsoleController> _ownedControllers = <AdwConsoleController>{};
  AdwConsoleController? _closingFallbackController;

  AdwConsoleController get _effectiveController {
    final selected = _tabController.selectedPage;
    if (selected != null && _tabSessions.containsKey(selected)) {
      return _tabSessions[selected]!;
    }
    if (_tabSessions.isNotEmpty) return _tabSessions.values.first;
    if (widget.controller != null) return widget.controller!;
    if (_closingFallbackController != null) return _closingFallbackController!;
    final created = AdwConsoleController(config: widget.config);
    _ownedControllers.add(created);
    _closingFallbackController = created;
    return created;
  }

  @override
  void initState() {
    super.initState();
    _tabController.onClosePage = _handleCloseTab;
    _tabController.addListener(_onTabSelectionChanged);
    _openTab(existingController: widget.controller);
  }

  void _attachPageListeners(AdwTabPage page, AdwConsoleController ctrl) {
    _tabListenerDisposers.remove(page)?.call();
    void syncTitle() {
      if (page.title != ctrl.title) {
        page.title = ctrl.title;
      }
    }

    ctrl.addListener(syncTitle);
    ctrl.terminalController.addListener(syncTitle);
    _tabListenerDisposers[page] = () {
      ctrl.removeListener(syncTitle);
      ctrl.terminalController.removeListener(syncTitle);
    };
    syncTitle();
  }

  @override
  void didUpdateWidget(covariant AdwConsoleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller &&
        _tabController.pages.isNotEmpty) {
      final firstPage = _tabController.pages.first;
      final oldCtrl = _tabSessions[firstPage];
      _tabListenerDisposers.remove(firstPage)?.call();

      final AdwConsoleController nextCtrl;
      if (widget.controller != null) {
        nextCtrl = widget.controller!;
      } else {
        nextCtrl = AdwConsoleController(config: widget.config);
        _ownedControllers.add(nextCtrl);
      }

      _tabSessions[firstPage] = nextCtrl;
      _attachPageListeners(firstPage, nextCtrl);
      if (widget.config.autoStart && !nextCtrl.hasStarted) {
        nextCtrl.startSession();
      }
      if (oldCtrl != null &&
          !identical(oldCtrl, nextCtrl) &&
          _ownedControllers.remove(oldCtrl)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          oldCtrl.dispose();
        });
      }
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabSelectionChanged);
    for (final detach in _tabListenerDisposers.values) {
      detach();
    }
    _tabListenerDisposers.clear();
    _tabController.dispose();
    _overviewOpen.dispose();
    for (final ctrl in _ownedControllers) {
      ctrl.dispose();
    }
    _ownedControllers.clear();
    _tabSessions.clear();
    _closingFallbackController = null;
    super.dispose();
  }

  void _onTabSelectionChanged() {
    if (mounted) setState(() {});
  }

  void _openTab({AdwConsoleController? existingController}) {
    final ctrl =
        existingController ?? AdwConsoleController(config: widget.config);
    if (existingController == null) {
      _ownedControllers.add(ctrl);
    }
    if (widget.config.autoStart && !ctrl.hasStarted) {
      ctrl.startSession();
    }
    late final AdwTabPage page;
    page = AdwTabPage(
      title: ctrl.title,
      child: Builder(
        builder: (ctx) => _buildTerminalFor(ctx, _tabSessions[page] ?? ctrl),
      ),
    );
    _tabSessions[page] = ctrl;
    _attachPageListeners(page, ctrl);
    if (identical(_closingFallbackController, ctrl)) {
      _closingFallbackController = null;
    }
    _tabController.addPage(page);
    _tabController.selectPage(page);
  }

  bool _handleCloseTab(AdwTabPage page) {
    _tabListenerDisposers.remove(page)?.call();
    final ctrl = _tabSessions.remove(page);
    final bool shouldDisposeCtrl =
        ctrl != null && _ownedControllers.remove(ctrl);
    if (_tabSessions.isEmpty && ctrl != null) {
      _closingFallbackController = ctrl;
    }
    if (shouldDisposeCtrl) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (identical(_closingFallbackController, ctrl)) {
          _closingFallbackController = null;
        }
        ctrl.dispose();
      });
    }
    if (_tabController.pages.length <= 1) {
      final closeAction = widget.onClose ?? widget.windowHandle?.close;
      if (closeAction != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => closeAction());
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _tabController.pages.isEmpty) {
            _openTab();
          }
        });
      }
    }
    return true;
  }

  Future<void> _handleOpenInFileManager(AdwConsoleController controller) async {
    final opened = await controller.openCurrentDirectoryInFileManager();
    if (!opened && mounted) {
      AdwToastOverlay.maybeOf(context)?.addToast(
        AdwToast(
          title: Text(widget.config.webFileManagerUnsupportedMessage),
        ),
      );
    }
  }

  Widget _buildTerminalFor(
      BuildContext context, AdwConsoleController controller) {
    final config = widget.config;
    final defaultTerminal = ValueListenableBuilder<int>(
      valueListenable: controller.zoomNotifier,
      builder: (context, zoom, _) => AdwTerminalView(
        controller: controller.terminalController,
        fontSize: config.baseFontSize * zoom / 100.0,
        readOnly: config.readOnly,
        autofocus: config.autofocus,
        padding: config.terminalPadding,
        enableFontZoomShortcuts: false,
        onInput: controller.sendInput,
        onResize: controller.resize,
        onOpenInFileManager: config.enableOpenInFileManager
            ? () => _handleOpenInFileManager(controller)
            : null,
        contextMenuBuilder: config.terminalContextMenuBuilder,
      ),
    );

    return widget.terminalBuilder != null
        ? widget.terminalBuilder!(context, controller, defaultTerminal)
        : defaultTerminal;
  }

  @override
  Widget build(BuildContext context) {
    final controller = _effectiveController;
    final config = widget.config;

    return AdwConsoleScope(
      controller: controller,
      config: config,
      windowHandle: widget.windowHandle,
      onClose: widget.onClose,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 600.0;
          final bool tabsEnabled = config.enableTabs;

          final headerEndActions = <Widget>[
            ...widget.extraHeaderEndActions,
          ];

          final headerStartActions = <Widget>[
            ...widget.extraHeaderStartActions,
            if (tabsEnabled && !isNarrow)
              AdwButton.flat(
                width: 34,
                height: 34,
                padding: EdgeInsets.zero,
                onPressed: _openTab,
                child: config.icons.resolveNewTab(context),
              ),
          ];

          final headerWidget = config.showHeaderBar
              ? (widget.headerBar ??
                  AdwConsoleHeaderBar(
                    extraStartActions: headerStartActions,
                    extraEndActions: headerEndActions,
                  ))
              : null;

          final Widget? topBar = headerWidget == null
              ? null
              : (tabsEnabled && !isNarrow
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        headerWidget,
                        AdwTabBar(
                          controller: _tabController,
                          autohide: true,
                        ),
                      ],
                    )
                  : headerWidget);

          final Widget? effectiveBottomBar = widget.bottomBar ??
              (tabsEnabled && isNarrow
                  ? AdwTabBottomBar(
                      controller: _tabController,
                      onOverviewPressed: () => _overviewOpen.value = true,
                      showNewTabButton: true,
                      onNewTabPressed: _openTab,
                      respectBottomSafeArea: false,
                    )
                  : null);

          final mainContent = AdwToolbarView(
            topBarStyle: AdwToolbarStyle.raised,
            bottomBarStyle: AdwToolbarStyle.raised,
            bottomSafeArea: effectiveBottomBar != null,
            bottomBarBackgroundColor: effectiveBottomBar != null
                ? AdwTheme.of(context).colors.headerBarBackground
                : null,
            topBar: topBar,
            bottomBar: effectiveBottomBar,
            content: tabsEnabled
                ? AdwTabView(
                    controller: _tabController,
                    enableCloseShortcut: false,
                  )
                : _buildTerminalFor(context, controller),
          );

          final shortcuts = widget.shortcuts;
          final bindings = <ShortcutActivator, VoidCallback>{};
          addAdwZoomShortcuts(
            bindings,
            onZoomIn: () => _effectiveController.zoomIn(),
            onZoomOut: () => _effectiveController.zoomOut(),
            onResetZoom: () => _effectiveController.resetZoom(),
            zoomIn: shortcuts.zoomIn,
            zoomOut: shortcuts.zoomOut,
            resetZoom: shortcuts.resetZoom,
          );

          if (!tabsEnabled) {
            return AdwShortcutScope(
              debugLabel: 'AdwConsoleView',
              bindings: bindings,
              extraShortcuts: widget.extraShortcuts,
              child: mainContent,
            );
          }

          addAdwShortcut(
            bindings,
            shortcuts.newTab,
            adwPrimaryActivator(LogicalKeyboardKey.keyT, shift: true),
            _openTab,
          );
          addAdwShortcut(
            bindings,
            shortcuts.showAllTabs,
            adwPrimaryActivator(LogicalKeyboardKey.keyO, shift: true),
            () => _overviewOpen.value = true,
          );
          addAdwShortcut(
            bindings,
            shortcuts.closeTab,
            adwPrimaryActivator(LogicalKeyboardKey.keyW, shift: true),
            () {
              final page = _tabController.selectedPage;
              if (page != null && _tabController.nPages > 1) {
                _tabController.closePage(page);
              }
            },
          );

          final isCollapsed =
              AdwNavigationSplitViewScope.maybeOf(context)?.isCollapsed ??
                  false;
          final bool hasSubWindow =
              widget.windowHandle != null || widget.onClose != null;
          final bool isNativeSubWindow =
              widget.windowHandle?.isNativeWindow ?? false;
          final bool showOverviewWindowControls = config.showWindowControls ??
              (hasSubWindow ? isNativeSubWindow : true);

          return AdwShortcutScope(
            debugLabel: 'AdwConsoleView',
            bindings: bindings,
            extraShortcuts: widget.extraShortcuts,
            child: ValueListenableBuilder<bool>(
              valueListenable: _overviewOpen,
              builder: (context, overviewOpen, _) => AdwTabOverview(
                controller: _tabController,
                open: overviewOpen,
                onOpenChanged: (v) => _overviewOpen.value = v,
                enableNewTab: true,
                newTabLabel: config.labels.newTabLabel,
                tabCountLabelBuilder: config.labels.tabCountLabelBuilder,
                onCreateTab: _openTab,
                showThumbnailIcons: false,
                showStartWindowControls:
                    hasSubWindow ? showOverviewWindowControls : isCollapsed,
                showEndWindowControls: showOverviewWindowControls,
                thumbnailBuilder: (thumbContext, page) =>
                    _AdwConsoleTabThumbnail(
                  session: _tabSessions[page],
                ),
                child: mainContent,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AdwConsoleTabThumbnail extends StatelessWidget {
  final AdwConsoleController? session;

  const _AdwConsoleTabThumbnail({required this.session});

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final ctrl = session;
    if (ctrl == null) {
      return ColoredBox(color: theme.colors.viewBackground);
    }

    return ListenableBuilder(
      listenable: ctrl.terminalController,
      builder: (context, _) {
        final term = ctrl.terminalController;
        final total = term.totalLines;
        final visibleRows = term.rows.clamp(1, 40);
        final startRow = total > visibleRows ? total - visibleRows : 0;
        final buf = StringBuffer();
        for (int r = startRow; r < total; r++) {
          final cells = term.lineAt(r);
          int end = cells.length;
          while (end > 0 && cells[end - 1].charCode <= 32) {
            end--;
          }
          for (int c = 0; c < end; c++) {
            final code = cells[c].charCode;
            buf.writeCharCode(code > 0 ? code : 32);
          }
          if (r < total - 1) buf.writeln();
        }
        return ColoredBox(
          color: theme.colors.viewBackground,
          child: Padding(
            padding: const EdgeInsets.all(14.0),
            child: Text(
              buf.toString(),
              softWrap: false,
              overflow: TextOverflow.clip,
              style: theme.typography.body.copyWith(
                fontFamily: 'monospace',
                fontSize: ctrl.effectiveFontSize,
                height: 1.25,
                color: theme.colors.windowForeground,
              ),
            ),
          ),
        );
      },
    );
  }
}
