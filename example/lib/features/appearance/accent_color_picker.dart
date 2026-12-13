import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

class AccentColorPicker extends StatelessWidget {
  final AdwAccentColor? selectedAccent;
  final ValueChanged<AdwAccentColor?> onChanged;
  final double swatchSize;
  final double spacing;

  const AccentColorPicker({
    super.key,
    required this.selectedAccent,
    required this.onChanged,
    this.swatchSize = 32.0,
    this.spacing = 10.0,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      children: [
        for (final accent in AdwAccentColor.values)
          _AccentColorSwatch(
            accent: accent,
            isSelected: (selectedAccent ?? AdwAccentColor.blue) == accent,
            size: swatchSize,
            focusBorderColor: theme.colors.focusBorderColor,
            checkColor: theme.colors.accentForeground,
            onTap: () => onChanged(accent),
          ),
      ],
    );
  }
}

class _AccentColorSwatch extends StatefulWidget {
  final AdwAccentColor accent;
  final bool isSelected;
  final double size;
  final Color focusBorderColor;
  final Color checkColor;
  final VoidCallback onTap;

  const _AccentColorSwatch({
    required this.accent,
    required this.isSelected,
    required this.size,
    required this.focusBorderColor,
    required this.checkColor,
    required this.onTap,
  });

  @override
  State<_AccentColorSwatch> createState() => _AccentColorSwatchState();
}

class _AccentColorSwatchState extends State<_AccentColorSwatch> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: widget.isSelected,
      label: widget.accent.name,
      onTap: widget.onTap,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          onTap: widget.onTap,
          child: SizedBox(
            width: widget.size + 6,
            height: widget.size + 6,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (_focused)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: widget.focusBorderColor,
                        width: 2.0,
                      ),
                    ),
                    child: SizedBox(
                      width: widget.size + 6,
                      height: widget.size + 6,
                    ),
                  ),
                Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    color: widget.accent.color,
                    shape: BoxShape.circle,
                  ),
                  child: widget.isSelected
                      ? Center(
                          child: Icon(
                            AdwIcons.object_select_symbolic,
                            size: widget.size * 0.5,
                            color: widget.checkColor,
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
