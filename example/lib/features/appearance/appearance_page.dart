import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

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
    final theme = AdwTheme.of(context);
    return AdwPreferencesPage(
      title: const Text('Appearance & Accent'),
      description: const Text(
        'Configure color schemes and system accent color.',
      ),
      children: [
        AdwPreferencesGroup(
          title: const Text('Color Scheme'),
          description: const Text('Choose light, dark, or follow system'),
          children: [
            AdwComboRow<AdwThemeMode>(
              title: const Text('Theme Mode'),
              selectedItem: currentThemeMode,
              items: AdwThemeMode.values,
              itemTitleBuilder: (mode) => switch (mode) {
                AdwThemeMode.system => 'System Default',
                AdwThemeMode.light => 'Light',
                AdwThemeMode.dark => 'Dark',
              },
              onSelected: onThemeModeChanged,
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Accent Color', style: theme.typography.heading),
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
