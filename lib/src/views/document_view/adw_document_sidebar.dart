import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_document_item.dart';
import 'adw_document_search_bar.dart';
import 'adw_document_view_config.dart';
import 'adw_document_view_controller.dart';
import 'adw_document_view_scope.dart';

/// Atomic sidebar for [AdwDocumentView] showing the document list, Table of
/// Contents outline, and optional Pages thumbnail view.
///
/// {@category Universal Views}
class AdwDocumentSidebar extends StatefulWidget {
  final AdwDocumentViewController? controller;
  final AdwDocumentViewConfig? config;
  final ValueChanged<String>? onSelectHeading;
  final ValueChanged<int>? onSelectPage;
  final Widget Function(
    BuildContext context,
    AdwDocumentPage page,
    int index,
    bool selected,
  )? pageThumbnailBuilder;
  final Widget? searchResults;
  final bool showCloseButton;

  const AdwDocumentSidebar({
    super.key,
    this.controller,
    this.config,
    this.onSelectHeading,
    this.onSelectPage,
    this.pageThumbnailBuilder,
    this.searchResults,
    this.showCloseButton = false,
  });

  @override
  State<AdwDocumentSidebar> createState() => _AdwDocumentSidebarState();
}

class _AdwDocumentSidebarState extends State<AdwDocumentSidebar> {
  final ScrollController _contentsScrollController = ScrollController();
  final Map<int, GlobalKey> _headingKeys = <int, GlobalKey>{};
  String? _lastActiveHeadingId;
  AdwDocumentSidebarMode? _lastMode;

  GlobalKey _keyForHeadingIndex(int index) =>
      _headingKeys.putIfAbsent(index, GlobalKey.new);

  void _pruneHeadingKeys(int headingCount) {
    _headingKeys.removeWhere((idx, _) => idx >= headingCount);
  }

  @override
  void dispose() {
    _contentsScrollController.dispose();
    super.dispose();
  }

