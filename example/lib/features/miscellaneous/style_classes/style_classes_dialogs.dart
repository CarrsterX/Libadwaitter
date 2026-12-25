import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import 'package:example/app/adwaitter_logo.dart';

class StatusPageDemoDialog extends StatefulWidget {
  const StatusPageDemoDialog({super.key});

  @override
  State<StatusPageDemoDialog> createState() => _StatusPageDemoDialogState();
}

class _StatusPageDemoDialogState extends State<StatusPageDemoDialog> {
  bool _showSidebar = true;

  @override
  Widget build(BuildContext context) {
    return AdwDialog(
      title: 'Status Pages',
      contentWidth: 640.0,
      contentHeight: 480.0,
      child: AdwToolbarView(
        topBarStyle: AdwToolbarStyle.raised,
        topBar: AdwHeaderBar(
          title: const Text('Status Pages'),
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
          sidebar: const AdwTooltip(
            message: 'compact',
            child: AdwStatusPage(
              compact: true,
              icon: AdwaitterSymbolicLogo(),
              title: Text('Compact'),
              description: Text(
                'This status page has the "compact" style class',
              ),
            ),
          ),
          content: const AdwStatusPage(
            icon: AdwaitterSymbolicLogo(size: 128.0),
            title: Text('Regular'),
            description: Text(
              'This is a regular status page for comparison',
            ),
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
    return AdwDialog(
      title: 'Sidebar',
      contentWidth: 720.0,
      contentHeight: 480.0,
      child: AdwNavigationSplitView(
        sidebarWidth: 220.0,
        breakpoint: 400.0,
        sidebarTitle: 'Sidebar',
        contentTitle: 'Sidebar',
        sidebar: AdwToolbarView(
          topBar: Builder(
            builder: (ctx) {
              final isCollapsed =
                  AdwNavigationSplitViewScope.maybeOf(ctx)?.isCollapsed ??
                      false;
              return AdwHeaderBar(
                isFlat: true,
                showTitle: false,
                showWindowControls: isCollapsed,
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
                            title: Text('Item ${i + 1}'),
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
        content: const AdwToolbarView(
          topBar: AdwHeaderBar(
            isFlat: true,
            title: Text('Sidebar'),
          ),
          content: AdwStatusPage(
            title: Text('Sidebar'),
            description: Text('Select an item from the sidebar'),
          ),
        ),
      ),
    );
  }
}
