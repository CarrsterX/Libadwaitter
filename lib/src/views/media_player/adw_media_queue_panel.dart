import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_media_artwork.dart';
import 'adw_media_player_config.dart';
import 'adw_media_player_controller.dart';
import 'adw_media_player_scope.dart';
import 'adw_media_track.dart';

/// Atomic playback queue panel listing all tracks in [AdwMediaPlayerController].
///
/// {@category Universal Views}
class AdwMediaQueuePanel extends StatefulWidget {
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
  State<AdwMediaQueuePanel> createState() => _AdwMediaQueuePanelState();
}

class _AdwMediaQueuePanelState extends State<AdwMediaQueuePanel> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AdwMediaPlayerScope.maybeOf(context);
    final effectiveController = widget.controller ?? scope!.controller;
    final effectiveConfig =
        widget.config ?? scope?.config ?? const AdwMediaPlayerConfig();
    final theme = AdwTheme.of(context);
    final effectiveTitle = widget.title ?? effectiveConfig.labels.queueTitle;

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

        final listContent = AdwScrollbar(
          axisDirection: AxisDirection.down,
          controller: _scrollController,
          child: SingleChildScrollView(
            controller: _scrollController,
            padding: const EdgeInsets.all(12),
            child: AdwPreferencesGroup(
              title: widget.showCloseButton ? null : Text(effectiveTitle),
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
          ),
        );

        if (!widget.showCloseButton) {
          return listContent;
        }

        return AdwToolbarView(
          topSafeArea: false,
          bottomSafeArea: false,
          topBar: AdwHeaderBar(
            isFlat: true,
            showWindowControls: false,
            title: Text(effectiveTitle),
            end: AdwButton.flat(
              padding: const EdgeInsets.all(6),
              onPressed: () => effectiveController.setShowQueue(false),
              child: effectiveConfig.icons.resolveClose(context),
            ),
          ),
          content: listContent,
        );
      },
    );
  }
}
