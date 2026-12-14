import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';
import 'tab_view_demo_window.dart';

class TabViewPage extends StatelessWidget {
  const TabViewPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.tabView, size: 128),
      title: Text(l10n.pageTabView),
      description: Text(l10n.tabViewDesc),
      child: Center(
        child: AdwButton.pill(
          onPressed: () => openTabViewDemoWindow(context),
          child: Text(l10n.commonRunDemo),
        ),
      ),
    );
  }
}

