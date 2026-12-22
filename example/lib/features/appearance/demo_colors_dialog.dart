import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../app/demo_icon_theme.dart';
import '../../l10n/generated/app_localizations.dart';
import 'accent_color_picker.dart';

/// Displays the Theme modal dialog for switching between Light, Dark, and
/// System themes, choosing an Accent Color, and toggling accessibility options.
Future<void> showDemoColorsDialog({
  required BuildContext context,
  required AdwThemeMode currentThemeMode,
  required AdwAccentColor? currentAccent,
  required ValueChanged<AdwThemeMode> onThemeModeChanged,
  required ValueChanged<AdwAccentColor?> onAccentChanged,
}) {
  return showAdwDialog<void>(
    context: context,
    builder: (dialogContext) => _DemoColorsDialog(
      initialThemeMode: currentThemeMode,
      initialAccent: currentAccent,
      onThemeModeChanged: onThemeModeChanged,
      onAccentChanged: onAccentChanged,
    ),
  );
}

class _DemoColorsDialog extends StatefulWidget {
  const _DemoColorsDialog({
    required this.initialThemeMode,
    required this.initialAccent,
    required this.onThemeModeChanged,
    required this.onAccentChanged,
  });

  final AdwThemeMode initialThemeMode;
  final AdwAccentColor? initialAccent;
  final ValueChanged<AdwThemeMode> onThemeModeChanged;
  final ValueChanged<AdwAccentColor?> onAccentChanged;

  @override
  State<_DemoColorsDialog> createState() => _DemoColorsDialogState();
}

class _DemoColorsDialogState extends State<_DemoColorsDialog> {
  late AdwThemeMode _themeMode = widget.initialThemeMode;
  late AdwAccentColor? _accent = widget.initialAccent;

  @override
  void initState() {
    super.initState();
    if (AdwSystemIcons.isSupported &&
        AdwSystemIcons.themeNameNotifier.value == null) {
      AdwSystemIcons.getIconThemeName();
    }
  }

  void _selectThemeMode(AdwThemeMode mode) {
    setState(() => _themeMode = mode);
    widget.onThemeModeChanged(mode);
  }

  void _selectAccent(AdwAccentColor? accent) {
    setState(() => _accent = accent);
    widget.onAccentChanged(accent);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);
    final accentColor = theme.colors.accentColor;
    final bool showSwitchIconsOption = kIsWeb ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.windows;
    final bool showSystemIconsOption = AdwSystemIcons.isSupported;
    final bool showAndroidIconsOption = DemoIconTheme.isAndroidChoiceSupported;
    final bool showAnyIconsOption = showSystemIconsOption || showAndroidIconsOption;
    final double dialogHeight = kIsWeb
        ? 540
        : (showSwitchIconsOption && showAnyIconsOption
            ? 680
            : (showSwitchIconsOption || showAnyIconsOption ? 620 : 520));