  void _scrollContentsToActive(
    String? activeHeadingId,
    List<AdwMarkdownHeading> headings,
  ) {
    if (!mounted || activeHeadingId == null) return;
    final idx = headings.indexWhere((h) => h.id == activeHeadingId);
    final ctx = idx >= 0 ? _headingKeys[idx]?.currentContext : null;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.5,
        duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
        curve: AdwCurves.standard,
        alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
      );
      return;
    }
    if (_contentsScrollController.hasClients && headings.length > 1) {
      if (idx >= 0) {
        final target = (idx / (headings.length - 1)) *
            _contentsScrollController.position.maxScrollExtent;
        _contentsScrollController.animateTo(
          target.clamp(0.0, _contentsScrollController.position.maxScrollExtent),
          duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
          curve: AdwCurves.standard,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AdwDocumentViewScope.maybeOf(context);
    final effectiveController = widget.controller ?? scope!.controller;
    final effectiveConfig =
        widget.config ?? scope?.config ?? const AdwDocumentViewConfig();
    final theme = AdwTheme.of(context);

    return ListenableBuilder(
      listenable: effectiveController,
      builder: (context, _) {
        final docs = effectiveController.documents;
        final headings = effectiveController.headings;
        _pruneHeadingKeys(headings.length);
        final activeHeadingId = effectiveController.activeHeadingId;
        final pages = effectiveController.pages;
        final currentPageIndex = effectiveController.currentPageIndex;

        final isSearching = effectiveController.searchOpen;
        final showModeSwitcher = !isSearching &&
            effectiveConfig.showOutline &&
            effectiveConfig.showPagesTab;
        final effectiveMode =
            !effectiveConfig.showOutline && effectiveConfig.showPagesTab
                ? AdwDocumentSidebarMode.pages
                : (effectiveConfig.showOutline && !effectiveConfig.showPagesTab
                    ? AdwDocumentSidebarMode.contents
                    : effectiveController.sidebarMode);

        if (effectiveConfig.autoScrollSidebarToActive &&
            effectiveMode == AdwDocumentSidebarMode.contents &&
            (activeHeadingId != _lastActiveHeadingId ||
                _lastMode != effectiveMode)) {
          _lastActiveHeadingId = activeHeadingId;
          _lastMode = effectiveMode;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _scrollContentsToActive(activeHeadingId, headings);
          });
        } else {
          _lastActiveHeadingId = activeHeadingId;
          _lastMode = effectiveMode;
        }

        final modeSwitcher = AdwToggleGroup<AdwDocumentSidebarMode>(
          selectedValue: effectiveMode,
          homogeneous: true,
          items: [
            AdwToggleItem(
              value: AdwDocumentSidebarMode.contents,
              icon: effectiveConfig.icons.resolveToc(context),
              tooltip: effectiveConfig.labels.contentsTabLabel,
            ),
            AdwToggleItem(
              value: AdwDocumentSidebarMode.pages,
              icon: effectiveConfig.icons.resolvePages(context),
              tooltip: effectiveConfig.labels.pagesTabLabel,
            ),
          ],
          onChanged: effectiveController.setSidebarMode,
        );

        final sections = <AdwSidebarSection>[
          if (docs.length > 1)
            AdwSidebarSection(
              title: effectiveConfig.labels.documentsTitle,
              items: [
                for (var i = 0; i < docs.length; i++)
                  AdwSidebarItem(
                    icon: effectiveConfig.icons.resolveDocument(
                      context,
                      size: 15,
                    ),
                    title: Text(docs[i].title),
                    isSelected: i == effectiveController.currentIndex,
                    onTap: () => effectiveController.selectDocument(i),
                  ),
              ],
            ),
          if (effectiveConfig.showOutline)
            AdwSidebarSection(
              title: effectiveConfig.labels.outlineTitle,
              items: headings.isEmpty
                  ? [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 6,
                        ),
                        child: Text(
                          effectiveConfig.labels.noOutline,
                          style: theme.typography.caption.copyWith(
                            color: theme.colors.windowForeground.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ),
                      ),
                    ]
                  : [
                      for (var i = 0; i < headings.length; i++)
                        AdwSidebarItem(
                          key: _keyForHeadingIndex(i),
                          title: Padding(
                            padding: EdgeInsetsDirectional.only(
                              start: (headings[i].level - 1).clamp(0, 4) * 12.0,
                            ),
                            child: Text(headings[i].title),
                          ),
                          isSelected: headings[i].id == activeHeadingId,
                          onTap: () {
                            effectiveController
                                .setActiveHeading(headings[i].id);
                            widget.onSelectHeading?.call(headings[i].id);
                          },
                        ),
                    ],
            ),
        ];

        final Widget body = effectiveMode == AdwDocumentSidebarMode.pages
            ? _AdwDocumentPagesList(
                pages: pages,
                currentPageIndex: currentPageIndex,
                config: effectiveConfig,
                autoScrollToActive: effectiveConfig.autoScrollSidebarToActive,
                addBottomSafeArea: !showModeSwitcher,
                pageThumbnailBuilder: widget.pageThumbnailBuilder,
                onSelectPage: (index) {
                  effectiveController.selectPage(index);
                  widget.onSelectPage?.call(index);
                },
              )
            : AdwSidebar(
                controller: _contentsScrollController,
                sections: sections,
              );

        return AdwToolbarView(
          topSafeArea: false,
          bottomSafeArea: false,
          topBar: AdwHeaderBar(
            isFlat: true,
            showWindowControls: false,
            start: effectiveConfig.showSearchButton
                ? AdwButton.flat(
                    isChecked: effectiveController.searchOpen,
                    onPressed: effectiveController.toggleSearch,
                    child: effectiveConfig.icons.resolveSearch(context),
                  )
                : null,
            title: Text(
              effectiveConfig.labels.defaultTitle,
              overflow: TextOverflow.ellipsis,
            ),
            end: (effectiveConfig.showOpenButton || widget.showCloseButton)
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (effectiveConfig.showOpenButton)
                        AdwButton.flat(
                          onPressed: () =>
                              effectiveController.openDocumentWithBackend(
                            title: effectiveConfig.labels.openFileAction,
                          ),
                          child: effectiveConfig.icons.resolveOpen(context),
                        ),
                      if (widget.showCloseButton)
                        AdwButton.flat(
                          onPressed: () =>
                              effectiveController.setShowSidebar(false),
                          child: effectiveConfig.icons.resolveClose(context),
                        ),
                    ],
                  )
                : null,
          ),
          bottomBar: showModeSwitcher
              ? Padding(
                  padding: EdgeInsets.fromLTRB(
                    8,
                    4,
                    8,
                    8 + adwBottomSystemInset(context),
                  ),
                  child: modeSwitcher,
                )
              : null,
          content: AdwDocumentSearchBar(
            controller: effectiveController,
            config: effectiveConfig,
            showResults: true,
            resultsBuilder: widget.searchResults != null
                ? (_) => widget.searchResults!
                : null,
            results: [
              for (final match in effectiveController.searchMatches)
                AdwSearchResult(
                  title: match.snippet,
                  subtitle: match.headingTitle,
                  isSelected: match.headingId != null &&
                      match.headingId == activeHeadingId,
                  onTap: match.headingId != null
                      ? () {
                          effectiveController.setActiveHeading(
                            match.headingId!,
                          );
                          widget.onSelectHeading?.call(match.headingId!);
                        }
                      : null,
                ),
            ],
            child: body,
          ),
        );
      },
    );
  }
}

class _AdwDocumentPagesList extends StatefulWidget {
  final List<AdwDocumentPage> pages;
  final int currentPageIndex;
  final AdwDocumentViewConfig config;
  final bool autoScrollToActive;
  final bool addBottomSafeArea;
  final Widget Function(
    BuildContext context,
    AdwDocumentPage page,
    int index,
    bool selected,
  )? pageThumbnailBuilder;
  final ValueChanged<int> onSelectPage;

  const _AdwDocumentPagesList({
    required this.pages,
    required this.currentPageIndex,
    required this.config,
    required this.autoScrollToActive,
    required this.addBottomSafeArea,
    required this.pageThumbnailBuilder,
    required this.onSelectPage,
  });

