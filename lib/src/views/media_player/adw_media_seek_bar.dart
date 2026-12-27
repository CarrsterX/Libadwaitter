import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_media_player_config.dart';
import 'adw_media_player_controller.dart';
import 'adw_media_player_scope.dart';
import 'adw_media_track.dart';

/// Atomic seek slider with elapsed and total duration labels.
///
/// {@category Universal Views}
class AdwMediaSeekBar extends StatefulWidget {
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
  State<AdwMediaSeekBar> createState() => _AdwMediaSeekBarState();
}

class _AdwMediaSeekBarState extends State<AdwMediaSeekBar> {
  bool _isPointerDown = false;
  double? _scrubValue;
  String? _scrubTrackId;

  @override
  Widget build(BuildContext context) {
    final scope = AdwMediaPlayerScope.maybeOf(context);
    final effectiveController = widget.controller ?? scope!.controller;
    final effectiveConfig =
        widget.config ?? scope?.config ?? const AdwMediaPlayerConfig();
    final theme = AdwTheme.of(context);
    final effectiveWaveform = widget.useWaveform ??
        (!widget.compact && effectiveConfig.useWaveformSeekBar);
    final effectiveShowTimestamps =
        widget.showTimestamps ?? effectiveConfig.showTimestamps;
    final effectiveWaveformHeight =
        widget.waveformHeight ?? effectiveConfig.waveformHeight;

    return ListenableBuilder(
      listenable: effectiveController,
      builder: (context, _) {
        final track = effectiveController.currentTrack;
        if (_scrubTrackId != null && _scrubTrackId != track?.id) {
          _scrubValue = null;
          _scrubTrackId = null;
          _isPointerDown = false;
        }
        final duration = effectiveController.duration;
        final totalMs = duration.inMilliseconds;
        final value = _scrubValue ?? effectiveController.progress;
        final displayPos = _scrubValue != null && totalMs > 0
            ? Duration(milliseconds: (totalMs * _scrubValue!).round())
            : effectiveController.position;

        void handleChanged(double v) {
          if (totalMs <= 0) return;
          final clamped = v.clamp(0.0, 1.0);
          if (_isPointerDown) {
            setState(() {
              _scrubTrackId = track?.id;
              _scrubValue = clamped;
            });
          } else {
            effectiveController.seek(
              Duration(milliseconds: (totalMs * clamped).round()),
            );
          }
        }

        final captionStyle = theme.typography.caption.copyWith(
          color: theme.colors.windowForeground.withValues(alpha: 0.65),
          fontFeatures: const [FontFeature.tabularFigures()],
        );

        final Widget rawControl = effectiveWaveform
            ? AdwWaveform(
                samples: track?.waveformSamples,
                seed: track?.id.hashCode ?? 0,
                progress: value,
                height: effectiveWaveformHeight,
                onChanged: totalMs > 0 ? handleChanged : null,
              )
            : AdwSlider(
                value: value,
                onChanged: totalMs > 0 ? handleChanged : null,
              );

        final Widget seekControl = Listener(
          onPointerDown: totalMs > 0
              ? (_) {
                  _isPointerDown = true;
                  _scrubTrackId = track?.id;
                }
              : null,
          onPointerUp: (_) {
            final pending = _scrubValue;
            _isPointerDown = false;
            _scrubTrackId = null;
            if (pending != null) {
              setState(() => _scrubValue = null);
              if (totalMs > 0) {
                effectiveController.seek(
                  Duration(milliseconds: (totalMs * pending).round()),
                );
              }
            }
          },
          onPointerCancel: (_) {
            _isPointerDown = false;
            _scrubTrackId = null;
            if (_scrubValue != null) {
              setState(() => _scrubValue = null);
            }
          },
          child: rawControl,
        );

        if (!effectiveShowTimestamps) {
          return seekControl;
        }

        if (widget.compact) {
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
