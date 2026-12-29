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

  AdwNavigationPage _buildPage({
    required String tag,
    required String title,
    required String Function(AppLocalizations l10n) titleBuilder,
    required WidgetBuilder contentBuilder,
  }) {
    return AdwNavigationPage(
      tag: tag,
      title: title,
      child: Builder(
        builder: (pageContext) {
          final l10n = AppLocalizations.of(pageContext)!;
          return AdwToolbarView(
            topBar: AdwHeaderBar(
              isFlat: true,
              title: Text(titleBuilder(l10n)),
            ),
            content: Center(child: contentBuilder(pageContext)),
          );
        },
      ),
    );
  }

  AdwNavigationPage _buildPage3(AppLocalizations l10n) => _buildPage(
        tag: 'page-3',
        title: l10n.navViewPageTitle(3),
        titleBuilder: (l) => l.navViewPageTitle(3),
        contentBuilder: (ctx) {
          final theme = AdwTheme.of(ctx);
          final currentL10n = AppLocalizations.of(ctx)!;
          return Text(
            currentL10n.navViewThisIsPage3,
            style: theme.typography.heading,
          );
        },
      );

  AdwNavigationPage _buildPage4(AppLocalizations l10n) => _buildPage(
        tag: 'page-4',
        title: l10n.navViewPageTitle(4),
        titleBuilder: (l) => l.navViewPageTitle(4),
        contentBuilder: (ctx) {
          final currentL10n = AppLocalizations.of(ctx)!;
          return AdwButton.pill(
            onPressed: () => _controller.push(_buildPage3(currentL10n)),
            child: Text(currentL10n.navViewOpenPage(3)),
          );
        },
      );

  AdwNavigationPage _buildPage2(AppLocalizations l10n) => _buildPage(
        tag: 'page-2',
        title: l10n.navViewPageTitle(2),
        titleBuilder: (l) => l.navViewPageTitle(2),
        contentBuilder: (ctx) {
          final currentL10n = AppLocalizations.of(ctx)!;
          return AdwButton.pill(
            onPressed: () => _controller.push(_buildPage4(currentL10n)),
            child: Text(currentL10n.navViewOpenPage(4)),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final initialPage = _buildPage(
      tag: 'page-1',
      title: l10n.navViewPageTitle(1),
      titleBuilder: (l) => l.navViewPageTitle(1),
      contentBuilder: (ctx) {
        final currentL10n = AppLocalizations.of(ctx)!;
        return IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AdwButton.pill(
                onPressed: () => _controller.push(_buildPage2(currentL10n)),
                child: Text(currentL10n.navViewOpenPage(2)),
              ),
              const SizedBox(height: 18),
              AdwButton.pill(
                onPressed: () => _controller.push(_buildPage3(currentL10n)),
                child: Text(currentL10n.navViewOpenPage(3)),
              ),
            ],
          ),
        );
      },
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
