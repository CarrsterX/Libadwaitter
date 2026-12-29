import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'adw_text_editor_backend.dart';
import 'adw_text_editor_config.dart';
import 'adw_text_editor_controller.dart';
import 'adw_text_editor_dialogs.dart';
import 'adw_text_editor_find_bar.dart';
import 'adw_text_editor_header_bar.dart';
import 'adw_text_editor_scope.dart';
import 'adw_text_editor_status_bar.dart';

/// Configurable keyboard shortcuts for [AdwTextEditorView].
///
/// Each field defaults to [adwDefaultShortcut], which uses the platform-aware
/// GNOME Text Editor default (`Cmd` on macOS, `Ctrl` elsewhere). Pass a custom
/// [ShortcutActivator] to replace a binding, or `null` to disable it.
class AdwTextEditorShortcuts {
  final ShortcutActivator? newDocument;
  final ShortcutActivator? showAllTabs;
  final ShortcutActivator? open;
  final ShortcutActivator? save;
  final ShortcutActivator? saveAs;
  final ShortcutActivator? find;
  final ShortcutActivator? findReplace;
  final ShortcutActivator? closeTab;
  final ShortcutActivator? zoomIn;
  final ShortcutActivator? zoomOut;
  final ShortcutActivator? resetZoom;

  const AdwTextEditorShortcuts({
    this.newDocument = adwDefaultShortcut,
    this.showAllTabs = adwDefaultShortcut,
    this.open = adwDefaultShortcut,
    this.save = adwDefaultShortcut,
    this.saveAs = adwDefaultShortcut,
    this.find = adwDefaultShortcut,
    this.findReplace = adwDefaultShortcut,
    this.closeTab = adwDefaultShortcut,
    this.zoomIn = adwDefaultShortcut,
    this.zoomOut = adwDefaultShortcut,
    this.resetZoom = adwDefaultShortcut,
  });
}

/// Universal ready-to-use GNOME Text Editor view built from atomic widgets.
///
/// Composes [AdwTextEditorScope], [AdwToolbarView], [AdwTextEditorHeaderBar],
/// [AdwTextEditorFindBar], [AdwTabView], [AdwSourceView], and
/// [AdwTextEditorStatusBar] wired to [AdwTextEditorController] and
/// [AdwTextEditorBackend].
///
/// **Use cases:** Multi-tab code/text editors, configuration editors, scratchpad
/// notes, or in-app script editors.
///
/// ```dart
/// const AdwTextEditorView()
/// ```
///
/// {@category Universal Views}
class AdwTextEditorView extends StatefulWidget {
  final AdwTextEditorController? controller;
  final AdwTextEditorConfig config;
  final AdwTextEditorBackend? backend;
  final String? initialContent;
  final String? initialTitle;
  final String? initialFilePath;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;
  final Widget? headerBar;
  final Widget? findBar;
  final Widget? statusBar;
  final Widget? bottomBar;
  final Widget Function(
    BuildContext context,
    AdwTextDocumentTab tab,
    Widget defaultEditor,
  )? editorBuilder;
  final List<Widget> extraHeaderStartActions;
  final List<Widget> extraHeaderEndActions;

  /// Configurable keyboard shortcuts for built-in text editor actions.
  final AdwTextEditorShortcuts shortcuts;

  /// Optional extra keyboard shortcuts merged into this view's
  /// [AdwShortcutScope] bindings (overrides matching defaults).
  final Map<ShortcutActivator, VoidCallback>? extraShortcuts;

  const AdwTextEditorView({
    super.key,
    this.controller,
    this.config = const AdwTextEditorConfig(),
    this.backend,
    this.initialContent,
    this.initialTitle,
    this.initialFilePath,
    this.windowHandle,
    this.onClose,
    this.headerBar,
    this.findBar,
    this.statusBar,
    this.bottomBar,
    this.editorBuilder,
    this.extraHeaderStartActions = const [],
    this.extraHeaderEndActions = const [],
    this.shortcuts = const AdwTextEditorShortcuts(),
    this.extraShortcuts,
  });

  @override
  State<AdwTextEditorView> createState() => _AdwTextEditorViewState();
}

class _AdwTextEditorViewState extends State<AdwTextEditorView> {
  AdwTextEditorController? _ownedController;
  AdwTextEditorController? _wiredController;
  Widget Function(BuildContext context, AdwTextDocumentTab tab)?
      _wiredTabBodyBuilder;
  bool Function(AdwTabPage page)? _wiredOnClosePage;
  VoidCallback? _wiredOnEmpty;
  void Function(String message)? _wiredOnToast;
  final Set<String> _closingTabIds = <String>{};

