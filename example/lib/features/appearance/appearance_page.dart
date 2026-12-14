import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';
import 'accent_color_picker.dart';

class AppearancePage extends StatelessWidget {
  final AdwThemeMode currentThemeMode;
  final AdwAccentColor? currentAccent;
  final ValueChanged<AdwThemeMode> onThemeModeChanged;
  final ValueChanged<AdwAccentColor?> onAccentChanged;

  const AppearancePage({
    super.key,
    required this.currentThemeMode,
    required this.currentAccent,
    required this.onThemeModeChanged,
    required this.onAccentChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);
    return AdwPreferencesPage(
      title: Text(l10n.appearanceTitle),
      description: Text(l10n.appearanceDesc),
      children: [
        AdwPreferencesGroup(
          title: Text(l10n.colorSchemeTitle),
          description: Text(l10n.colorSchemeDesc),
          children: [
            AdwComboRow<AdwThemeMode>(
              title: Text(l10n.themeModeTitle),
              selectedItem: currentThemeMode,
              items: AdwThemeMode.values,
              itemTitleBuilder: (mode) => switch (mode) {
                AdwThemeMode.system => l10n.themeModeSystemDefault,
                AdwThemeMode.light => l10n.themeModeLight,
                AdwThemeMode.dark => l10n.themeModeDark,
              },
              onSelected: onThemeModeChanged,
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.accentColorTitle, style: theme.typography.heading),
                  const SizedBox(height: 12),
                  AccentColorPicker(
                    selectedAccent: currentAccent,
                    onChanged: onAccentChanged,
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
