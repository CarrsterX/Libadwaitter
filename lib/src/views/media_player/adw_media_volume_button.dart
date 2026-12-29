import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_media_player_config.dart';
import 'adw_media_player_controller.dart';
import 'adw_media_player_scope.dart';

/// Compact volume button that opens a popover dialog with a mute toggle and
/// volume slider, matching GNOME Decibels.
///
/// {@category Universal Views}
class AdwMediaVolumeButton extends StatelessWidget {
  final AdwMediaPlayerController? controller;
  final AdwMediaPlayerConfig? config;
  final double? sliderWidth;
  final bool? openAbove;

  const AdwMediaVolumeButton({
    super.key,
    this.controller,
    this.config,
    this.sliderWidth,
    this.openAbove,
  });

  @override
  Widget build(BuildContext context) {
    final scope = AdwMediaPlayerScope.maybeOf(context);
    final effectiveController = controller ?? scope!.controller;
    final effectiveConfig =
        config ?? scope?.config ?? const AdwMediaPlayerConfig();
    final effectiveSliderWidth =
        sliderWidth ?? effectiveConfig.volumeSliderWidth;
    final effectiveOpenAbove = openAbove ?? effectiveConfig.volumePopoverAbove;

    return ListenableBuilder(
      listenable: effectiveController,
      builder: (context, _) {
        return Builder(
          builder: (buttonContext) => AdwButton.flat(
            padding: const EdgeInsets.all(8),
            onPressed: () {
              final box = buttonContext.findRenderObject() as RenderBox?;
              if (box == null) return;
              final anchorRect = box.localToGlobal(Offset.zero) & box.size;
              showAdwPopover(
                context: buttonContext,
                anchorRect: anchorRect,
                parentAnchor: effectiveOpenAbove
                    ? AdwPopoverAnchor.topRight
                    : AdwPopoverAnchor.bottomRight,
                childAnchor: effectiveOpenAbove
                    ? AdwPopoverAnchor.bottomRight
                    : AdwPopoverAnchor.topRight,
                offset: Offset(8, effectiveOpenAbove ? -6 : 6),
                builder: (popoverContext, handle) => AdwPopoverSurface(
                  arrowSide: effectiveOpenAbove
                      ? AdwPopoverArrowSide.bottom
                      : AdwPopoverArrowSide.top,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: ListenableBuilder(
                    listenable: effectiveController,
                    builder: (context, _) {
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AdwButton.flat(
                            padding: const EdgeInsets.all(6),
                            onPressed: effectiveController.toggleMute,
                            child: effectiveConfig.icons.resolveVolume(
                              context,
                              effectiveController.isMuted ||
                                  effectiveController.effectiveVolume <= 0.0,
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: effectiveSliderWidth,
                            child: AdwSlider(
                              value: effectiveController.effectiveVolume,
                              onChanged: effectiveController.setVolume,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              );
            },
            child: effectiveConfig.icons.resolveVolume(
              context,
              effectiveController.isMuted ||
                  effectiveController.effectiveVolume <= 0.0,
              size: 16,
            ),
          ),
        );
      },
    );
  }
}
