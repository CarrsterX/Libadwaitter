import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

class BannerPage extends StatefulWidget {
  const BannerPage({super.key});

  @override
  State<BannerPage> createState() => _BannerPageState();
}

class _BannerPageState extends State<BannerPage> {
  bool _showBanner = true;
  bool _showButton = true;
  bool _suggestedStyle = false;
  late final TextEditingController _titleController;
  late final TextEditingController _buttonController;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _buttonController = TextEditingController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final l10n = AppLocalizations.of(context)!;
      _titleController.text = l10n.bannerDefaultTitle;
      _buttonController.text = l10n.bannerDefaultButton;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _buttonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        AdwBanner(
          revealed: _showBanner,
          useSuggestedStyle: _suggestedStyle,
          title: Text(_titleController.text),
          buttonLabel: _showButton && _buttonController.text.isNotEmpty
              ? _buttonController.text
              : null,
          onButtonPressed: () {
            AdwToastOverlay.of(context).addToast(
              AdwToast(title: Text(l10n.bannerButtonActivated)),
            );
          },
        ),
        Expanded(
          child: AdwStatusPage(
            icon: const DemoWidgetIcon(DemoIconType.banner, size: 128),
            title: Text(l10n.pageBanner),
            description: Text(l10n.bannerDesc),
            child: AdwClamp(
              maximumSize: 400,
              child: AdwPreferencesGroup(
                children: [
                  AdwSwitchRow(
                    title: Text(l10n.bannerShow),
                    value: _showBanner,
                    onChanged: (value) => setState(() => _showBanner = value),
                  ),
                  AdwEntryRow(
                    title: Text(l10n.bannerTitle),
                    controller: _titleController,
                    editIcon: const AdwIcon(AdwIcons.document_edit_symbolic,
                        size: 16),
                    onChanged: (_) => setState(() {}),
                  ),
                  AdwEntryRow(
                    title: Text(l10n.bannerButton),
                    controller: _buttonController,
                    editIcon: const AdwIcon(AdwIcons.document_edit_symbolic,
                        size: 16),
                    onChanged: (_) => setState(() {}),
                    suffix: AdwSwitch(
                      value: _showButton,
                      onChanged: (value) => setState(() => _showButton = value),
                    ),
                  ),
                  AdwSwitchRow(
                    title: Text(l10n.bannerSuggestedStyle),
                    value: _suggestedStyle,
                    onChanged: (value) =>
                        setState(() => _suggestedStyle = value),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
