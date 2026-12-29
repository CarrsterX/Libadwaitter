import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../adw_portal.dart';
import 'adw_document_backend.dart';
import 'adw_document_item.dart';
import 'adw_document_page_canvas.dart';
import 'adw_document_search_bar.dart';
import 'adw_document_sidebar.dart';
import 'adw_document_view_config.dart';
import 'adw_document_view_controller.dart';
import 'adw_document_view_scope.dart';

/// Configurable keyboard shortcuts for [AdwDocumentView].
///
/// Each field defaults to [adwDefaultShortcut], which uses the platform-aware
/// GNOME Document Viewer default (`Cmd` on macOS, `Ctrl` elsewhere). Pass a
/// custom [ShortcutActivator] to replace a binding, or `null` to disable it.
class AdwDocumentViewShortcuts {
  final ShortcutActivator? search;
  final ShortcutActivator? escape;
  final ShortcutActivator? open;
  final ShortcutActivator? toggleSidebar;
  final ShortcutActivator? previousPage;
  final ShortcutActivator? nextPage;
  final ShortcutActivator? zoomIn;
  final ShortcutActivator? zoomOut;
  final ShortcutActivator? resetZoom;

  const AdwDocumentViewShortcuts({
    this.search = adwDefaultShortcut,
    this.escape = adwDefaultShortcut,
    this.open = adwDefaultShortcut,
    this.toggleSidebar = adwDefaultShortcut,
    this.previousPage = adwDefaultShortcut,
    this.nextPage = adwDefaultShortcut,
    this.zoomIn = adwDefaultShortcut,
    this.zoomOut = adwDefaultShortcut,
    this.resetZoom = adwDefaultShortcut,
  });
}

/// Universal ready-to-use GNOME Document / Help Viewer built from atomic
/// widgets ([AdwMarkdownView], [AdwZoomView], [AdwDocumentPageCanvas],
/// [AdwDocumentSidebar], [AdwDocumentSearchBar], [AdwOverlaySplitView], and
/// [AdwToolbarView]).
///
/// **Use cases:** Markdown/PDF/document readers, in-app user manuals, knowledge
/// bases, or paginated report viewers with outline/thumbnail navigation and
/// search.
///
/// ```dart
/// const AdwDocumentView()
/// ```
///
/// {@category Universal Views}
class AdwDocumentView extends StatefulWidget {
  final AdwDocumentViewController? controller;
  final AdwDocumentViewConfig config;
  final AdwDocumentBackend? backend;
  final List<AdwDocumentItem> initialDocuments;
  final int initialIndex;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;
  final void Function(String href, String title)? onTapLink;
  final void Function(String code, String? language)? onCopyCode;
  final Widget? headerBar;
  final Widget? sidebar;
  final Widget? searchBar;
  final Widget Function(BuildContext context, AdwDocumentItem document)?
      documentBuilder;
  final Widget Function(BuildContext context, AdwDocumentPage page, int index)?
      pageBuilder;
  final Widget Function(BuildContext context)? emptyStateBuilder;
  final List<Widget> extraHeaderStartActions;
  final List<Widget> extraHeaderEndActions;

  /// Configurable keyboard shortcuts for built-in document viewer actions.
  final AdwDocumentViewShortcuts shortcuts;

  /// Optional extra keyboard shortcuts merged into this view's
  /// [AdwShortcutScope] bindings (overrides matching defaults).
  final Map<ShortcutActivator, VoidCallback>? extraShortcuts;
  final ValueChanged<int>? onSelectPage;
  final Widget Function(
    BuildContext context,
    AdwDocumentPage page,
    int index,
    bool selected,
  )? pageThumbnailBuilder;

  const AdwDocumentView({
    super.key,
    this.controller,
    this.config = const AdwDocumentViewConfig(),
    this.backend,
    this.initialDocuments = const [],
    this.initialIndex = 0,
    this.windowHandle,
    this.onClose,
    this.onTapLink,
    this.onCopyCode,
    this.headerBar,
    this.sidebar,
    this.searchBar,
    this.documentBuilder,
    this.pageBuilder,
    this.emptyStateBuilder,
    this.extraHeaderStartActions = const [],
    this.extraHeaderEndActions = const [],
    this.shortcuts = const AdwDocumentViewShortcuts(),
    this.extraShortcuts,
    this.onSelectPage,
    this.pageThumbnailBuilder,
  });