  AdwTextEditorController get _effectiveController =>
      widget.controller ?? _ownedController!;

  Map<ShortcutActivator, VoidCallback> _buildShortcuts(
    AdwTextEditorController controller,
    AdwTextEditorConfig config,
    AdwTextDocumentTab? activeTab,
  ) {
    final shortcuts = widget.shortcuts;
    final bindings = <ShortcutActivator, VoidCallback>{};
    if (config.enableMultipleTabs) {
      addAdwShortcut(
        bindings,
        shortcuts.newDocument,
        adwPrimaryActivator(LogicalKeyboardKey.keyN),
        () => controller.newDocument(),
      );
      addAdwShortcut(
        bindings,
        shortcuts.showAllTabs,
        adwPrimaryActivator(LogicalKeyboardKey.keyO, shift: true),
        controller.showAllTabs,
      );
    }
    if (config.enablePortalOpenSave) {
      addAdwShortcut(
        bindings,
        shortcuts.open,
        adwPrimaryActivator(LogicalKeyboardKey.keyO),
        controller.openWithPortal,
      );
    }
    if (!config.readOnly && config.enablePortalOpenSave) {
      addAdwShortcut(
        bindings,
        shortcuts.save,
        adwPrimaryActivator(LogicalKeyboardKey.keyS),
        controller.saveActiveDocument,
      );
      addAdwShortcut(
        bindings,
        shortcuts.saveAs,
        adwPrimaryActivator(LogicalKeyboardKey.keyS, shift: true),
        controller.saveActiveDocumentAs,
      );
    }
    if (config.enableFindReplace) {
      addAdwShortcut(
        bindings,
        shortcuts.find,
        adwPrimaryActivator(LogicalKeyboardKey.keyF),
        () => controller.activeTab?.openFind(),
      );
    }
    if (config.enableFindReplace && !config.readOnly) {
      addAdwShortcut(
        bindings,
        shortcuts.findReplace,
        adwPrimaryActivator(LogicalKeyboardKey.keyH),
        () => controller.activeTab?.openFind(withReplace: true),
      );
    }
    if (config.enableMultipleTabs) {
      addAdwShortcut(
        bindings,
        shortcuts.closeTab,
        adwPrimaryActivator(LogicalKeyboardKey.keyW),
        () {
          if (activeTab != null) {
            _requestCloseTab(activeTab);
          }
        },
      );
    }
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

  void _initializeEmptyController(AdwTextEditorController controller) {
    if (controller.tabs.isNotEmpty) return;
    if (widget.initialFilePath != null && widget.initialFilePath!.isNotEmpty) {
      final path = widget.initialFilePath!;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || !identical(_effectiveController, controller)) return;
        final opened = await controller.openFileFromPath(path);
        if (!mounted || !identical(_effectiveController, controller)) return;
        if (opened == null && controller.tabs.isEmpty) {
          controller.newDocument(
            title: widget.initialTitle,
            initialContent: widget.initialContent ?? '',
          );
        }
      });
    } else {
      controller.newDocument(
        title: widget.initialTitle,
        initialContent: widget.initialContent ?? '',
      );
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _ownedController = AdwTextEditorController(
        backend: widget.backend,
        config: widget.config,
      );
    }
    _wireController(_effectiveController);
    _initializeEmptyController(_effectiveController);
  }

  void _unwireController(AdwTextEditorController? controller) {
    if (controller == null) return;
    if (identical(controller.tabBodyBuilder, _wiredTabBodyBuilder)) {
      controller.tabBodyBuilder = null;
    }
    if (identical(controller.tabController.onClosePage, _wiredOnClosePage)) {
      controller.tabController.onClosePage = null;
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
      _wiredOnClosePage = null;
      _wiredOnEmpty = null;
      _wiredOnToast = null;
    }
  }

  void _wireController(AdwTextEditorController controller) {
    if (!identical(_wiredController, controller)) {
      _unwireController(_wiredController);
    }
    Widget buildTabBody(BuildContext context, AdwTextDocumentTab tab) {
      final content = _buildTabEditor(tab);
      if (AdwTextEditorScope.maybeOf(context) != null) {
        return content;
      }
      return AdwTextEditorScope(
        controller: controller,
        config: widget.config,
        windowHandle: widget.windowHandle,
        onClose: widget.onClose,
        child: content,
      );
    }

    bool handleClosePage(AdwTabPage page) {
      final tab =
          controller.tabs.where((t) => t.id == page.userData).firstOrNull;
      if (tab == null) return true;
      if (!tab.isModified) {
        controller.closeTabImmediate(tab);
        return false;
      }
      _requestCloseTab(tab);
      return false;
    }

    void handleEmpty() {
      if (!mounted) return;
      controller.setOverviewOpen(false);
      final closeAction = widget.onClose ?? widget.windowHandle?.close;
      if (closeAction != null) {
        closeAction();
      } else {
        final nav = Navigator.maybeOf(context);
        if (nav != null && nav.canPop()) {
          nav.pop();
        } else {
          controller.newDocument();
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
    _wiredOnClosePage = handleClosePage;
    _wiredOnEmpty = handleEmpty;
    _wiredOnToast = handleToast;
    controller.tabBodyBuilder = buildTabBody;
    controller.tabController.onClosePage = handleClosePage;
    controller.tabController.onEmpty = handleEmpty;
    controller.onToast = handleToast;
  }

  Widget _buildTabEditor(AdwTextDocumentTab tab) {
    final controller = _effectiveController;
    final config = widget.config;
    final defaultEditor = ValueListenableBuilder<int>(
      valueListenable: controller.zoomPercent,
      builder: (context, zoom, _) => AdwSourceView(
        controller: tab.textController,
        focusNode: tab.focusNode,
        undoController: tab.undoController,
        scrollController: tab.scrollController,
        fontSize: config.baseFontSize * zoom / 100.0,
        useMonospaceFont: config.useMonospaceFont,
        showLineNumbers: controller.showLineNumbers,
        highlightCurrentLine: controller.highlightCurrentLine,
        wordWrap: controller.wordWrap,
        showRightMargin: controller.showRightMargin,
        rightMarginColumn: config.rightMarginColumn,
        insertSpacesInsteadOfTabs: config.insertSpacesInsteadOfTabs,
        tabWidth: config.tabWidth,
        readOnly: config.readOnly,
        autofocus: config.autofocus,
        onCursorPositionChanged: tab.updateCursorPosition,
      ),
    );
    if (widget.editorBuilder == null) {
      return defaultEditor;
    }
    return Builder(
      builder: (context) => widget.editorBuilder!(context, tab, defaultEditor),
    );
  }

  @override
  void didUpdateWidget(covariant AdwTextEditorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _unwireController(_wiredController);
      if (widget.controller == null && _ownedController == null) {
        _ownedController = AdwTextEditorController(
          backend: widget.backend,
          config: widget.config,
        );
      } else if (widget.controller != null && _ownedController != null) {
        _ownedController!.dispose();
        _ownedController = null;
      }
      _wireController(_effectiveController);
      _initializeEmptyController(_effectiveController);
    }
  }

  @override
  void dispose() {
    _unwireController(_wiredController);
    _ownedController?.dispose();
    super.dispose();
  }

  Future<void> _requestCloseTab(AdwTextDocumentTab tab) async {
    if (_closingTabIds.contains(tab.id)) return;
    if (!tab.isModified) {
      _effectiveController.closeTabImmediate(tab);
      return;
    }
    _closingTabIds.add(tab.id);
    try {
      final action = await showAdwUnsavedChangesDialog(
        context,
        documentTitle: tab.title,
      );
      if (!mounted) return;
      switch (action) {
        case AdwUnsavedChangesAction.cancel:
          return;
        case AdwUnsavedChangesAction.discard:
          _effectiveController.closeTabImmediate(tab);
          return;
        case AdwUnsavedChangesAction.save:
          final saved = await _effectiveController.saveTab(tab);
          if (saved && mounted) {
            _effectiveController.closeTabImmediate(tab);
          }
          return;
      }
    } finally {
      _closingTabIds.remove(tab.id);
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
        final activeTab = controller.activeTab;
        final bool interceptBack = activeTab?.findBarVisible ?? false;
        return PopScope(
          canPop: !interceptBack,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (activeTab?.findBarVisible ?? false) {
              activeTab!.closeFind();
            }
          },
          child: AdwTextEditorScope(
            controller: controller,
            config: config,
            windowHandle: widget.windowHandle,
            onClose: widget.onClose,
            child: AdwShortcutScope(
              debugLabel: 'AdwTextEditorView',
              bindings: _buildShortcuts(controller, config, activeTab),
              extraShortcuts: widget.extraShortcuts,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isMobileLayout = constraints.maxWidth <= 600.0;
                  final isCollapsed = AdwNavigationSplitViewScope.maybeOf(
                        context,
                      )?.isCollapsed ??
                      false;

                  final Widget? resolvedStatusBar = config.showStatusBar
                      ? (widget.statusBar ?? const AdwTextEditorStatusBar())
                      : null;
                  final Widget? resolvedFindBar = config.enableFindReplace
                      ? (widget.findBar ?? const AdwTextEditorFindBar())
                      : null;

                  final bool hasBuiltInMobileTabBar =
                      widget.bottomBar == null &&
                          isMobileLayout &&
                          config.enableMultipleTabs;
                  final Widget? bottomBar = widget.bottomBar ??
                      (hasBuiltInMobileTabBar
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (resolvedStatusBar != null)
                                  resolvedStatusBar,
                                AdwTabBottomBar(
                                  controller: controller.tabController,
                                  onOverviewPressed: controller.showAllTabs,
                                  showNewTabButton: true,
                                  onNewTabPressed: () =>
                                      controller.newDocument(),
                                  respectBottomSafeArea: false,
                                ),
                              ],
                            )
                          : resolvedStatusBar);

                  final toolbarView = AdwToolbarView(
                    bottomSafeArea: true,
                    bottomBarBackgroundColor: hasBuiltInMobileTabBar
                        ? AdwTheme.of(context).colors.headerBarBackground
                        : null,
                    topBar: config.showHeaderBar
                        ? (widget.headerBar ??
                            AdwTextEditorHeaderBar(
                              isMobileLayout: isMobileLayout,
                              extraStartActions: widget.extraHeaderStartActions,
                              extraEndActions: widget.extraHeaderEndActions,
                            ))
                        : null,
                    bottomBar: bottomBar,
                    content: Column(
                      children: [
                        if (resolvedFindBar != null &&
                            config.findBarPosition == AdwFindBarPosition.top)
                          resolvedFindBar,
                        Expanded(
                          child: activeTab == null
                              ? const SizedBox.shrink()
                              : (config.enableMultipleTabs
                                  ? AdwTabView(
                                      controller: controller.tabController,
                                      enableCloseShortcut: false,
                                    )
                                  : _buildTabEditor(activeTab)),
                        ),
                        if (resolvedFindBar != null &&
                            config.findBarPosition == AdwFindBarPosition.bottom)
                          resolvedFindBar,
                      ],
                    ),
                  );

                  if (!config.enableMultipleTabs) {
                    return toolbarView;
                  }

                  final bool hasSubWindow =
                      widget.windowHandle != null || widget.onClose != null;
                  final bool isNativeSubWindow =
                      widget.windowHandle?.isNativeWindow ?? false;
                  final bool showOverviewWindowControls =
                      config.showWindowControls ??
                          (hasSubWindow ? isNativeSubWindow : true);

                  return ValueListenableBuilder<bool>(
                    valueListenable: controller.overviewOpen,
                    builder: (context, overviewOpen, _) => AdwTabOverview(
                      controller: controller.tabController,
                      open: overviewOpen,
                      onOpenChanged: controller.setOverviewOpen,
                      enableNewTab: true,
                      newTabLabel: config.labels.newTabLabel,
                      tabCountLabelBuilder: config.labels.tabCountLabelBuilder,
                      onCreateTab: () => controller.newDocument(),
                      showThumbnailIcons: false,
                      showStartWindowControls: hasSubWindow
                          ? showOverviewWindowControls
                          : isCollapsed,
                      showEndWindowControls: showOverviewWindowControls,
                      thumbnailBuilder: (thumbContext, page) =>
                          _AdwTextEditorTabThumbnail(
                        controller: controller,
                        config: config,
                        page: page,
                      ),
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

class _AdwTextEditorTabThumbnail extends StatelessWidget {
  final AdwTextEditorController controller;
  final AdwTextEditorConfig config;
  final AdwTabPage page;

  const _AdwTextEditorTabThumbnail({
    required this.controller,
    required this.config,
    required this.page,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final tabId = page.userData as String?;
    AdwTextDocumentTab? tab;
    if (tabId != null) {
      for (final candidate in controller.tabs) {
        if (candidate.id == tabId) {
          tab = candidate;
          break;
        }
      }
    }
    if (tab == null) {
      return ColoredBox(color: theme.colors.viewBackground);
    }

    return ListenableBuilder(
      listenable:
          Listenable.merge([tab.textController, controller.zoomPercent]),
      builder: (context, _) {
        final content = tab!.textController.text;
        final fontSize =
            config.baseFontSize * controller.zoomPercent.value / 100.0;
        return ColoredBox(
          color: theme.colors.viewBackground,
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Text(
              content,
              softWrap: controller.wordWrap,
              overflow: TextOverflow.clip,
              style: theme.typography.body.copyWith(
                fontFamily: config.useMonospaceFont ? 'monospace' : null,
                fontSize: fontSize,
                height: 1.45,
                color: theme.colors.windowForeground,
              ),
            ),
          ),
        );
      },
    );
  }
}
