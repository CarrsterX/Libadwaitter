import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import '../../adw_media_session.dart';
import 'adw_media_player_config.dart';
import 'adw_media_player_controller.dart';
import 'adw_media_player_scope.dart';

/// Atomic transport controls (shuffle, previous, play/pause, next, repeat).
///
/// {@category Universal Views}
class AdwMediaTransportControls extends StatelessWidget {
  final AdwMediaPlayerController? controller;
  final AdwMediaPlayerConfig? config;
  final bool compact;

  const AdwMediaTransportControls({
    super.key,
    this.controller,
    this.config,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final scope = AdwMediaPlayerScope.maybeOf(context);
    final effectiveController = controller ?? scope!.controller;
    final effectiveConfig =
        config ?? scope?.config ?? const AdwMediaPlayerConfig();
    final icons = effectiveConfig.icons;
    final theme = AdwTheme.of(context);
    final mutedColor = theme.colors.windowForeground.withValues(alpha: 0.65);

    return ListenableBuilder(
      listenable: effectiveController,
      builder: (context, _) {
        final playPauseSize = compact ? 16.0 : 20.0;
        final secondarySize = compact ? 15.0 : 18.0;
        final gap = compact ? 4.0 : 12.0;

        return Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (effectiveConfig.showShuffleButton && !compact) ...[
              AdwButton.flat(
                borderRadius: BorderRadius.circular(999),
                padding: const EdgeInsets.all(10),
                onPressed: effectiveController.toggleShuffle,
                child: IconTheme.merge(
                  data: IconThemeData(
                    color: effectiveController.shuffle
                        ? theme.colors.accentColor
                        : mutedColor,
                  ),
                  child: icons.resolveShuffle(context, size: secondarySize),
                ),
              ),
              SizedBox(width: gap),
            ],
            AdwButton.flat(
              borderRadius: BorderRadius.circular(999),
              padding: EdgeInsets.all(compact ? 8 : 10),
              onPressed: effectiveController.isEmpty
                  ? null
                  : effectiveController.previous,
              child: icons.resolvePrevious(context, size: secondarySize),
            ),
            SizedBox(width: compact ? 6 : 16),
            AdwButton.suggested(
              borderRadius: BorderRadius.circular(999),
              padding: EdgeInsets.all(compact ? 10 : 14),
              onPressed: effectiveController.isEmpty
                  ? null
                  : effectiveController.togglePlayPause,
              child: effectiveController.isPlaying
                  ? icons.resolvePause(context, size: playPauseSize)
                  : icons.resolvePlay(context, size: playPauseSize),
            ),
            SizedBox(width: compact ? 6 : 16),
            AdwButton.flat(
              borderRadius: BorderRadius.circular(999),
              padding: EdgeInsets.all(compact ? 8 : 10),
              onPressed:
                  effectiveController.isEmpty ? null : effectiveController.next,
              child: icons.resolveNext(context, size: secondarySize),
            ),
            if (effectiveConfig.showRepeatButton && !compact) ...[
              SizedBox(width: gap),
              AdwButton.flat(
                borderRadius: BorderRadius.circular(999),
                padding: const EdgeInsets.all(10),
                onPressed: effectiveController.cycleLoopMode,
                child: IconTheme.merge(
                  data: IconThemeData(
                    color: effectiveController.loopMode != AdwLoopMode.none
                        ? theme.colors.accentColor
                        : mutedColor,
                  ),
                  child: icons.resolveRepeat(
                    context,
                    effectiveController.loopMode,
                    size: secondarySize,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
