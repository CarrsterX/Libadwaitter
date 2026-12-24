import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

class NavigationViewPage extends StatelessWidget {
  const NavigationViewPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.navigationView, size: 128),
      title: Text(l10n.pageNavigationView),
      description: Text(l10n.navViewDesc),
      child: Center(
        child: AdwButton.pill(
          onPressed: () => showAdwDialog<void>(
            context: context,
            builder: (_) => const _NavigationViewDemoDialog(),
          ),
          child: Text(l10n.commonRunDemo),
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

  AdwNavigationPage _buildPage3(AdwThemeData theme, AppLocalizations l10n) =>
      _buildPage(
        'page-3',
        l10n.navViewPageTitle(3),
        Text(l10n.navViewThisIsPage3, style: theme.typography.heading),
      );

  AdwNavigationPage _buildPage4(AdwThemeData theme, AppLocalizations l10n) =>
      _buildPage(
        'page-4',
        l10n.navViewPageTitle(4),
        AdwButton.pill(
          onPressed: () => _controller.push(_buildPage3(theme, l10n)),
          child: Text(l10n.navViewOpenPage(3)),
        ),
      );

  AdwNavigationPage _buildPage2(AdwThemeData theme, AppLocalizations l10n) =>
      _buildPage(
        'page-2',
        l10n.navViewPageTitle(2),
        AdwButton.pill(
          onPressed: () => _controller.push(_buildPage4(theme, l10n)),
          child: Text(l10n.navViewOpenPage(4)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);
    final initialPage = _buildPage(
      'page-1',
      l10n.navViewPageTitle(1),
      IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AdwButton.pill(
              onPressed: () => _controller.push(_buildPage2(theme, l10n)),
              child: Text(l10n.navViewOpenPage(2)),
            ),
            const SizedBox(height: 18),
            AdwButton.pill(
              onPressed: () => _controller.push(_buildPage3(theme, l10n)),
              child: Text(l10n.navViewOpenPage(3)),
            ),
          ],
        ),
      ),
    );

    return AdwDialog(
      contentWidth: 360,
      contentHeight: 360,
      title: l10n.pageNavigationView,
      child: AdwNavigationView(
        controller: _controller,
        initialPage: initialPage,
      ),
    );
  }
}
