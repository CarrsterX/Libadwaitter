import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

class ButtonsPage extends StatelessWidget {
  const ButtonsPage({super.key});

  List<AdwSplitButtonMenuItem> _buildSampleMenu(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return [
      for (var i = 1; i <= 3; i++)
        AdwSplitButtonMenuItem(
          label: l10n.buttonsItemLabel(i),
          onPressed: () {},
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final menuItems = _buildSampleMenu(context);

    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.buttons, size: 128),
      title: Text(l10n.pageButtons),
      description: Text(l10n.buttonsDesc),
      maxWidth: 400.0,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                AdwSplitButton(
                  icon: const AdwIcon(AdwIcons.document_open_symbolic),
                  onPressed: () {},
                  menuItems: menuItems,
                ),
                AdwSplitButton(
                  label: l10n.buttonsOpenLabel,
                  onPressed: () {},
                  menuItems: menuItems,
                ),
                AdwSplitButton(
                  icon: const AdwIcon(AdwIcons.document_open_symbolic),
                  label: l10n.buttonsOpenLabel,
                  onPressed: () {},
                  menuItems: menuItems,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                AdwSplitButton(
                  isFlat: true,
                  icon: const AdwIcon(AdwIcons.document_open_symbolic),
                  onPressed: () {},
                  menuItems: menuItems,
                ),
                AdwSplitButton(
                  isFlat: true,
                  label: l10n.buttonsOpenLabel,
                  onPressed: () {},
                  menuItems: menuItems,
                ),
                AdwSplitButton(
                  isFlat: true,
                  icon: const AdwIcon(AdwIcons.document_open_symbolic),
                  label: l10n.buttonsOpenLabel,
                  onPressed: () {},
                  menuItems: menuItems,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
