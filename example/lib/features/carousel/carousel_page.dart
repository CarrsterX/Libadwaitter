import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

enum _CarouselIndicatorStyle { dots, lines }

class CarouselPage extends StatefulWidget {
  const CarouselPage({super.key});

  @override
  State<CarouselPage> createState() => _CarouselPageState();
}

class _CarouselPageState extends State<CarouselPage> {
  final AdwCarouselController _carouselController = AdwCarouselController();
  final GlobalKey _carouselKey = GlobalKey();
  Axis _orientation = Axis.horizontal;
  _CarouselIndicatorStyle _indicatorStyle = _CarouselIndicatorStyle.dots;
  bool _allowScrollWheel = true;
  bool _allowLongSwipes = false;
  bool _showNavigationButtons = false;

  @override
  void dispose() {
    _carouselController.dispose();
    super.dispose();
  }

  Widget _buildIndicator() {
    return AnimatedSwitcher(
      duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
      child: _indicatorStyle == _CarouselIndicatorStyle.dots
          ? AdwCarouselIndicatorDots(
              key: const ValueKey('dots'),
              controller: _carouselController,
              orientation: _orientation,
            )
          : AdwCarouselIndicatorLines(
              key: const ValueKey('lines'),
              controller: _carouselController,
              orientation: _orientation,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final carousel = AdwCarousel(
      key: _carouselKey,
      controller: _carouselController,
      scrollDirection: _orientation,
      allowScrollWheel: _allowScrollWheel,
      allowLongSwipes: _allowLongSwipes,
      showNavigationButtons: _showNavigationButtons,
      children: [
        AdwStatusPage(
          icon: const DemoWidgetIcon(DemoIconType.carousel, size: 128),
          title: Text(l10n.pageCarousel),
          description: Text(l10n.carouselDesc),
        ),
        _CarouselSettingsPage(
          orientation: _orientation,
          indicatorStyle: _indicatorStyle,
          allowScrollWheel: _allowScrollWheel,
          allowLongSwipes: _allowLongSwipes,
          showNavigationButtons: _showNavigationButtons,
          onOrientationChanged: (value) => setState(() => _orientation = value),
          onIndicatorStyleChanged: (value) =>
              setState(() => _indicatorStyle = value),
          onAllowScrollWheelChanged: (value) =>
              setState(() => _allowScrollWheel = value),
          onAllowLongSwipesChanged: (value) =>
              setState(() => _allowLongSwipes = value),
          onShowNavigationButtonsChanged: (value) =>
              setState(() => _showNavigationButtons = value),
        ),
        AdwStatusPage(
          title: Text(l10n.carouselAnotherPage),
          child: Center(
            child: AdwButton.suggested(
              isPill: true,
              onPressed: () {
                final duration =
                    AdwCurves.resolve(context, AdwCurves.normalDuration);
                _carouselController.animateToPage(0, duration: duration);
              },
              child: Text(l10n.carouselReturnFirst),
            ),
          ),
        ),
      ],
    );

    final indicator = Padding(
      padding: const EdgeInsets.all(6.0),
      child: _buildIndicator(),
    );

    // Match native GtkSizeGroup symmetry: keep carousel centered while placing
    // the indicator at the bottom (horizontal) or right (vertical).
    const double indicatorThickness = 32.0;
    final isHorizontal = _orientation == Axis.horizontal;

    return Flex(
      direction: isHorizontal ? Axis.vertical : Axis.horizontal,
      children: [
        SizedBox(
          width: isHorizontal ? null : indicatorThickness,
          height: isHorizontal ? indicatorThickness : null,
        ),
        Expanded(child: carousel),
        SizedBox(
          width: isHorizontal ? null : indicatorThickness,
          height: isHorizontal ? indicatorThickness : null,
          child: Center(child: indicator),
        ),
      ],
    );
  }
}

class _CarouselSettingsPage extends StatelessWidget {
  final Axis orientation;
  final _CarouselIndicatorStyle indicatorStyle;
  final bool allowScrollWheel;
  final bool allowLongSwipes;
  final bool showNavigationButtons;
  final ValueChanged<Axis> onOrientationChanged;
  final ValueChanged<_CarouselIndicatorStyle> onIndicatorStyleChanged;
  final ValueChanged<bool> onAllowScrollWheelChanged;
  final ValueChanged<bool> onAllowLongSwipesChanged;
  final ValueChanged<bool> onShowNavigationButtonsChanged;

  const _CarouselSettingsPage({
    required this.orientation,
    required this.indicatorStyle,
    required this.allowScrollWheel,
    required this.allowLongSwipes,
    required this.showNavigationButtons,
    required this.onOrientationChanged,
    required this.onIndicatorStyleChanged,
    required this.onAllowScrollWheelChanged,
    required this.onAllowLongSwipesChanged,
    required this.onShowNavigationButtonsChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: AdwClamp(
          maximumSize: 400,
          child: AdwPreferencesGroup(
            children: [
              AdwComboRow<Axis>(
                title: Text(l10n.carouselOrientation),
                items: Axis.values,
                selectedItem: orientation,
                itemTitleBuilder: (axis) => axis == Axis.horizontal
                    ? l10n.carouselHorizontal
                    : l10n.carouselVertical,
                onSelected: onOrientationChanged,
              ),
              AdwComboRow<_CarouselIndicatorStyle>(
                title: Text(l10n.carouselPageIndicators),
                items: _CarouselIndicatorStyle.values,
                selectedItem: indicatorStyle,
                itemTitleBuilder: (style) =>
                    style == _CarouselIndicatorStyle.dots
                        ? l10n.carouselDots
                        : l10n.carouselLines,
                onSelected: onIndicatorStyleChanged,
              ),
              AdwSwitchRow(
                title: Text(l10n.carouselScrollWheel),
                value: allowScrollWheel,
                onChanged: onAllowScrollWheelChanged,
              ),
              AdwSwitchRow(
                title: Text(l10n.carouselLongSwipes),
                value: allowLongSwipes,
                onChanged: onAllowLongSwipesChanged,
              ),
              AdwSwitchRow(
                title: Text(l10n.carouselNavigationButtons),
                value: showNavigationButtons,
                onChanged: onShowNavigationButtonsChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
