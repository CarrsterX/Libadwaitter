import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../features/appearance/appearance_page.dart';
import '../features/appearance/demo_colors_dialog.dart';
import '../features/bottom_sheet/bottom_sheet_page.dart';
import '../features/boxed_lists/boxed_lists_page.dart';
import '../features/buttons/buttons_page.dart';
import '../features/carousel/carousel_page.dart';
import '../features/console/console_page.dart';
import '../features/dialogs/about_dialog_page.dart';
import '../features/dialogs/alert_dialog_page.dart';
import '../features/display/avatar_page.dart';
import '../features/display/banner_page.dart';
import '../features/display/progress_bar_page.dart';
import '../features/display/spinner_page.dart';
import '../features/display/toast_page.dart';
import '../features/document_view/document_view_page.dart';
import '../features/files/file_explorer_page.dart';
import '../features/image_viewer/image_viewer_page.dart';
import '../features/layout/clamp_page.dart';
import '../features/layout/multi_layout_view_page.dart';
import '../features/layout/wrap_box_page.dart';
import '../features/miscellaneous/animations_page.dart';
import '../features/miscellaneous/style_classes/style_classes_page.dart';
import '../features/navigation_view/navigation_view_page.dart';
import '../features/preferences/demo_preferences_dialog.dart';
import '../features/split_views/split_views_page.dart';
import '../features/system/drag_drop_page.dart';
import '../features/system/media_player_page.dart';
import '../features/system/notifications_page.dart';
import '../features/system/polkit_page.dart';
import '../features/system/system_tray_page.dart';
import '../features/tab_view/tab_view_page.dart';
import '../features/text_editor/text_editor_page.dart';
import '../features/toggle_groups/toggle_groups_page.dart';
import '../features/view_switcher/view_switcher_page.dart';
import '../features/welcome/welcome_page.dart';
import '../l10n/generated/app_localizations.dart';
import 'demo_catalog.dart';
import 'demo_dialogs.dart';
import 'demo_page.dart';

class AdwaitaDemoWindow extends StatefulWidget {
  final AdwThemeMode currentThemeMode;
  final AdwAccentColor? currentAccent;
  final ValueChanged<AdwThemeMode> onThemeModeChanged;
  final ValueChanged<AdwAccentColor?> onAccentChanged;

  const AdwaitaDemoWindow({
    super.key,
    required this.currentThemeMode,
    required this.currentAccent,
    required this.onThemeModeChanged,
    required this.onAccentChanged,
  });

  @override
  State<AdwaitaDemoWindow> createState() => _AdwaitaDemoWindowState();
}

class _AdwaitaDemoWindowState extends State<AdwaitaDemoWindow> {
  final ValueNotifier<DemoPage> _selectedPage =
      ValueNotifier<DemoPage>(DemoPage.welcome);
  String _searchFilter = '';
  bool _searchBarVisible = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final GlobalKey _menuButtonKey = GlobalKey();

  void _toggleSidebarSearch() {
    setState(() {
      _searchBarVisible = !_searchBarVisible;
      if (!_searchBarVisible) {
        _searchController.clear();
        _searchFilter = '';
      }
    });
  }

  void _openSidebarSearch() {
    if (!_searchBarVisible) {
      setState(() => _searchBarVisible = true);
    } else {
      _searchFocusNode.requestFocus();
    }
  }

  void _closeWindowOrQuit(BuildContext windowContext) {
    final controller = AdwWindowScope.maybeOf(windowContext)?.controller;
    if (controller != null) {
      controller.close();
    } else {
      SystemNavigator.pop();
    }
  }

