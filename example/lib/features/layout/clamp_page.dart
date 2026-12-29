import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

class ClampPage extends StatefulWidget {
  const ClampPage({super.key});

  @override
  State<ClampPage> createState() => _ClampPageState();
}

class _ClampPageState extends State<ClampPage> {
  double _maximumSize = 400.0;
  double _tighteningThreshold = 300.0;
  AdwLengthUnit _unit = AdwLengthUnit.sp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.clamp, size: 128),
      title: Text(l10n.pageClamp),
      description: Text(l10n.clampDesc),
      maxWidth: 400.0,
      padding: const EdgeInsets.symmetric(vertical: 36.0, horizontal: 12.0),
      clampChild: false,
      child: AdwClamp(
        maximumSize: _maximumSize,
        tighteningThreshold: _tighteningThreshold,
        minimumSize: 280.0,
        unit: _unit,
        minimumMargin: 0.0,
        child: AdwPreferencesGroup(
          children: [
            AdwSpinRow(
              title: Text(l10n.clampMaxWidth),
              value: _maximumSize,
              min: 0.0,
              max: 10000.0,
              step: 10.0,
              onChanged: (value) => setState(() => _maximumSize = value),
            ),
            AdwSpinRow(
              title: Text(l10n.clampTighteningThreshold),
              value: _tighteningThreshold,
              min: 0.0,
              max: 10000.0,
              step: 10.0,
              onChanged: (value) =>
                  setState(() => _tighteningThreshold = value),
            ),
            AdwComboRow<AdwLengthUnit>(
              title: Text(l10n.clampUnit),
              items: const [
                AdwLengthUnit.px,
                AdwLengthUnit.pt,
                AdwLengthUnit.sp,
              ],
              selectedItem: _unit,
              itemTitleBuilder: (unit) => unit.name,
              onSelected: (unit) => setState(() => _unit = unit),
            ),
          ],
        ),
      ),
    );
  }
}