  @override
  State<AdwDocumentView> createState() => _AdwDocumentViewState();
}

class _AdwDocumentViewState extends State<AdwDocumentView> {
  AdwDocumentViewController? _ownedController;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _scrollViewportKey = GlobalKey();
  final Map<String, GlobalKey> _headingKeys = <String, GlobalKey>{};
  String? _lastDocId;
  BuildContext? _toastContext;
  int _programmaticScrollEpoch = 0;
  bool _isProgrammaticScroll = false;
  bool _scrollSyncScheduled = false;

  AdwDocumentViewController get _effectiveController =>
      widget.controller ?? _ownedController!;

  void _showToast(String message) {
    if (!mounted) return;
    final ctx = _toastContext ?? context;
    AdwToastOverlay.maybeOf(ctx)?.addToast(AdwToast(title: Text(message)));
  }

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _ownedController = AdwDocumentViewController(
        backend: widget.backend,
        config: widget.config,
        initialDocuments: widget.initialDocuments,
        initialIndex: widget.initialIndex,
      );
    }
    _effectiveController.onToast = _showToast;
    _scrollController.addListener(_onDocumentScroll);
  }

  @override
  void didUpdateWidget(covariant AdwDocumentView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller?.onToast == _showToast) {
        oldWidget.controller!.onToast = null;
      }
      if (widget.controller != null && _ownedController != null) {
        _ownedController!.dispose();
        _ownedController = null;
      } else if (widget.controller == null && _ownedController == null) {
        _ownedController = AdwDocumentViewController(
          backend: widget.backend,
          config: widget.config,
          initialDocuments: widget.initialDocuments,
          initialIndex: widget.initialIndex,
        );
      }
      _effectiveController.onToast = _showToast;
    } else if (oldWidget.config != widget.config && _ownedController != null) {
      _ownedController!.updateConfig(widget.config, notify: false);
    }
  }

  @override
  void dispose() {
    if (_effectiveController.onToast == _showToast) {
      _effectiveController.onToast = null;
    }
    _ownedController?.dispose();
    _scrollController.removeListener(_onDocumentScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _syncHeadingKeys(AdwDocumentViewController controller) {
    final docId = controller.currentDocument?.id;
    if (docId != _lastDocId) {
      _lastDocId = docId;
      _headingKeys.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients && _lastDocId == docId) {
          _scrollController.jumpTo(0);
        }
      });
    }
    for (final h in controller.headings) {
      _headingKeys.putIfAbsent(h.id, GlobalKey.new);
    }
  }

  void _onDocumentScroll() {
    if (_isProgrammaticScroll || !_scrollController.hasClients || !mounted) {
      return;
    }
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase != SchedulerPhase.idle &&
        phase != SchedulerPhase.postFrameCallbacks) {
      if (!_scrollSyncScheduled) {
        _scrollSyncScheduled = true;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          _scrollSyncScheduled = false;
          _onDocumentScroll();
        });
      }
      return;
    }
    final headings = _effectiveController.headings;
    if (headings.isEmpty) return;

    if (_scrollController.offset <= 2.0) {
      _effectiveController.syncFromScroll(headingId: headings.first.id);
      return;
    }
    final maxExtent = _scrollController.position.maxScrollExtent;
    if (maxExtent > 0 && _scrollController.offset >= maxExtent - 2.0) {
      _effectiveController.syncFromScroll(headingId: headings.last.id);
      return;
    }

    final viewportBox =
        _scrollViewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (viewportBox == null || !viewportBox.hasSize) return;
    final viewportTop = viewportBox.localToGlobal(Offset.zero).dy;

    String? activeId;
    for (final h in headings) {
      final box =
          _headingKeys[h.id]?.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final dy = box.localToGlobal(Offset.zero).dy - viewportTop;
      if (dy <= 64.0) {
        activeId = h.id;
      } else {
        break;
      }
    }
    _effectiveController.syncFromScroll(
      headingId: activeId ?? headings.first.id,
    );
  }

  void _scrollToHeading(String id) {
    final key = _headingKeys[id];
    final ctx = key?.currentContext;
    if (ctx != null) {
      final epoch = ++_programmaticScrollEpoch;
      _isProgrammaticScroll = true;
      Scrollable.ensureVisible(
        ctx,
        duration: AdwCurves.resolve(context, AdwCurves.normalDuration),
        curve: AdwCurves.standard,
        alignment: 0.05,
      ).whenComplete(() {
        if (mounted && _programmaticScrollEpoch == epoch) {
          _isProgrammaticScroll = false;
        }
      });
    }
  }

  void _handleLinkTap(String href, String title) {
    if (href.startsWith('#')) {
      final targetId = href.substring(1);
      _effectiveController.setActiveHeading(targetId);
      _scrollToHeading(targetId);
      return;
    }
    widget.onTapLink?.call(href, title);
  }

  void _scrollMarkdownByPage(int direction) {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final delta = pos.viewportDimension * 0.85 * direction;
    final target = (pos.pixels + delta).clamp(0.0, pos.maxScrollExtent);
    _scrollController.animateTo(
      target,
      duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
      curve: AdwCurves.standard,
    );
  }

  Map<ShortcutActivator, VoidCallback> _buildShortcuts(
    AdwDocumentViewController controller,
  ) {
    final shortcuts = widget.shortcuts;
    final bindings = <ShortcutActivator, VoidCallback>{};
    addAdwShortcut(
      bindings,
      shortcuts.search,
      adwPrimaryActivator(LogicalKeyboardKey.keyF),
      () => controller.setSearchOpen(true),
    );
    addAdwShortcut(
      bindings,
      shortcuts.escape,
      const SingleActivator(LogicalKeyboardKey.escape),
      () {
        if (controller.searchOpen) {
          controller.setSearchOpen(false);
        }
      },
    );
    addAdwShortcut(
      bindings,
      shortcuts.open,
      adwPrimaryActivator(LogicalKeyboardKey.keyO),
      () => controller.openDocumentWithBackend(
        title: widget.config.labels.openFileAction,
      ),
    );
    addAdwShortcut(
      bindings,
      shortcuts.toggleSidebar,
      const SingleActivator(LogicalKeyboardKey.f9),
      controller.toggleSidebar,
    );
    addAdwShortcut(
      bindings,
      shortcuts.previousPage,
      const SingleActivator(LogicalKeyboardKey.pageUp),
      () {
        final isPaginated = widget.pageBuilder != null ||
            (controller.currentDocument?.hasVisualPages ?? false);
        if (isPaginated) {
          controller.previousPage();
        } else {
          _scrollMarkdownByPage(-1);
        }
      },
    );
    addAdwShortcut(
      bindings,
      shortcuts.nextPage,
      const SingleActivator(LogicalKeyboardKey.pageDown),
      () {
        final isPaginated = widget.pageBuilder != null ||
            (controller.currentDocument?.hasVisualPages ?? false);
        if (isPaginated) {
          controller.nextPage();
        } else {
          _scrollMarkdownByPage(1);
        }
      },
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
  Widget build(BuildContext context) {
    final controller = _effectiveController;
    final config = widget.config;
    final theme = AdwTheme.of(context);

    Widget body = ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        _syncHeadingKeys(controller);
        final doc = controller.currentDocument;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isCollapsed =
                constraints.maxWidth < config.sidebarCollapseBreakpoint;

            final Widget documentStage;
            if (doc == null) {
              documentStage = widget.emptyStateBuilder != null
                  ? widget.emptyStateBuilder!(context)
                  : Center(
                      child: AdwStatusPage(
                        icon: IconTheme(
                          data: IconThemeData(
                            color: theme.colors.statusIconColor,
                            size: 96,
                          ),
                          child: config.icons.resolveEmpty(
                            context,
                            size: 96,
                            color: theme.colors.statusIconColor,
                          ),
                        ),
                        title: Text(config.labels.emptyTitle),
                        description: Text(config.labels.emptyDescription),
                        child: config.showOpenButton
                            ? Center(
                                child: AdwButton.pill(
                                  onPressed: () =>
                                      controller.openDocumentWithBackend(
                                    title: config.labels.openFileAction,
                                  ),
                                  child: Text(config.labels.openFileAction),
                                ),
                              )
                            : null,
                      ),
                    );
            } else if (doc.isUnsupportedBinary) {
              documentStage = Center(
                child: AdwStatusPage(
                  icon: IconTheme(
                    data: IconThemeData(
                      color: theme.colors.statusIconColor,
                      size: 96,
                    ),
                    child: config.icons.resolveEmpty(
                      context,
                      size: 96,
                      color: theme.colors.statusIconColor,
                    ),
                  ),
                  title: Text(config.labels.unsupportedBinaryTitle),
                  description: Text(
                    doc.unsupportedReason ??
                        config.labels.unsupportedBinaryDescription,
                  ),
                  child: doc.path != null
                      ? Center(
                          child: AdwButton.pill(
                            onPressed: () {
                              final target = doc.path!.contains('://')
                                  ? doc.path!
                                  : Uri.file(
                                      doc.path!,
                                      windows: !kIsWeb &&
                                          defaultTargetPlatform ==
                                              TargetPlatform.windows,
                                    ).toString();
                              AdwPortal.openUri(target);
                            },
                            child: Text(config.labels.openExternalAction),
                          ),
                        )
                      : null,
                ),
              );
            } else if (widget.documentBuilder != null) {
              documentStage = widget.documentBuilder!(context, doc);
            } else if (widget.pageBuilder != null || doc.hasVisualPages) {
              documentStage = AdwDocumentPageCanvas(
                pageBuilder: widget.pageBuilder,
              );
            } else {
              documentStage = AdwScrollbar(
                axisDirection: AxisDirection.down,
                controller: _scrollController,
                child: SingleChildScrollView(
                  key: _scrollViewportKey,
                  controller: _scrollController,
                  padding: EdgeInsets.fromLTRB(
                    24,
                    28,
                    24,
                    28 + adwBottomSystemInset(context),
                  ),
                  child: Center(
                    child: AdwClamp(
                      maximumSize: config.maxContentWidth,
                      child: AdwMarkdownView(
                        data: doc.content,
                        textScale: controller.textScale,
                        selectable: config.selectable,
                        searchQuery: controller.searchQuery,
                        showCodeCopyButton: config.showCodeCopyButton,
                        copyIcon: config.icons.copyIcon,
                        copiedIcon: config.icons.copiedIcon,
                        headingKeys: _headingKeys,
                        onTapLink: _handleLinkTap,
                        onCopyCode: widget.onCopyCode,
                      ),
                    ),
                  ),
                ),
              );
            }

            final bool hasSubWindow =
                widget.windowHandle != null || widget.onClose != null;
            final bool isNativeWindow =
                widget.windowHandle?.isNativeWindow ?? false;
            final VoidCallback? effectiveClose = widget.onClose ??
                (!isNativeWindow ? widget.windowHandle?.close : null);
            final bool showHeaderWindowControls = hasSubWindow
                ? (isNativeWindow && config.showWindowControls)
                : config.showWindowControls;

            final topBar = config.showHeaderBar
                ? (widget.headerBar ??
                    AdwHeaderBar(
                      showWindowControls: showHeaderWindowControls,
                      start: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (effectiveClose != null &&
                              !showHeaderWindowControls)
                            AdwButton.flat(
                              onPressed: effectiveClose,
                              child: config.icons.resolveBack(context),
                            ),
                          AdwButton.flat(
                            isChecked: controller.showSidebar,
                            onPressed: controller.toggleSidebar,
                            child: config.icons.resolveSidebar(context),
                          ),
                          ...widget.extraHeaderStartActions,
                        ],
                      ),
                      titleWidget: AdwWindowTitle(
                        title: doc?.title ?? config.labels.defaultTitle,
                        subtitle: doc?.subtitle,
                      ),
                      end: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ...widget.extraHeaderEndActions,
                          if (config.extraMenuItems.isNotEmpty)
                            Builder(
                              builder: (menuContext) => AdwButton.flat(
                                onPressed: () {
                                  final box = menuContext.findRenderObject()
                                      as RenderBox?;
                                  if (box == null) return;
                                  final anchorRect =
                                      box.localToGlobal(Offset.zero) & box.size;
                                  showAdwPopover(
                                    context: menuContext,
                                    anchorRect: anchorRect,
                                    builder: (popoverContext, handle) =>
                                        AdwPopoverSurface(
                                      arrowSide: AdwPopoverArrowSide.top,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: config.extraMenuItems,
                                      ),
                                    ),
                                  );
                                },
                                child: config.icons.resolveMenu(context),
                              ),
                            ),
                        ],
                      ),
                    ))
                : null;

            final sidebarWidget = widget.sidebar ??
                AdwDocumentSidebar(
                  showCloseButton: isCollapsed,
                  pageThumbnailBuilder: widget.pageThumbnailBuilder,
                  onSelectHeading: (id) {
                    if (isCollapsed) {
                      controller.setShowSidebar(false);
                    }
                    _scrollToHeading(id);
                  },
                  onSelectPage: (index) {
                    if (isCollapsed) {
                      controller.setShowSidebar(false);
                    }
                    if (index >= 0 && index < controller.pages.length) {
                      final headingId = controller.pages[index].headingId;
                      if (headingId != null) {
                        _scrollToHeading(headingId);
                      }
                    }
                    widget.onSelectPage?.call(index);
                  },
                );

            final Widget stagedBody = widget.searchBar != null
                ? Column(
                    children: [
                      widget.searchBar!,
                      Expanded(child: documentStage),
                    ],
                  )
                : documentStage;

            final mainContent =
                (config.showZoomControls && controller.currentDocument != null)
                    ? Stack(
                        children: [
                          Positioned.fill(child: stagedBody),
                          PositionedDirectional(
                            end: 16,
                            bottom: 16 + adwBottomSystemInset(context),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AdwButton.osd(
                                  isCircular: true,
                                  onPressed: controller.resetZoom,
                                  child: const Text(
                                    '1:1',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                AdwButton.osd(
                                  isCircular: true,
                                  onPressed: controller.zoomIn,
                                  child: config.icons.resolveZoomIn(context),
                                ),
                                const SizedBox(height: 8),
                                AdwButton.osd(
                                  isCircular: true,
                                  onPressed: controller.zoomOut,
                                  child: config.icons.resolveZoomOut(context),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : stagedBody;

            final contentPane = AdwToolbarView(
              topBarStyle: config.elevatedHeaderBar
                  ? AdwToolbarStyle.raised
                  : AdwToolbarStyle.flat,
              bottomSafeArea: false,
              topBar: topBar,
              content: mainContent,
            );

            return AdwOverlaySplitView(
              sidebarPosition: AdwSplitViewPosition.start,
              collapsed: isCollapsed,
              showSidebar: controller.showSidebar,
              onShowSidebarChanged: controller.setShowSidebar,
              sidebarWidth: config.sidebarWidth,
              sidebar: sidebarWidget,
              content: contentPane,
            );
          },
        );
      },
    );

    body = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        final isPaginated = widget.pageBuilder != null ||
            (controller.currentDocument?.hasVisualPages ?? false);
        if (!isPaginated) return;
        adwHandleMouseNavigationEvent(
          event,
          onBack:
              controller.currentPageIndex > 0 ? controller.previousPage : null,
          onForward: controller.currentPageIndex < controller.pages.length - 1
              ? controller.nextPage
              : null,
        );
      },
      child: body,
    );

    if (config.enableKeyboardShortcuts) {
      body = AdwShortcutScope(
        debugLabel: 'AdwDocumentView',
        bindings: _buildShortcuts(controller),
        extraShortcuts: widget.extraShortcuts,
        child: body,
      );
    }

    Widget view = AdwDocumentViewScope(
      controller: controller,
      config: config,
      child: Builder(
        builder: (innerContext) {
          _toastContext = innerContext;
          return body;
        },
      ),
    );

    if (AdwToastOverlay.maybeOf(context) == null) {
      view = AdwToastOverlay(child: view);
    }

    return view;
  }
}
