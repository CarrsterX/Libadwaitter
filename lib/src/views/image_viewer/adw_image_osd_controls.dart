import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_image_viewer_config.dart';
import 'adw_image_viewer_controller.dart';
import 'adw_image_viewer_scope.dart';

/// Atomic floating OSD controls (bottom-left prev/next pill and bottom-right
/// zoom/dropdown pill) for [AdwImageViewer], matching GNOME Loupe.
///
/// {@category Universal Views}
class AdwImageOsdControls extends StatefulWidget {
  final AdwImageViewerController? controller;
  final AdwImageViewerConfig? config;

  const AdwImageOsdControls({
    super.key,
    this.controller,
    this.config,
  });

  @override
  State<AdwImageOsdControls> createState() => _AdwImageOsdControlsState();
}

class _AdwImageOsdControlsState extends State<AdwImageOsdControls> {
  final GlobalKey _zoomMenuKey = GlobalKey();

  void _showZoomMenu(AdwImageViewerController controller) {
    final anchorContext = _zoomMenuKey.currentContext;
    if (anchorContext == null) return;
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchorRect = box.localToGlobal(Offset.zero) & box.size;

    showAdwPopover(
      context: anchorContext,
      anchorRect: anchorRect,
      builder: (popoverContext, handle) {
        final theme = AdwTheme.of(popoverContext);
        final shortcutStyle = theme.typography.body.copyWith(
          color: theme.colors.secondaryForeground,
          fontSize: 13.0,
        );
        return AdwPopoverSurface(
          arrowSide: AdwPopoverArrowSide.bottom,
          child: SizedBox(
            width: 210,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12.0,
                    vertical: 6.0,
                  ),
                  child: Text(
                    ((widget.config ??
                                AdwImageViewerScope.maybeOf(context)?.config ??
                                const AdwImageViewerConfig())
                            .labels
                            .zoomPercentLabelBuilder ??
                        (percent) => 'Zoom: $percent%')(
                      controller.zoomPercent,
                    ),
                    style: theme.typography.caption.copyWith(
                      color: theme.colors.secondaryForeground,
                    ),
                  ),
                ),
                const AdwPopoverDivider(),
                AdwPopoverMenuItem(
                  label: (widget.config ??
                          AdwImageViewerScope.maybeOf(context)?.config ??
                          const AdwImageViewerConfig())
                      .labels
                      .bestFitLabel,
                  trailing: Text('0', style: shortcutStyle),
                  onTap: () {
                    handle.dismiss();
                    controller.resetZoom();
                  },
                ),
                AdwPopoverMenuItem(
                  label: '150%',
                  onTap: () {
                    handle.dismiss();
                    controller.setZoom(1.5);
                  },
                ),
                AdwPopoverMenuItem(
                  label: '200%',
                  onTap: () {
                    handle.dismiss();
                    controller.setZoom(2.0);
                  },
                ),
                const AdwPopoverDivider(),
                AdwPopoverMenuItem(
                  label: (widget.config ??
                          AdwImageViewerScope.maybeOf(context)?.config ??
                          const AdwImageViewerConfig())
                      .labels
                      .rotateLeftLabel,
                  trailing: Text('Shift+R', style: shortcutStyle),
                  onTap: () {
                    handle.dismiss();
                    controller.rotateCounterClockwise();
                  },
                ),
                AdwPopoverMenuItem(
                  label: (widget.config ??
                          AdwImageViewerScope.maybeOf(context)?.config ??
                          const AdwImageViewerConfig())
                      .labels
                      .rotateRightLabel,
                  trailing: Text('R', style: shortcutStyle),
                  onTap: () {
                    handle.dismiss();
                    controller.rotateClockwise();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = AdwImageViewerScope.maybeOf(context);
    final controller = widget.controller ?? scope!.controller;
    final config =
        widget.config ?? scope?.config ?? const AdwImageViewerConfig();
    final icons = config.icons;
    final isVisible = controller.showControls && !controller.isEmpty;
    final bottomInset = adwBottomSystemInset(context);

    return IgnorePointer(
      ignoring: !isVisible,
      child: AnimatedOpacity(
        opacity: isVisible ? 1.0 : 0.0,
        duration: AdwCurves.resolve(
          context,
          const Duration(milliseconds: 180),
        ),
        curve: Curves.easeOutCubic,
        child: Stack(
          children: [
            if (controller.images.length > 1)
              Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: 16.0,
                    bottom: 16.0 + bottomInset,
                  ),
                  child: AdwOsdSurface(
                    blurSigma: 12.0,
                    borderRadius: BorderRadius.circular(14.0),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4.0,
                      vertical: 4.0,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AdwButton.osd(
                          isFlat: true,
                          onPressed: controller.hasPrevious
                              ? controller.previousImage
                              : null,
                          child: icons.resolvePrevious(context),
                        ),
                        AdwButton.osd(
                          isFlat: true,
                          onPressed:
                              controller.hasNext ? controller.nextImage : null,
                          child: icons.resolveNext(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Align(
              alignment: Alignment.bottomRight,
              child: Padding(
                padding: EdgeInsets.only(
                  right: 16.0,
                  bottom: 16.0 + bottomInset,
                ),
                child: AdwOsdSurface(
                  blurSigma: 12.0,
                  borderRadius: BorderRadius.circular(14.0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4.0,
                    vertical: 4.0,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AdwButton.osd(
                        isFlat: true,
                        onPressed: controller.zoom <= config.minZoom
                            ? null
                            : controller.zoomOut,
                        child: icons.resolveZoomOut(context),
                      ),
                      AdwButton.osd(
                        isFlat: true,
                        onPressed: controller.zoom >= config.maxZoom
                            ? null
                            : controller.zoomIn,
                        child: icons.resolveZoomIn(context),
                      ),
                      AdwButton.osd(
                        isFlat: true,
                        isChecked: !controller.isFitToWindow,
                        onPressed: () {
                          if (controller.isFitToWindow) {
                            controller.setZoom(2.0);
                          } else {
                            controller.resetZoom();
                          }
                        },
                        child: icons.resolveZoomFit(context),
                      ),
                      AdwButton.osd(
                        key: _zoomMenuKey,
                        isFlat: true,
                        onPressed: () => _showZoomMenu(controller),
                        child: icons.resolveDropdown(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