  @override
  State<_AdwDocumentPagesList> createState() => _AdwDocumentPagesListState();
}

class _AdwDocumentPagesListState extends State<_AdwDocumentPagesList> {
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _pageKeys = <int, GlobalKey>{};

  GlobalKey _keyForPage(int index) =>
      _pageKeys.putIfAbsent(index, GlobalKey.new);

  void _prunePageKeys() {
    _pageKeys.removeWhere((idx, _) => idx >= widget.pages.length);
  }

  @override
  void initState() {
    super.initState();
    if (widget.autoScrollToActive && widget.currentPageIndex > 0) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _scrollToActivePage());
    }
  }

  @override
  void didUpdateWidget(covariant _AdwDocumentPagesList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pages.length != oldWidget.pages.length) {
      _prunePageKeys();
    }
    if (widget.autoScrollToActive &&
        (widget.currentPageIndex != oldWidget.currentPageIndex ||
            (!oldWidget.autoScrollToActive && widget.autoScrollToActive))) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _scrollToActivePage());
    }
  }

  void _scrollToActivePage() {
    if (!mounted) return;
    final ctx = _pageKeys[widget.currentPageIndex]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.5,
        duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
        curve: AdwCurves.standard,
        alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
      );
      return;
    }
    if (_scrollController.hasClients && widget.pages.length > 1) {
      final target = (widget.currentPageIndex / (widget.pages.length - 1)) *
          _scrollController.position.maxScrollExtent;
      _scrollController.animateTo(
        target.clamp(0.0, _scrollController.position.maxScrollExtent),
        duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
        curve: AdwCurves.standard,
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    if (widget.pages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            widget.config.labels.noPages,
            style: theme.typography.caption.copyWith(
              color: theme.colors.windowForeground.withValues(alpha: 0.6),
            ),
          ),
        ),
      );
    }

    return AdwScrollbar(
      axisDirection: AxisDirection.down,
      controller: _scrollController,
      child: ListView.separated(
        controller: _scrollController,
        padding: EdgeInsets.fromLTRB(
          10,
          10,
          10,
          12 + (widget.addBottomSafeArea ? adwBottomSystemInset(context) : 0.0),
        ),
        itemCount: widget.pages.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final page = widget.pages[index];
          final selected = index == widget.currentPageIndex;
          final Widget tile = widget.pageThumbnailBuilder != null
              ? GestureDetector(
                  onTap: () => widget.onSelectPage(index),
                  child: widget.pageThumbnailBuilder!(
                    context,
                    page,
                    index,
                    selected,
                  ),
                )
              : _AdwDocumentPageTile(
                  page: page,
                  selected: selected,
                  pageLabelPrefix: widget.config.labels.pageLabelPrefix,
                  onTap: () => widget.onSelectPage(index),
                );
          return KeyedSubtree(
            key: _keyForPage(index),
            child: tile,
          );
        },
      ),
    );
  }
}

class _AdwDocumentPageTile extends StatefulWidget {
  final AdwDocumentPage page;
  final bool selected;
  final String pageLabelPrefix;
  final VoidCallback onTap;

  const _AdwDocumentPageTile({
    required this.page,
    required this.selected,
    required this.pageLabelPrefix,
    required this.onTap,
  });

  @override
  State<_AdwDocumentPageTile> createState() => _AdwDocumentPageTileState();
}

class _AdwDocumentPageTileState extends State<_AdwDocumentPageTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final page = widget.page;
    final caption = page.label != null && page.label!.isNotEmpty
        ? '${page.pageNumber}. ${page.label}'
        : '${widget.pageLabelPrefix} ${page.pageNumber}';

    final Color? bg = widget.selected
        ? theme.colors.sidebarSelectedBackground
        : (_hovered ? theme.colors.sidebarHoverBackground : null);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: AspectRatio(
                  aspectRatio: page.aspectRatio,
                  child: Container(
                    decoration: BoxDecoration(
                      color: theme.colors.cardBackground,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: widget.selected
                            ? theme.colors.accentColor
                            : theme.colors.borderColor,
                        width: widget.selected ? 2.0 : 1.0,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: page.thumbnail ??
                        (page.image != null
                            ? Image(image: page.image!, fit: BoxFit.cover)
                            : _DefaultPageThumbnail(
                                title: page.label,
                                pageNumber: page.pageNumber,
                              )),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.typography.caption.copyWith(
                  color: theme.colors.windowForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DefaultPageThumbnail extends StatelessWidget {
  final String? title;
  final int pageNumber;

  const _DefaultPageThumbnail({this.title, required this.pageNumber});

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final lineColor = theme.colors.windowForeground.withValues(alpha: 0.14);
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null && title!.isNotEmpty) ...[
            Text(
              title!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.typography.caption.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: theme.colors.windowForeground.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 8),
          ],
          for (final w in const [0.95, 0.88, 0.92, 0.72, 0.85, 0.6]) ...[
            FractionallySizedBox(
              widthFactor: w,
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: lineColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 5),
          ],
        ],
      ),
    );
  }
}