    return AdwDialog(
      title: l10n.menuTheme,
      contentWidth: 480,
      contentHeight: dialogHeight,
      child: AdwToolbarView(
        topBar: AdwHeaderBar(
          isFlat: true,
          showBackButton: false,
          title: Text(l10n.menuTheme),
        ),
        content: AdwPreferencesPage(
          children: [
            AdwPreferencesGroup(
              title: Text(l10n.colorSchemeTitle),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _ThemeSwatch(
                        mode: AdwThemeMode.system,
                        label: l10n.themeModeSystem,
                        selected: _themeMode == AdwThemeMode.system,
                        accentColor: accentColor,
                        onTap: () => _selectThemeMode(AdwThemeMode.system),
                      ),
                      _ThemeSwatch(
                        mode: AdwThemeMode.light,
                        label: l10n.themeModeLight,
                        selected: _themeMode == AdwThemeMode.light,
                        accentColor: accentColor,
                        onTap: () => _selectThemeMode(AdwThemeMode.light),
                      ),
                      _ThemeSwatch(
                        mode: AdwThemeMode.dark,
                        label: l10n.themeModeDark,
                        selected: _themeMode == AdwThemeMode.dark,
                        accentColor: accentColor,
                        onTap: () => _selectThemeMode(AdwThemeMode.dark),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            AdwPreferencesGroup(
              title: Text(l10n.accentColorTitle),
              description: Text(
                kIsWeb
                    ? l10n.accentColorDescWeb
                    : l10n.accentColorDescNative,
              ),
              children: [
                if (!kIsWeb)
                  AdwActionRow(
                    title: Text(l10n.adaptiveSystemColor),
                    subtitle: Text(l10n.adaptiveSystemColorDesc),
                    onPressed: () => _selectAccent(null),
                    trailing: _accent == null
                        ? Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: accentColor,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: AdwIcon(
                                AdwIcons.object_select_symbolic,
                                size: 14,
                                color: theme.colors.accentForeground,
                              ),
                            ),
                          )
                        : Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.colors.borderColor,
                                width: 1.5,
                              ),
                            ),
                          ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                    child: AccentColorPicker(
                      selectedAccent: kIsWeb
                          ? (_accent ?? AdwAccentColor.blue)
                          : _accent,
                      swatchSize: 32,
                      spacing: 12,
                      onChanged: _selectAccent,
                    ),
                ),
              ],
            ),
            if (showSystemIconsOption)
              AdwPreferencesGroup(
                title: Text(l10n.iconSourceTitle),
                children: [
                  ValueListenableBuilder<AdwSystemIconMode>(
                    valueListenable: AdwSystemIcons.modeNotifier,
                    builder: (context, iconMode, _) {
                      return ValueListenableBuilder<String?>(
                        valueListenable: AdwSystemIcons.themeNameNotifier,
                        builder: (context, themeName, _) {
                          final subtitle = (themeName != null &&
                                  themeName.isNotEmpty)
                              ? '${l10n.iconSourceRowDesc} ($themeName)'
                              : l10n.iconSourceRowDesc;
                          return AdwComboRow<AdwSystemIconMode>(
                            title: Text(l10n.iconSourceRowTitle),
                            subtitle: Text(subtitle),
                            selectedItem: iconMode,
                            items: const [
                              AdwSystemIconMode.auto,
                              AdwSystemIconMode.system,
                              AdwSystemIconMode.adwaitter,
                            ],
                            itemTitleBuilder: (mode) => switch (mode) {
                              AdwSystemIconMode.auto => l10n.iconSourceAuto,
                              AdwSystemIconMode.system => l10n.iconSourceSystem,
                              AdwSystemIconMode.adwaitter =>
                                l10n.iconSourceAdwaitter,
                            },
                            onSelected: (mode) {
                              AdwSystemIcons.mode = mode;
                            },
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            if (showAndroidIconsOption)
              AdwPreferencesGroup(
                title: Text(l10n.iconSourceTitle),
                children: [
                  ValueListenableBuilder<DemoIconThemeMode>(
                    valueListenable: DemoIconTheme.modeNotifier,
                    builder: (context, iconMode, _) {
                      return AdwComboRow<DemoIconThemeMode>(
                        title: Text(l10n.iconSourceRowTitle),
                        subtitle: Text(l10n.iconSourceAndroidRowDesc),
                        selectedItem: iconMode,
                        items: const [
                          DemoIconThemeMode.adwaitter,
                          DemoIconThemeMode.material,
                          DemoIconThemeMode.cupertino,
                        ],
                        itemTitleBuilder: (mode) => switch (mode) {
                          DemoIconThemeMode.adwaitter =>
                            l10n.iconSourceAdwaitter,
                          DemoIconThemeMode.material => l10n.iconSourceMaterial,
                          DemoIconThemeMode.cupertino =>
                            l10n.iconSourceCupertino,
                        },
                        onSelected: (mode) {
                          DemoIconTheme.mode = mode;
                        },
                      );
                    },
                  ),
                ],
              ),
            if (showSwitchIconsOption)
              AdwPreferencesGroup(
                title: Text(l10n.accessibilityTitle),
                children: [
                  ValueListenableBuilder<bool>(
                    valueListenable: AdwDesktopSettings.showStatusShapes,
                    builder: (context, showShapes, _) {
                      return AdwSwitchRow(
                        title: Text(l10n.switchStatusShapes),
                        subtitle: Text(l10n.switchStatusShapesDesc),
                        value: showShapes,
                        onChanged: (value) {
                          AdwDesktopSettings.showStatusShapes.value = value;
                        },
                      );
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ThemeSwatch extends StatefulWidget {
  const _ThemeSwatch({
    required this.mode,
    required this.label,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  final AdwThemeMode mode;
  final String label;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  State<_ThemeSwatch> createState() => _ThemeSwatchState();
}

class _ThemeSwatchState extends State<_ThemeSwatch> {
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);

    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      onTap: widget.onTap,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (focused) {
          if (_isFocused != focused) setState(() => _isFocused = focused);
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 56,
                height: 56,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (_isFocused)
                      Positioned(
                        left: -1,
                        right: -1,
                        top: -1,
                        bottom: -1,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.colors.focusBorderColor,
                                width: 2.0,
                              ),
                            ),
                          ),
                        ),
                      ),
                    Center(
                      child: Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: widget.selected
                                ? widget.accentColor
                                : theme.colors.foreground
                                    .withValues(alpha: 0.16),
                            width: widget.selected ? 2.5 : 1.0,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(1.5),
                          child: ClipOval(
                            child: CustomPaint(
                              painter: _ThemeCirclePainter(mode: widget.mode),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (widget.selected)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: widget.accentColor,
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: AdwIcon(
                              AdwIcons.object_select_symbolic,
                              size: 14,
                              color: Color(0xFFFFFFFF),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.label,
                style: theme.typography.caption.copyWith(
                  color: widget.selected
                      ? theme.colors.foreground
                      : theme.colors.secondaryForeground,
                  fontWeight:
                      widget.selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeCirclePainter extends CustomPainter {
  const _ThemeCirclePainter({required this.mode});

  final AdwThemeMode mode;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    const lightColor = AdwColors.light1;
    const darkColor = AdwColors.dark4;

    switch (mode) {
      case AdwThemeMode.light:
        canvas.drawRect(rect, Paint()..color = lightColor);
      case AdwThemeMode.dark:
        canvas.drawRect(rect, Paint()..color = darkColor);
      case AdwThemeMode.system:
        canvas.drawRect(rect, Paint()..color = darkColor);
        final path = Path()
          ..moveTo(0, 0)
          ..lineTo(size.width, 0)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(path, Paint()..color = lightColor);
    }
  }

  @override
  bool shouldRepaint(covariant _ThemeCirclePainter oldDelegate) {
    return mode != oldDelegate.mode;
  }
}

class _AccentSwatch extends StatefulWidget {
  const _AccentSwatch({
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final AdwAccentColor accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_AccentSwatch> createState() => _AccentSwatchState();
}

class _AccentSwatchState extends State<_AccentSwatch> {
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);

    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.accent.name,
      onTap: widget.onTap,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (focused) {
          if (_isFocused != focused) setState(() => _isFocused = focused);
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (_isFocused)
                Positioned(
                  left: -3.5,
                  right: -3.5,
                  top: -3.5,
                  bottom: -3.5,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.colors.focusBorderColor,
                          width: 2.0,
                        ),
                      ),
                    ),
                  ),
                ),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: widget.selected
                      ? Border.all(
                          color: theme.colors.foreground,
                          width: 2.5,
                        )
                      : null,
                ),
                padding: EdgeInsets.all(widget.selected ? 2.5 : 0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: widget.accent.color,
                    shape: BoxShape.circle,
                  ),
                  child: widget.selected
                      ? const Center(
                          child: AdwIcon(
                            AdwIcons.object_select_symbolic,
                            size: 14,
                            color: Color(0xFFFFFFFF),
                          ),
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
