import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';

class NavigationViewPage extends StatelessWidget {
  const NavigationViewPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.navigationView, size: 128),
      title: const Text('Navigation View'),
      description: const Text('A page-based navigation container'),
      child: Center(
        child: AdwButton.pill(
          onPressed: () => showAdwDialog<void>(
            context: context,
            builder: (_) => const _NavigationViewDemoDialog(),
          ),
          child: const Text('Run the Demo'),
        ),
      ),
    );
  }
}

class _NavigationViewDemoDialog extends StatefulWidget {
  const _NavigationViewDemoDialog();

  @override
  State<_NavigationViewDemoDialog> createState() =>
      _NavigationViewDemoDialogState();
}

class _NavigationViewDemoDialogState extends State<_NavigationViewDemoDialog> {
  final AdwNavigationViewController _controller = AdwNavigationViewController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  AdwNavigationPage _buildPage(
    String tag,
    String title,
    Widget content,
  ) {
    return AdwNavigationPage(
      tag: tag,
      title: title,
      child: AdwToolbarView(
        topBar: AdwHeaderBar(isFlat: true, title: Text(title)),
        content: Center(child: content),
      ),
    );
  }

  AdwNavigationPage _buildPage3(AdwThemeData theme) => _buildPage(
        'page-3',
        'Page 3',
        Text('This is Page 3', style: theme.typography.heading),
      );

  AdwNavigationPage _buildPage4(AdwThemeData theme) => _buildPage(
        'page-4',
        'Page 4',
        AdwButton.pill(
          onPressed: () => _controller.push(_buildPage3(theme)),
          child: const Text('Open Page 3'),
        ),
      );

  AdwNavigationPage _buildPage2(AdwThemeData theme) => _buildPage(
        'page-2',
        'Page 2',
        AdwButton.pill(
          onPressed: () => _controller.push(_buildPage4(theme)),
          child: const Text('Open Page 4'),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final initialPage = _buildPage(
      'page-1',
      'Page 1',
      IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AdwButton.pill(
              onPressed: () => _controller.push(_buildPage2(theme)),
              child: const Text('Open Page 2'),
            ),
            const SizedBox(height: 18),
            AdwButton.pill(
              onPressed: () => _controller.push(_buildPage3(theme)),
              child: const Text('Open Page 3'),
            ),
          ],
        ),
      ),
    );

    return AdwDialog(
      contentWidth: 360,
      contentHeight: 360,
      title: 'Navigation View',
      child: AdwNavigationView(
        controller: _controller,
        initialPage: initialPage,
      ),
    );
  }
}
