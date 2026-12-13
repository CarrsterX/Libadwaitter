import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_media_artwork.dart';
import 'adw_media_player_config.dart';
import 'adw_media_player_controller.dart';
import 'adw_media_player_scope.dart';
import 'adw_media_track.dart';

/// Atomic playback queue panel listing all tracks in [AdwMediaPlayerController].
class AdwMediaQueuePanel extends StatelessWidget {
  final AdwMediaPlayerController? controller;
  final AdwMediaPlayerConfig? config;
  final String? title;
  final bool showCloseButton;

  const AdwMediaQueuePanel({
    super.key,
    this.controller,
    this.config,
    this.title,
    this.showCloseButton = false,
  });

  @override
  Widget build(BuildContext context) {
    final scope = AdwMediaPlayerScope.maybeOf(context);
    final effectiveController = controller ?? scope!.controller;
    final effectiveConfig =
        config ?? scope?.config ?? const AdwMediaPlayerConfig();
    final theme = AdwTheme.of(context);
    final effectiveTitle = title ?? effectiveConfig.labels.queueTitle;

    return ListenableBuilder(
      listenable: effectiveController,
      builder: (context, _) {
        final tracks = effectiveController.tracks;
        if (tracks.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                effectiveConfig.labels.queueEmpty,
                style: theme.typography.body.copyWith(
                  color: theme.colors.windowForeground.withValues(alpha: 0.6),
                ),
              ),
            ),
          );
        }

        final listContent = SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: AdwPreferencesGroup(
            title: showCloseButton ? null : Text(effectiveTitle),
            children: [
              for (var i = 0; i < tracks.length; i++)
                AdwActionRow(
                  leading: AdwMediaArtwork(
                    track: tracks[i],
                    size: 36,
                    borderRadius: 6,
                    icons: effectiveConfig.icons,
                  ),
                  title: Text(
                    tracks[i].title,
                    style: i == effectiveController.currentIndex
                        ? theme.typography.body.copyWith(
                            fontWeight: FontWeight.w600,
                            color: theme.colors.accentColor,
                          )
                        : null,
                  ),
                  subtitle: tracks[i].artist != null
                      ? Text(tracks[i].artist!)
                      : null,
                  trailing: Text(
                    formatAdwDuration(tracks[i].duration),
                    style: theme.typography.caption.copyWith(
                      color: theme.colors.windowForeground.withValues(
                        alpha: 0.65,
                      ),
                    ),
                  ),
                  onPressed: () => effectiveController.selectTrack(i),
                ),
            ],
          ),
        );

        if (!showCloseButton) {
          return listContent;
        }

        return Column(
          children: [
            SizedBox(
              height: 46,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(effectiveTitle, style: theme.typography.title4),
                    ),
                    AdwButton.flat(
                      padding: const EdgeInsets.all(6),
                      onPressed: () => effectiveController.setShowQueue(false),
                      child: effectiveConfig.icons.resolveClose(context),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: listContent),
          ],
        );
      },
    );
  }
}
