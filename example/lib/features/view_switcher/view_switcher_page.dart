import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';

class ViewSwitcherPage extends StatelessWidget {
  const ViewSwitcherPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.viewSwitcher, size: 128),
      title: const Text('View Switcher'),
      description: const Text("Widgets to switch the window's view"),
      child: Center(
        child: AdwButton.pill(
          onPressed: () => showAdwDialog<void>(
            context: context,
            builder: (_) => const _ViewSwitcherDemoDialog(),
          ),
          child: const Text('Run the Demo'),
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

  static const _items = [
    AdwViewSwitcherItem(
      icon: DemoWidgetIcon(DemoIconType.clockWorld, size: 16),
      title: 'World',
    ),
    AdwViewSwitcherItem(
      icon: DemoWidgetIcon(DemoIconType.clockAlarm, size: 16),
      title: 'Alarm',
    ),
    AdwViewSwitcherItem(
      icon: DemoWidgetIcon(DemoIconType.clockStopwatch, size: 16),
      title: 'Stopwatch',
      badgeNumber: 3,
    ),
    AdwViewSwitcherItem(
      icon: DemoWidgetIcon(DemoIconType.clockTimer, size: 16),
      title: 'Timer',
      needsAttention: true,
    ),
  ];

  static const _pages = [
    AdwStatusPage(
      icon: DemoWidgetIcon(DemoIconType.clockWorld, size: 128),
      title: Text('World'),
      description: Text('World clocks view'),
    ),
    AdwStatusPage(
      icon: DemoWidgetIcon(DemoIconType.clockAlarm, size: 128),
      title: Text('Alarm'),
      description: Text('Alarms view'),
    ),
    AdwStatusPage(
      icon: DemoWidgetIcon(DemoIconType.clockStopwatch, size: 128),
      title: Text('Stopwatch'),
      description: Text('3 active laps'),
    ),
    AdwStatusPage(
      icon: DemoWidgetIcon(DemoIconType.clockTimer, size: 128),
      title: Text('Timer'),
      description: Text('Timer needs attention'),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return AdwDialog(
      contentWidth: 640,
      contentHeight: 480,
      title: 'AdwViewSwitcher Demo',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth <= 550;
          return AdwToolbarView(
            topBar: AdwHeaderBar(
              isFlat: true,
              title: isNarrow ? const Text('AdwViewSwitcher Demo') : null,
              titleWidget: isNarrow
                  ? null
                  : AdwViewSwitcher(
                      items: _items,
                      currentIndex: _currentIndex,
                      policy: AdwViewSwitcherPolicy.wide,
                      onIndexChanged: (i) => setState(() => _currentIndex = i),
                    ),
            ),
            content: _pages[_currentIndex],
            bottomBar: AdwViewSwitcherBar(
              items: _items,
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
