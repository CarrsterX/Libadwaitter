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
        final textScale =
            MediaQuery.maybeTextScalerOf(dialogContext)?.scale(1.0) ?? 1.0;
        final breakpointPx = adwLengthUnitToPx(
          AdwLengthUnit.sp,
          500.0,
          textScale: textScale,
        );

        return AdwDialog(
          contentWidth: 800.0,
          contentHeight: 600.0,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth <= breakpointPx;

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
                      sidebar: AdwToolbarView(
                        topBar: AdwHeaderBar(
                          isFlat: true,
                          showTitle: false,
                          showWindowControls: false,
                        ),
                        content: AdwLayoutSlot(id: 'sidebar'),
                      ),
                      content: AdwToolbarView(
                        topBar: AdwHeaderBar(
                          isFlat: true,
                          showTitle: false,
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
