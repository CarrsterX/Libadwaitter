import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

class ViewSwitcherPage extends StatelessWidget {
  const ViewSwitcherPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.viewSwitcher, size: 128),
      title: Text(l10n.pageViewSwitcher),
      description: Text(l10n.viewSwitcherDesc),
      child: Center(
        child: AdwButton.pill(
          onPressed: () => showAdwDialog<void>(
            context: context,
            builder: (_) => const _ViewSwitcherDemoDialog(),
          ),
          child: Text(l10n.commonRunDemo),
        ),
      ),
    );
  }
}

class _ViewSwitcherDemoDialog extends StatefulWidget {
  const _ViewSwitcherDemoDialog();

  @override
  State<_ViewSwitcherDemoDialog> createState() =>
      _ViewSwitcherDemoDialogState();
}

class _ViewSwitcherDemoDialogState extends State<_ViewSwitcherDemoDialog> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final items = [
      AdwViewSwitcherItem(
        icon: const DemoWidgetIcon(DemoIconType.clockWorld, size: 16),
        title: l10n.viewSwitcherWorld,
      ),
      AdwViewSwitcherItem(
        icon: const DemoWidgetIcon(DemoIconType.clockAlarm, size: 16),
        title: l10n.viewSwitcherAlarm,
      ),
      AdwViewSwitcherItem(
        icon: const DemoWidgetIcon(DemoIconType.clockStopwatch, size: 16),
        title: l10n.viewSwitcherStopwatch,
        badgeNumber: 3,
      ),
      AdwViewSwitcherItem(
        icon: const DemoWidgetIcon(DemoIconType.clockTimer, size: 16),
        title: l10n.viewSwitcherTimer,
        needsAttention: true,
      ),
    ];

    final pages = [
      AdwStatusPage(
        icon: const DemoWidgetIcon(DemoIconType.clockWorld, size: 128),
        title: Text(l10n.viewSwitcherWorld),
        description: Text(l10n.viewSwitcherWorldDesc),
      ),
      AdwStatusPage(
        icon: const DemoWidgetIcon(DemoIconType.clockAlarm, size: 128),
        title: Text(l10n.viewSwitcherAlarm),
        description: Text(l10n.viewSwitcherAlarmDesc),
      ),
      AdwStatusPage(
        icon: const DemoWidgetIcon(DemoIconType.clockStopwatch, size: 128),
        title: Text(l10n.viewSwitcherStopwatch),
        description: Text(l10n.viewSwitcherStopwatchDesc),
      ),
      AdwStatusPage(
        icon: const DemoWidgetIcon(DemoIconType.clockTimer, size: 128),
        title: Text(l10n.viewSwitcherTimer),
        description: Text(l10n.viewSwitcherTimerDesc),
      ),
    ];

    return AdwDialog(
      contentWidth: 640,
      contentHeight: 480,
      title: l10n.viewSwitcherDemoTitle,
      child: AdwBreakpointBin(
        breakpoints: const [
          AdwBreakpoint(name: 'narrow', maxWidth: 550.0),
        ],
        builder: (context, breakpoint, _) {
          final isNarrow = breakpoint?.name == 'narrow';
          return AdwToolbarView(
            bottomSafeArea: false,
            topBar: AdwHeaderBar(
              isFlat: true,
              title: isNarrow ? Text(l10n.viewSwitcherDemoTitle) : null,
              titleWidget: isNarrow
                  ? null
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: AdwViewSwitcher(
                        items: items,
                        currentIndex: _currentIndex,
                        policy: AdwViewSwitcherPolicy.wide,
                        onIndexChanged: (i) =>
                            setState(() => _currentIndex = i),
                      ),
                    ),
            ),
            content: pages[_currentIndex],
            bottomBar: AdwViewSwitcherBar(
              isFlat: false,
              items: items,
              currentIndex: _currentIndex,
              reveal: isNarrow,
              onIndexChanged: (i) => setState(() => _currentIndex = i),
            ),
          );
        },
      ),
    );
  }
}
