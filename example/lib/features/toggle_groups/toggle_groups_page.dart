import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

class ToggleGroupsPage extends StatefulWidget {
  const ToggleGroupsPage({super.key});

  @override
  State<ToggleGroupsPage> createState() => _ToggleGroupsPageState();
}

class _ToggleGroupsPageState extends State<ToggleGroupsPage> {
  String _timeFormat = '24';
  String _viewMode = 'grid';
  String _alignment = 'left';
  String _cameraMode = 'picture';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.toggleGroup, size: 128),
      title: Text(l10n.pageToggleGroups),
      description: Text(l10n.toggleGroupsDesc),
      maxWidth: 400.0,
      padding: const EdgeInsets.fromLTRB(0, 36, 0, 36),
      child: AdwPreferencesGroup(
        margin: const EdgeInsets.only(top: 10),
        children: [
            AdwActionRow(
              title: Text(l10n.toggleGroupWithLabels),
              suffix: AdwToggleGroup<String>(
                selectedValue: _timeFormat,
                onChanged: (val) => setState(() => _timeFormat = val),
                items: [
                  AdwToggleItem(
                    value: '24',
                    label: Text(l10n.toggleGroup24Hour),
                  ),
                  AdwToggleItem(
                    value: '12',
                    label: Text(l10n.toggleGroupAmPm),
                  ),
                ],
              ),
            ),
            AdwActionRow(
              title: const Text('Group with Icons'),
              suffix: AdwToggleGroup<String>(
                selectedValue: _viewMode,
                onChanged: (val) => setState(() => _viewMode = val),
                items: const [
                  AdwToggleItem(
                    value: 'grid',
                    icon: AdwViewGridIcon(size: 16),
                    tooltip: 'Grid View',
                  ),
                  AdwToggleItem(
                    value: 'list',
                    icon: Icon(AdwIcons.view_list_symbolic),
                    tooltip: 'List View',
                  ),
                  AdwToggleItem(
                    value: 'columns',
                    icon: AdwViewDualIcon(size: 16),
                    tooltip: 'Dual View',
                  ),
                ],
              ),
            ),
            AdwActionRow(
              title: const Text('Flat Group'),
              suffix: AdwToggleGroup<String>(
                style: AdwToggleGroupStyle.flat,
                selectedValue: _alignment,
                onChanged: (val) => setState(() => _alignment = val),
                items: const [
                  AdwToggleItem(
                    value: 'left',
                    icon: Icon(AdwIcons.format_justify_left_symbolic),
                    tooltip: 'Left Align',
                  ),
                  AdwToggleItem(
                    value: 'center',
                    icon: Icon(AdwIcons.format_justify_center_symbolic),
                    tooltip: 'Center Align',
                  ),
                  AdwToggleItem(
                    value: 'right',
                    icon: Icon(AdwIcons.format_justify_right_symbolic),
                    tooltip: 'Right Align',
                  ),
                  AdwToggleItem(
                    value: 'fill',
                    icon: Icon(AdwIcons.format_justify_fill_symbolic),
                    tooltip: 'Justify',
                  ),
                ],
              ),
            ),
            AdwActionRow(
              title: const Text('Round Group'),
              suffix: AdwToggleGroup<String>(
                style: AdwToggleGroupStyle.round,
                selectedValue: _cameraMode,
                onChanged: (val) => setState(() => _cameraMode = val),
                items: const [
                  AdwToggleItem(
                    value: 'picture',
                    icon: Icon(AdwIcons.camera_photo_symbolic),
                    tooltip: 'Picture Mode',
                  ),
                  AdwToggleItem(
                    value: 'recording',
                    icon: Icon(AdwIcons.camera_video_symbolic),
                    tooltip: 'Recording Mode',
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
