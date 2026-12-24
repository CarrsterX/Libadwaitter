import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_media_player_config.dart';
import 'adw_media_player_controller.dart';
import 'adw_media_player_scope.dart';
import 'adw_media_track.dart';

/// Atomic seek slider with elapsed and total duration labels.
///
/// {@category Universal Views}
class AdwMediaSeekBar extends StatelessWidget {
  final AdwMediaPlayerController? controller;
  final AdwMediaPlayerConfig? config;
  final bool? showTimestamps;
  final bool compact;
  final bool? useWaveform;
  final double? waveformHeight;

  const AdwMediaSeekBar({
    super.key,
    this.controller,
    this.config,
    this.showTimestamps,
    this.compact = false,
    this.useWaveform,
    this.waveformHeight,
  });

  @override
  Widget build(BuildContext context) {
    final scope = AdwMediaPlayerScope.maybeOf(context);
    final effectiveController = controller ?? scope!.controller;
    final effectiveConfig =
        config ?? scope?.config ?? const AdwMediaPlayerConfig();
    final theme = AdwTheme.of(context);
    final effectiveWaveform =
        useWaveform ?? (!compact && effectiveConfig.useWaveformSeekBar);
    final effectiveShowTimestamps =
        showTimestamps ?? effectiveConfig.showTimestamps;
    final effectiveWaveformHeight =
        waveformHeight ?? effectiveConfig.waveformHeight;

    return ListenableBuilder(
      listenable: effectiveController,
      builder: (context, _) {
        final track = effectiveController.currentTrack;
        final duration = effectiveController.duration;
        final totalMs = duration.inMilliseconds;
        final value = effectiveController.progress;
        final displayPos = effectiveController.position;

        final captionStyle = theme.typography.caption.copyWith(
          color: theme.colors.windowForeground.withValues(alpha: 0.65),
          fontFeatures: const [FontFeature.tabularFigures()],
        );

        final Widget seekControl = effectiveWaveform
            ? AdwWaveform(
                samples: track?.waveformSamples,
                seed: track?.id.hashCode ?? 0,
                progress: value,
                height: effectiveWaveformHeight,
                onChanged: totalMs > 0
                    ? (v) {
                        effectiveController.seek(
                          Duration(milliseconds: (totalMs * v).round()),
                        );
                      }
                    : null,
              )
            : AdwSlider(
                value: value,
                onChanged: totalMs > 0
                    ? (v) {
                        effectiveController.seek(
                          Duration(milliseconds: (totalMs * v).round()),
                        );
                      }
                    : null,
              );

        if (!effectiveShowTimestamps) {
          return seekControl;
        }

        if (compact) {
          return Row(
            children: [
              Text(formatAdwDuration(displayPos), style: captionStyle),
              const SizedBox(width: 8),
              Expanded(child: seekControl),
              const SizedBox(width: 8),
              Text(formatAdwDuration(duration), style: captionStyle),
            ],
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            seekControl,
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(formatAdwDuration(displayPos), style: captionStyle),
                Text(formatAdwDuration(duration), style: captionStyle),
              ],
            ),
          ],
        );
      },
    );
  }
}
