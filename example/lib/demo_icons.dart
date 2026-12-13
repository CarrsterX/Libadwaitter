import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

typedef DemoIconType = AdwWidgetIconType;

/// Crisp vector symbolic icons matching the `adwaita-1-demo` widget icons.
class DemoWidgetIcon extends StatelessWidget {
  final DemoIconType type;
  final double? size;
  final Color? color;

  const DemoWidgetIcon(
    this.type, {
    super.key,
    this.size,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedColor = color ??
        IconTheme.of(context).color ??
        AdwTheme.maybeOf(context)?.colors.windowForeground;

    return AdwWidgetIcon(
      type,
      size: size,
      color: resolvedColor,
    );
  }
}