  @override
  void dispose() {
    _selectedPage.dispose();
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AdwWindow(
      showShadow: true,
      showBorder: true,
      delegateSafeAreaToChild: true,
      child: Builder(
        builder: (windowContext) => CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.f10): () =>
                _showMainMenu(windowContext),
            const SingleActivator(LogicalKeyboardKey.comma, control: true):
                () => showAdwDemoPreferencesDialog(windowContext),
            const SingleActivator(
              LogicalKeyboardKey.slash,
              control: true,
              shift: true,
            ): () => showDemoShortcutsDialog(windowContext),
            const SingleActivator(
              LogicalKeyboardKey.question,
              control: true,
            ): () => showDemoShortcutsDialog(windowContext),
            const SingleActivator(
              LogicalKeyboardKey.question,
              control: true,
              shift: true,
            ): () => showDemoShortcutsDialog(windowContext),
            const SingleActivator(LogicalKeyboardKey.slash, control: true):
                () => showDemoShortcutsDialog(windowContext),
            const SingleActivator(LogicalKeyboardKey.keyF, control: true):
                _openSidebarSearch,
            if (_searchBarVisible)
              const SingleActivator(LogicalKeyboardKey.escape):
                  _toggleSidebarSearch,
            const SingleActivator(LogicalKeyboardKey.keyW, control: true): () =>
                _closeWindowOrQuit(windowContext),
            const SingleActivator(LogicalKeyboardKey.keyQ, control: true): () =>
                _closeWindowOrQuit(windowContext),
          },
          child: Focus(
            autofocus: true,
            child: AdwNavigationSplitView(
              breakpoint: 600.0,
              sidebar: _buildSidebar(),
              content: _buildContent(),
            ),
          ),
        ),
      ),
    );
  }

  void _showMainMenu(BuildContext dialogContext) {
    final RenderBox? buttonBox =
        _menuButtonKey.currentContext?.findRenderObject() as RenderBox?;
    if (buttonBox == null || !buttonBox.hasSize) return;

    final Rect anchorRect =
        buttonBox.localToGlobal(Offset.zero) & buttonBox.size;

    showAdwPopover(
      context: dialogContext,
      anchorRect: anchorRect,
      owner: _menuButtonKey,
      parentAnchor: AdwPopoverAnchor.bottom,
      childAnchor: AdwPopoverAnchor.top,
      offset: const Offset(0, 4),
      constraints: const BoxConstraints(
        minWidth: 240,
        maxWidth: 260,
        maxHeight: 440,
      ),
      builder: (popoverContext, handle) {
        final l10n = AppLocalizations.of(popoverContext)!;
        final theme = AdwTheme.of(popoverContext);
        final shortcutStyle = theme.typography.body.copyWith(
          color: theme.colors.secondaryForeground,
          fontSize: 13.5,
        );

        return AdwPopoverSurface(
          arrowSide: AdwPopoverArrowSide.top,
          child: SizedBox(
            width: 240,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdwPopoverMenuItem(
                  label: l10n.menuInspector,
                  onTap: () {
                    handle.dismiss();
                    _showToast(l10n.menuInspectorToast);
                  },
                ),
                AdwPopoverMenuItem(
                  label: l10n.menuAdaptivePreview,
                  onTap: () {
                    handle.dismiss();
                    _showToast(l10n.menuAdaptivePreviewToast);
                  },
                ),
                const AdwPopoverDivider(),
                AdwPopoverMenuItem(
                  label: l10n.menuTheme,
                  onTap: () {
                    handle.dismiss();
                    showDemoColorsDialog(
                      context: dialogContext,
                      currentThemeMode: widget.currentThemeMode,
                      currentAccent: widget.currentAccent,
                      onThemeModeChanged: widget.onThemeModeChanged,
                      onAccentChanged: widget.onAccentChanged,
                    );
                  },
                ),
                AdwPopoverMenuItem(
                  label: l10n.menuPreferences,
                  trailing: Text('Ctrl+,', style: shortcutStyle),
                  onTap: () {
                    handle.dismiss();
                    showAdwDemoPreferencesDialog(dialogContext);
                  },
                ),
                AdwPopoverMenuItem(
                  label: l10n.menuKeyboardShortcuts,
                  trailing: Text('Ctrl+?', style: shortcutStyle),
                  onTap: () {
                    handle.dismiss();
                    showDemoShortcutsDialog(dialogContext);
                  },
                ),
                AdwPopoverMenuItem(
                  label: l10n.menuAboutApp,
                  onTap: () {
                    handle.dismiss();
                    showDemoAboutAppDialog(dialogContext);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showToast(String title) {
    AdwToastOverlay.maybeOf(context)?.addToast(
      AdwToast(title: Text(title)),
    );
  }

  Widget _buildSidebar() {
    final l10n = AppLocalizations.of(context)!;
    final catalogSections = buildDemoCatalogSections(l10n);
    final topBar = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Builder(
          builder: (sidebarContext) {
            final isCollapsed =
                AdwNavigationSplitViewScope.maybeOf(sidebarContext)
                        ?.isCollapsed ??
                    false;
            return AdwHeaderBar(
              isFlat: true,
              showWindowControls: true,
              showStartWindowControls: true,
              showEndWindowControls: isCollapsed,
              start: AdwButton(
                style: _searchBarVisible
                    ? AdwButtonStyle.standard
                    : AdwButtonStyle.flat,
                width: 34,
                height: 34,
                padding: EdgeInsets.zero,
                onPressed: _toggleSidebarSearch,
                child: const AdwIcon(AdwIcons.edit_find_symbolic, size: 16),
              ),
              title: Text(l10n.appTitle),
              end: AdwButton.flat(
                key: _menuButtonKey,
                width: 34,
                height: 34,
                padding: EdgeInsets.zero,
                onPressed: () => _showMainMenu(sidebarContext),
                child: const AdwIcon(AdwIcons.open_menu_symbolic, size: 16),
              ),
            );
          },
        ),
        AdwSearchBar(
          revealed: _searchBarVisible,
          controller: _searchController,
          focusNode: _searchFocusNode,
          placeholder: l10n.searchFindPages,
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
          onChanged: (val) => setState(() => _searchFilter = val.toLowerCase()),
          onClose: _toggleSidebarSearch,
        ),
      ],
    );

    return AdwToolbarView(
      bottomSafeArea: false,
      topBar: topBar,
      content: Builder(
        builder: (sidebarContext) {
          final isCollapsed =
              AdwNavigationSplitViewScope.maybeOf(sidebarContext)
                      ?.isCollapsed ??
                  false;
          if (_searchFilter.isNotEmpty &&
              !hasDemoCatalogResults(catalogSections, _searchFilter)) {
            return AdwStatusPage(
              compact: true,
              icon: const AdwIcon(AdwIcons.edit_find_symbolic),
              title: Text(l10n.searchNoResultsTitle),
              description: Text(l10n.searchNoResultsDescription),
            );
          }

          void selectPage(BuildContext itemContext, DemoPage page) {
            _selectedPage.value = page;
            AdwNavigationSplitViewScope.maybeOf(itemContext)?.showContentPage();
          }

          if (isCollapsed) {
            final bottomSafeInset = adwBottomSystemInset(sidebarContext);
            return AdwSidebarFocusGroup(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(12, 24, 12, bottomSafeInset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final section in catalogSections)
                      if (section.visibleEntries(_searchFilter).isNotEmpty)
                        AdwPreferencesGroup(
                          margin: const EdgeInsets.only(bottom: 28),
                          title: section.title != null
                              ? Text(section.title!)
                              : null,
                          children: [
                            for (final entry
                                in section.visibleEntries(_searchFilter))
                              Builder(
                                builder: (itemContext) => AdwActionRow(
                                  minHeight: AdwMetrics.rowMinHeight,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 16,
                                  ),
                                  prefix: entry.resolveIcon(size: 16),
                                  title: Text(entry.title),
                                  trailing: const AdwIcon(
                                    AdwIcons.go_next_symbolic,
                                    size: 16,
                                  ),
                                  onPressed: () =>
                                      selectPage(itemContext, entry.page),
                                ),
                              ),
                          ],
                        ),
                  ],
                ),
              ),
            );
          }

          return ValueListenableBuilder<DemoPage>(
            valueListenable: _selectedPage,
            builder: (context, selected, _) {
              final sections = <AdwSidebarSection>[];
              for (final section in catalogSections) {
                final entries = section.visibleEntries(_searchFilter);
                if (entries.isEmpty) continue;
                sections.add(
                  AdwSidebarSection(
                    title: section.title,
                    items: [
                      for (final entry in entries)
                        AdwSidebarItem(
                          icon: entry.resolveIcon(),
                          title: Text(entry.title),
                          isSelected: selected == entry.page,
                          onTap: () => selectPage(sidebarContext, entry.page),
                        ),
                    ],
                  ),
                );
              }
              return AdwSidebar(sections: sections);
            },
          );
        },
      ),
    );
  }

  bool _isScrollablePage(DemoPage page) {
    return switch (page) {
      DemoPage.boxedLists ||
      DemoPage.toggleGroups ||
      DemoPage.buttons ||
      DemoPage.banner ||
      DemoPage.progressBar ||
      DemoPage.avatar ||
      DemoPage.notifications ||
      DemoPage.mediaPlayer ||
      DemoPage.systemTray ||
      DemoPage.dragDrop ||
      DemoPage.polkit ||
      DemoPage.appearance =>
        true,
      _ => false,
    };
  }

  Widget _buildContent() {
    return ValueListenableBuilder<DemoPage>(
      valueListenable: _selectedPage,
      builder: (context, selectedPage, _) {
        if (selectedPage == DemoPage.bottomSheet) {
          return const BottomSheetPage();
        }

        return AdwToolbarView(
          bottomSafeArea: !_isScrollablePage(selectedPage),
          topBar: Builder(
            builder: (contentContext) {
              final isCollapsed =
                  AdwNavigationSplitViewScope.maybeOf(contentContext)
                          ?.isCollapsed ??
                      false;
              return AdwHeaderBar(
                isFlat: true,
                showWindowControls: true,
                showStartWindowControls: isCollapsed,
                showEndWindowControls: true,
              );
            },
          ),
          content: KeyedSubtree(
            key: ValueKey(selectedPage),
            child: _buildPageBody(selectedPage),
          ),
        );
      },
    );
  }

  Widget _buildPageBody(DemoPage selectedPage) {
    return switch (selectedPage) {
      DemoPage.welcome => const WelcomePage(),
      DemoPage.navigationView => const NavigationViewPage(),
      DemoPage.splitViews => const SplitViewsPage(),
      DemoPage.viewSwitcher => const ViewSwitcherPage(),
      DemoPage.tabView => const TabViewPage(),
      DemoPage.bottomSheet => const BottomSheetPage(),
      DemoPage.carousel => const CarouselPage(),
      DemoPage.boxedLists => const BoxedListsPage(),
      DemoPage.toggleGroups => const ToggleGroupsPage(),
      DemoPage.buttons => const ButtonsPage(),
      DemoPage.banner => const BannerPage(),
      DemoPage.toasts => const ToastPage(),
      DemoPage.alertDialog => const AlertDialogPage(),
      DemoPage.aboutDialog => const AboutDialogPage(),
      DemoPage.appearance => AppearancePage(
          currentThemeMode: widget.currentThemeMode,
          currentAccent: widget.currentAccent,
          onThemeModeChanged: widget.onThemeModeChanged,
          onAccentChanged: widget.onAccentChanged,
        ),
      DemoPage.spinner => const SpinnerPage(),
      DemoPage.progressBar => const ProgressBarPage(),
      DemoPage.avatar => const AvatarPage(),
      DemoPage.clamp => const ClampPage(),
      DemoPage.wrapBox => const WrapBoxPage(),
      DemoPage.multiLayoutView => const MultiLayoutViewPage(),
      DemoPage.styleClasses => const StyleClassesPage(),
      DemoPage.animations => const AnimationsPage(),
      DemoPage.notifications => const NotificationsPage(),
      DemoPage.mediaPlayer => const MediaPlayerPage(),
      DemoPage.systemTray => const SystemTrayPage(),
      DemoPage.dragDrop => const DragDropPage(),
      DemoPage.files => const FileExplorerPage(),
      DemoPage.console => const ConsolePage(),
      DemoPage.textEditor => const TextEditorPage(),
      DemoPage.imageViewer => const ImageViewerPage(),
      DemoPage.documentView => const DocumentViewerPage(),
      DemoPage.polkit => const PolkitPage(),
    };
  }
}
