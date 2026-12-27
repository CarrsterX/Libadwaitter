import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import 'package:example/app/adwaitter_logo.dart';
import 'package:example/l10n/generated/app_localizations.dart';

class StatusPageDemoDialog extends StatefulWidget {
  const StatusPageDemoDialog({super.key});

  @override
  State<StatusPageDemoDialog> createState() => _StatusPageDemoDialogState();
}

class _StatusPageDemoDialogState extends State<StatusPageDemoDialog> {
  bool _showSidebar = true;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwDialog(
      title: l10n.styleClassesStatusPages,
      contentWidth: 640.0,
      contentHeight: 480.0,
      child: AdwToolbarView(
        bottomSafeArea: false,
        topBarStyle: AdwToolbarStyle.raised,
        topBar: AdwHeaderBar(
          title: Text(l10n.styleClassesStatusPages),
          start: AdwButton.flat(
            isChecked: _showSidebar,
            padding: const EdgeInsets.all(6.0),
            onPressed: () => setState(() => _showSidebar = !_showSidebar),
            child: const AdwIcon(AdwIcons.sidebar_show_symbolic, size: 16.0),
          ),
        ),
        content: AdwOverlaySplitView(
          showSidebar: _showSidebar,
          collapseBreakpoint: 400.0,
          onShowSidebarChanged: (v) => setState(() => _showSidebar = v),
          sidebar: AdwTooltip(
            message: 'compact',
            child: AdwStatusPage(
              compact: true,
              icon: const AdwaitterSymbolicLogo(),
              title: Text(l10n.styleClassesCompact),
              description: Text(l10n.styleClassesCompactDesc),
            ),
          ),
          content: AdwStatusPage(
            icon: const AdwaitterSymbolicLogo(size: 128.0),
            title: Text(l10n.styleClassesRegular),
            description: Text(l10n.styleClassesRegularStatusDesc),
          ),
        ),
      ),
    );
  }
}

class SidebarDemoDialog extends StatefulWidget {
  const SidebarDemoDialog({super.key});

  @override
  State<SidebarDemoDialog> createState() => _SidebarDemoDialogState();
}

class _SidebarDemoDialogState extends State<SidebarDemoDialog> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwDialog(
      title: l10n.splitViewSidebar,
      contentWidth: 720.0,
      contentHeight: 480.0,
      child: AdwNavigationSplitView(
        sidebarWidth: 220.0,
        breakpoint: 400.0,
        sidebarTitle: l10n.splitViewSidebar,
        contentTitle: l10n.splitViewSidebar,
        sidebar: AdwToolbarView(
          bottomSafeArea: false,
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
          content: AdwTooltip(
            message: 'navigation-sidebar',
            child: Builder(
              builder: (ctx) {
                final scope = AdwNavigationSplitViewScope.maybeOf(ctx);
                final isCollapsed = scope?.isCollapsed ?? false;
                return AdwSidebar(
                  sections: [
                    AdwSidebarSection(
                      items: [
                        for (var i = 0; i < 5; i++)
                          AdwSidebarItem(
                            title: Text(l10n.buttonsItemLabel(i + 1)),
                            isSelected: !isCollapsed && _selectedIndex == i,
                            onTap: () {
                              setState(() => _selectedIndex = i);
                              if (isCollapsed) {
                                scope?.showContentPage();
                              }
                            },
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        content: AdwToolbarView(
          bottomSafeArea: false,
          topBar: Builder(
            builder: (ctx) {
              final isCollapsed =
                  AdwNavigationSplitViewScope.maybeOf(ctx)?.isCollapsed ??
                      false;
              return AdwHeaderBar(
                isFlat: true,
                title: Text(l10n.splitViewSidebar),
                showWindowControls: true,
                showStartWindowControls: isCollapsed,
                showEndWindowControls: true,
              );
            },
          ),
          content: AdwStatusPage(
            title: Text(l10n.splitViewSidebar),
            description: Text(l10n.styleClassesSidebarDesc),
          ),
        ),
      ),
    );
  }
}
