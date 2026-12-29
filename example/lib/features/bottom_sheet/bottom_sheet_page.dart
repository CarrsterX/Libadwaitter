import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

class BottomSheetPage extends StatelessWidget {
  const BottomSheetPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);
    final isCollapsed =
        AdwNavigationSplitViewScope.maybeOf(context)?.isCollapsed ?? false;

    return AdwBottomSheet(
      sheetHeight: 283.0,
      content: AdwToolbarView(
        topBar: AdwHeaderBar(
          isFlat: true,
          showWindowControls: true,
          showStartWindowControls: isCollapsed,
          showEndWindowControls: true,
        ),
        content: AdwStatusPage(
          icon: const DemoWidgetIcon(DemoIconType.bottomSheet, size: 128),
          title: Text(l10n.pageBottomSheet),
          description: Text(l10n.bottomSheetDesc),
        ),
      ),
      sheet: AdwToolbarView(
        topBar: const AdwHeaderBar(isFlat: true),
        content: Center(
          child: AdwIcon(
            AdwIcons.go_down_symbolic,
            size: 128,
            color: theme.colors.statusIconColor,
          ),
        ),
      ),
      bottomBar: SizedBox(
        height: 46.0,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Center(
            child: Text(
              l10n.bottomSheetPullUp,
              style: theme.typography.body,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}
