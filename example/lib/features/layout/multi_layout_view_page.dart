import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

class MultiLayoutViewPage extends StatelessWidget {
  const MultiLayoutViewPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.multiLayoutView, size: 128),
      title: Text(l10n.pageMultiLayoutView),
      description: Text(l10n.multiLayoutDesc),
      child: Center(
        child: Builder(
          builder: (innerContext) => AdwButton.pill(
            onPressed: () => _openDemoDialog(innerContext),
            child: Text(l10n.commonRunDemo),
          ),
        ),
      ),
    );
  }

  void _openDemoDialog(BuildContext context) {
    showAdwDialog<void>(
      context: context,
      builder: (dialogContext) {
        final l10n = AppLocalizations.of(dialogContext)!;
        final theme = AdwTheme.of(dialogContext);

        return AdwDialog(
          title: l10n.pageMultiLayoutView,
          contentWidth: 800.0,
          contentHeight: 600.0,
          child: AdwBreakpointBin(
            breakpoints: const [
              AdwBreakpoint(name: 'narrow', maxWidth: 500.0),
            ],
            builder: (context, breakpoint, _) {
              final isNarrow = breakpoint?.name == 'narrow';

              return AdwMultiLayoutView(
                layoutName: isNarrow ? 'narrow' : 'wide',
                children: {
                  'sidebar': Center(
                    child: Text(l10n.splitViewSidebar,
                        style: theme.typography.title1),
                  ),
                  'content': Center(
                    child: Text(l10n.splitViewContent,
                        style: theme.typography.title1),
                  ),
                },
                layouts: const [
                  AdwLayout(
                    name: 'wide',
                    content: AdwOverlaySplitView(
                      collapsed: false,
                      sidebar: AdwToolbarView(
                        topBar: AdwHeaderBar(
                          isFlat: true,
                          showTitle: false,
                          showWindowControls: true,
                          showStartWindowControls: true,
                          showEndWindowControls: false,
                        ),
                        content: AdwLayoutSlot(id: 'sidebar'),
                      ),
                      content: AdwToolbarView(
                        topBar: AdwHeaderBar(
                          isFlat: true,
                          showTitle: false,
                          showWindowControls: true,
                          showStartWindowControls: false,
                          showEndWindowControls: true,
                        ),
                        content: AdwLayoutSlot(id: 'content'),
                      ),
                    ),
                  ),
                  AdwLayout(
                    name: 'narrow',
                    content: AdwToolbarView(
                      bottomBarStyle: AdwToolbarStyle.raised,
                      topBar: AdwHeaderBar(
                        isFlat: true,
                        showTitle: false,
                      ),
                      content: AdwLayoutSlot(id: 'content'),
                      bottomBar: SizedBox(
                        height: 100.0,
                        child: AdwLayoutSlot(id: 'sidebar'),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
