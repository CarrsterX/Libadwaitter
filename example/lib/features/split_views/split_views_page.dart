import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

class SplitViewsPage extends StatelessWidget {
  const SplitViewsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.splitView, size: 128),
      title: Text(l10n.pageSplitViews),
      description: Text(l10n.splitViewsDesc),
      child: Center(
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AdwButton.pill(
                onPressed: () => _openNavigationSplitViewDemoDialog(context),
                child: Text(l10n.splitViewNavigation),
              ),
              const SizedBox(height: 18),
              AdwButton.pill(
                onPressed: () => showAdwDialog<void>(
                  context: context,
                  builder: (_) => const _OverlaySplitViewDemoDialog(),
                ),
                child: Text(l10n.splitViewOverlay),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openNavigationSplitViewDemoDialog(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    showAdwDialog<void>(
      context: context,
      builder: (_) => AdwDialog(
        contentWidth: 640,
        contentHeight: 480,
        title: l10n.splitViewNavigation,
        child: AdwNavigationSplitView(
          sidebarWidth: 220,
          breakpoint: 451,
          sidebarTitle: l10n.splitViewSidebar,
          contentTitle: l10n.splitViewContent,
          sidebar: AdwToolbarView(
            topBar: Builder(
              builder: (ctx) {
                final isCollapsed =
                    AdwNavigationSplitViewScope.maybeOf(ctx)?.isCollapsed ??
                        false;
                return AdwHeaderBar(
                  isFlat: true,
                  showTitle: false,
                  showWindowControls: true,
                  showStartWindowControls: true,
                  showEndWindowControls: isCollapsed,
                );
              },
            ),
            content: Builder(
              builder: (ctx) {
                final scope = AdwNavigationSplitViewScope.maybeOf(ctx);
                final isCollapsed = scope?.isCollapsed ?? false;
                return AdwStatusPage(
                  title: Text(l10n.splitViewSidebar),
                  child: isCollapsed
                      ? AdwButton.pill(
                          onPressed: scope?.showContentPage,
                          child: Text(l10n.splitViewOpenContent),
                        )
                      : null,
                );
              },
            ),
          ),
          content: AdwToolbarView(
            topBar: Builder(
              builder: (ctx) {
                final isCollapsed =
                    AdwNavigationSplitViewScope.maybeOf(ctx)?.isCollapsed ??
                        false;
                return AdwHeaderBar(
                  isFlat: true,
                  showTitle: false,
                  showWindowControls: true,
                  showStartWindowControls: isCollapsed,
                  showEndWindowControls: true,
                );
              },
            ),
            content: AdwStatusPage(title: Text(l10n.splitViewContent)),
          ),
        ),
      ),
    );
  }
}

class _OverlaySplitViewDemoDialog extends StatefulWidget {
  const _OverlaySplitViewDemoDialog();

  @override
  State<_OverlaySplitViewDemoDialog> createState() =>
      _OverlaySplitViewDemoDialogState();
}

class _OverlaySplitViewDemoDialogState
    extends State<_OverlaySplitViewDemoDialog> {
  bool _showSidebar = true;
  AdwSplitViewPosition _sidebarPosition = AdwSplitViewPosition.start;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final toggleButton = AdwButton.flat(
      width: 34,
      height: 34,
      padding: EdgeInsets.zero,
      isChecked: _showSidebar,
      onPressed: () => setState(() => _showSidebar = !_showSidebar),
      child: AdwIcon(
        _sidebarPosition == AdwSplitViewPosition.end
            ? AdwIcons.sidebar_show_right_symbolic
            : AdwIcons.sidebar_show_symbolic,
        size: 16,
      ),
    );

    return AdwDialog(
      contentWidth: 640,
      contentHeight: 480,
      title: l10n.splitViewOverlay,
      child: AdwToolbarView(
        topBarStyle: AdwToolbarStyle.raised,
        topBar: AdwHeaderBar(
          title: Text(l10n.splitViewOverlay),
          start: _sidebarPosition == AdwSplitViewPosition.start
              ? toggleButton
              : null,
          end: _sidebarPosition == AdwSplitViewPosition.end
              ? toggleButton
              : null,
        ),
        content: AdwOverlaySplitView(
          sidebarWidth: 220,
          collapseBreakpoint: 451,
          showSidebar: _showSidebar,
          sidebarPosition: _sidebarPosition,
          onShowSidebarChanged: (visible) =>
              setState(() => _showSidebar = visible),
          sidebar: AdwStatusPage(
            title: Text(l10n.splitViewSidebar),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AdwButton.pill(
                  isChecked: _sidebarPosition == AdwSplitViewPosition.start,
                  onPressed: () => setState(
                    () => _sidebarPosition = AdwSplitViewPosition.start,
                  ),
                  child: Text(l10n.splitViewStart),
                ),
                const SizedBox(height: 18),
                AdwButton.pill(
                  isChecked: _sidebarPosition == AdwSplitViewPosition.end,
                  onPressed: () => setState(
                    () => _sidebarPosition = AdwSplitViewPosition.end,
                  ),
                  child: Text(l10n.splitViewEnd),
                ),
              ],
            ),
          ),
          content: AdwStatusPage(title: Text(l10n.splitViewContent)),
        ),
      ),
    );
  }
}
