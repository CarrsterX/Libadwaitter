import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

/// Showcase page for [AdwProgressBar] (indeterminate line loading, determinate
/// progress, and slim `.osd` edge-attached progress bars).
class ProgressBarPage extends StatefulWidget {
  const ProgressBarPage({super.key});

  @override
  State<ProgressBarPage> createState() => _ProgressBarPageState();
}

class _ProgressBarPageState extends State<ProgressBarPage> {
  double _progress = 0.6;
  bool _indeterminate = true;
  bool _osdLoading = true;
  bool _osdDeterminate = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);

    return AdwPreferencesPage(
      icon: const AdwIcon(AdwIcons.content_loading_symbolic),
      title: Text(l10n.pageProgressBar),
      description: Text(l10n.progressBarDesc),
      children: [
        AdwPreferencesGroup(
          title: Text(l10n.progressBarIndeterminateTitle),
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AdwProgressBar(value: _indeterminate ? null : _progress),
                  const SizedBox(height: 12),
                  Text(
                    _indeterminate
                        ? l10n.progressBarIndeterminateSubtitle
                        : '${(_progress * 100).round()}%',
                    style: theme.typography.caption.copyWith(
                      color: theme.colors.secondaryForeground,
                    ),
                  ),
                ],
              ),
            ),
            AdwSwitchRow(
              title: Text(l10n.progressBarIndeterminateMode),
              value: _indeterminate,
              onChanged: (v) => setState(() => _indeterminate = v),
            ),
          ],
        ),
        AdwPreferencesGroup(
          title: Text(l10n.progressBarDeterminateTitle),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: AdwProgressBar(value: _progress),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: AdwSlider(
                      value: _progress,
                      onChanged: (v) => setState(() => _progress = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '${(_progress * 100).round()}%',
                      textAlign: TextAlign.end,
                      style: theme.typography.caption,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        AdwPreferencesGroup(
          title: Text(l10n.progressBarOsdTitle),
          children: [
            AdwSwitchRow(
              title: Text(l10n.progressBarOsdToggle),
              value: _osdLoading,
              onChanged: (v) => setState(() => _osdLoading = v),
            ),
            AdwSwitchRow(
              title: Text(l10n.progressBarOsdDeterminate),
              value: _osdDeterminate,
              onChanged: (v) => setState(() => _osdDeterminate = v),
            ),
            SizedBox(
              height: 110,
              child: AdwWindowScope(
                controller: null,
                isMaximized: true,
                isActive: AdwWindowScope.maybeOf(context)?.isActive ?? true,
                child: AdwToolbarView(
                  topSafeArea: false,
                  bottomSafeArea: false,
                  loading: _osdLoading,
                  progress: _osdLoading && _osdDeterminate ? _progress : null,
                  topBar: AdwHeaderBar(
                    isFlat: false,
                    showWindowControls: false,
                    showBackButton: false,
                    title: Text(l10n.progressBarPreviewTitle),
                  ),
                  content: Center(
                    child: Text(
                      l10n.progressBarLoadingContent,
                      style: theme.typography.body.copyWith(
                        color: theme.colors.secondaryForeground,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
