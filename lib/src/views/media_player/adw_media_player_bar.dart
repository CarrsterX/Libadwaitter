import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_media_artwork.dart';
import 'adw_media_player_config.dart';
import 'adw_media_player_controller.dart';
import 'adw_media_player_scope.dart';
import 'adw_media_seek_bar.dart';
import 'adw_media_transport_controls.dart';
import 'adw_media_volume_button.dart';

/// Compact bottom playback bar (GNOME Music / Amberol style) that works both
/// inside an [AdwMediaPlayerScope] or standalone with an explicit [controller].
///
/// {@category Universal Views}
class AdwMediaPlayerBar extends StatelessWidget {
  final AdwMediaPlayerController? controller;
  final AdwMediaPlayerConfig? config;
  final VoidCallback? onTapTrack;
  final bool embeddedInBottomSheet;

  const AdwMediaPlayerBar({
    super.key,
    this.controller,
    this.config,
    this.onTapTrack,
    this.embeddedInBottomSheet = false,
  });

  @override
  Widget build(BuildContext context) {
    final scope = AdwMediaPlayerScope.maybeOf(context);
    final effectiveController = controller ?? scope!.controller;
    final effectiveConfig =
        config ?? scope?.config ?? const AdwMediaPlayerConfig();
    final theme = AdwTheme.of(context);

    return ListenableBuilder(
      listenable: effectiveController,
      builder: (context, _) {
        final track = effectiveController.currentTrack;

        final barContent = LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow =
                constraints.maxWidth < effectiveConfig.compactBarBreakpoint;

            final trackInfo = GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTapTrack,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AdwMediaArtwork(
                    track: track,
                    size: 40,
                    borderRadius: 8,
                    icons: effectiveConfig.icons,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track?.title ?? effectiveConfig.labels.noTrackPlaying,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.typography.body.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (track?.artist != null)
                          Text(
                            track!.artist!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.typography.caption.copyWith(
                              color: theme.colors.windowForeground
                                  .withValues(alpha: 0.65),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );

            if (isNarrow) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 2,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FractionallySizedBox(
                        widthFactor: effectiveController.progress,
                        child: ColoredBox(
                          color: theme.colors.accentColor,
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(child: trackInfo),
                        const SizedBox(width: 8),
                        AdwMediaTransportControls(
                          controller: effectiveController,
                          config: effectiveConfig,
                          compact: true,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  SizedBox(width: 220, child: trackInfo),
                  const SizedBox(width: 12),
                  AdwMediaTransportControls(
                    controller: effectiveController,
                    config: effectiveConfig,
                    compact: true,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: AdwMediaSeekBar(
                      controller: effectiveController,
                      config: effectiveConfig,
                      compact: true,
                    ),
                  ),
                  if (effectiveConfig.showVolumeControl) ...[
                    const SizedBox(width: 8),
                    AdwMediaVolumeButton(
                      controller: effectiveController,
                      config: effectiveConfig,
                    ),
                  ],
                  if (effectiveConfig.showQueueButton &&
                      !embeddedInBottomSheet) ...[
                    const SizedBox(width: 4),
                    AdwButton.flat(
                      isChecked: effectiveController.showQueue,
                      padding: const EdgeInsets.all(6),
                      onPressed: effectiveController.toggleQueue,
                      child: effectiveConfig.icons.resolveQueue(
                        context,
                        size: 16,
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );

        if (embeddedInBottomSheet) {
          return barContent;
        }

        return Container(
          decoration: BoxDecoration(
            color: theme.colors.headerBarBackground,
            border: Border(
              top: BorderSide(color: theme.colors.borderColor),
            ),
          ),
          child: barContent,
        );
      },
    );
  }
}
