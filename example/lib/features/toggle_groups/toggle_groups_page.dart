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
              title: Text(l10n.toggleGroupWithIcons),
              suffix: AdwToggleGroup<String>(
                selectedValue: _viewMode,
                onChanged: (val) => setState(() => _viewMode = val),
                items: [
                  AdwToggleItem(
                    value: 'grid',
                    icon: const AdwViewGridIcon(size: 16),
                    tooltip: l10n.toggleGroupGridView,
                  ),
                  AdwToggleItem(
                    value: 'list',
                    icon: const AdwIcon(AdwIcons.view_list_symbolic),
                    tooltip: l10n.toggleGroupListView,
                  ),
                  AdwToggleItem(
                    value: 'columns',
                    icon: const AdwViewDualIcon(size: 16),
                    tooltip: l10n.toggleGroupDualView,
                  ),
                ],
              ),
            ),
            AdwActionRow(
              title: Text(l10n.toggleGroupFlat),
              suffix: AdwToggleGroup<String>(
                style: AdwToggleGroupStyle.flat,
                selectedValue: _alignment,
                onChanged: (val) => setState(() => _alignment = val),
                items: [
                  AdwToggleItem(
                    value: 'left',
                    icon: const AdwIcon(AdwIcons.format_justify_left_symbolic),
                    tooltip: l10n.toggleGroupLeftAlign,
                  ),
                  AdwToggleItem(
                    value: 'center',
                    icon: const AdwIcon(AdwIcons.format_justify_center_symbolic),
                    tooltip: l10n.toggleGroupCenterAlign,
                  ),
                  AdwToggleItem(
                    value: 'right',
                    icon: const AdwIcon(AdwIcons.format_justify_right_symbolic),
                    tooltip: l10n.toggleGroupRightAlign,
                  ),
                  AdwToggleItem(
                    value: 'fill',
                    icon: const AdwIcon(AdwIcons.format_justify_fill_symbolic),
                    tooltip: l10n.toggleGroupJustify,
                  ),
                ],
              ),
            ),
            AdwActionRow(
              title: Text(l10n.toggleGroupRound),
              suffix: AdwToggleGroup<String>(
                style: AdwToggleGroupStyle.round,
                selectedValue: _cameraMode,
                onChanged: (val) => setState(() => _cameraMode = val),
                items: [
                  AdwToggleItem(
                    value: 'picture',
                    icon: const AdwIcon(AdwIcons.camera_photo_symbolic),
                    tooltip: l10n.toggleGroupPictureMode,
                  ),
                  AdwToggleItem(
                    value: 'recording',
                    icon: const AdwIcon(AdwIcons.camera_video_symbolic),
                    tooltip: l10n.toggleGroupRecordingMode,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
