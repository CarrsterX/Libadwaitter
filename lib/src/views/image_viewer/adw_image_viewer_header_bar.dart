import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_image_viewer_config.dart';
import 'adw_image_viewer_controller.dart';
import 'adw_image_viewer_scope.dart';

/// Atomic floating header bar for [AdwImageViewer].
///
/// {@category Universal Views}
class AdwImageViewerHeaderBar extends StatefulWidget {
  final AdwImageViewerController? controller;
  final AdwImageViewerConfig? config;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;
  final List<Widget> extraStartActions;
  final List<Widget> extraEndActions;

  const AdwImageViewerHeaderBar({
    super.key,
    this.controller,
    this.config,
    this.windowHandle,
    this.onClose,
    this.extraStartActions = const [],
    this.extraEndActions = const [],
  });

  @override
  State<AdwImageViewerHeaderBar> createState() =>
      _AdwImageViewerHeaderBarState();
}

class _AdwImageViewerHeaderBarState extends State<AdwImageViewerHeaderBar> {
  final GlobalKey _menuButtonKey = GlobalKey();

  void _showPrimaryMenu(
    AdwImageViewerController controller,
    AdwImageViewerConfig config,
  ) {
    final anchorContext = _menuButtonKey.currentContext;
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
          arrowSide: AdwPopoverArrowSide.top,
          child: SizedBox(
            width: 236,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (config.enablePortalOpen) ...[
                  AdwPopoverMenuItem(
                    label: config.labels.openImageLabel,
                    trailing: Text(
                      adwFormatShortcut('O'),
                      style: shortcutStyle,
                    ),
                    onTap: () {
                      handle.dismiss();
                      controller.openImagesFromPortal();
                    },
                  ),
                  const AdwPopoverDivider(),
                ],
                AdwPopoverMenuItem(
                  label: config.labels.rotateLeftLabel,
                  trailing: Text('Shift+R', style: shortcutStyle),
                  onTap: controller.isEmpty
                      ? null
                      : () {
                          handle.dismiss();
                          controller.rotateCounterClockwise();
                        },
                ),
                AdwPopoverMenuItem(
                  label: config.labels.rotateRightLabel,
                  trailing: Text('R', style: shortcutStyle),
                  onTap: controller.isEmpty
                      ? null
                      : () {
                          handle.dismiss();
                          controller.rotateClockwise();
                        },
                ),
                const AdwPopoverDivider(),
                AdwPopoverMenuItem(
                  label: config.labels.zoomInLabel,
                  trailing: Text('+', style: shortcutStyle),
                  onTap: controller.isEmpty
                      ? null
                      : () {
                          handle.dismiss();
                          controller.zoomIn();
                        },
                ),
                AdwPopoverMenuItem(
                  label: config.labels.zoomOutLabel,
                  trailing: Text('−', style: shortcutStyle),
                  onTap: controller.isEmpty
                      ? null
                      : () {
                          handle.dismiss();
                          controller.zoomOut();
                        },
                ),
                AdwPopoverMenuItem(
                  label: config.labels.resetZoomLabel,
                  trailing: Text('0', style: shortcutStyle),
                  onTap: controller.isEmpty
                      ? null
                      : () {
                          handle.dismiss();
                          controller.resetZoom();
                        },
                ),
                const AdwPopoverDivider(),
                AdwPopoverMenuItem(
                  label: config.labels.imagePropertiesLabel,
                  trailing: Text('I', style: shortcutStyle),
                  onTap: controller.isEmpty
                      ? null
                      : () {
                          handle.dismiss();
                          controller.toggleProperties();
                        },
                ),
                AdwPopoverMenuItem(
                  label: controller.isFullscreen
                      ? config.labels.exitFullscreenLabel
                      : config.labels.fullscreenLabel,
                  trailing: Text('F11', style: shortcutStyle),
                  onTap: () {
                    handle.dismiss();
                    controller.toggleFullscreen();
                  },
                ),
                if (config.extraMenuItems.isNotEmpty) ...[
                  const AdwPopoverDivider(),
                  ...config.extraMenuItems,
                ],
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
    final windowHandle = widget.windowHandle ?? scope?.windowHandle;
    final onClose = widget.onClose ?? scope?.onClose;
    final icons = config.icons;

    final hasNativeWindowControls = windowHandle?.isNativeWindow ?? false;
    final canClose = onClose != null ||
        windowHandle != null ||
        (Navigator.maybeOf(context)?.canPop() ?? false);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final current = controller.currentImage;
        final isVisible = controller.showControls ||
            controller.isEmpty ||
            controller.showProperties;

        return IgnorePointer(
          ignoring: !isVisible,
          child: AnimatedOpacity(
            opacity: isVisible ? 1.0 : 0.0,
            duration: AdwCurves.resolve(
              context,
              const Duration(milliseconds: 180),
            ),
            curve: Curves.easeOutCubic,
            child: AdwHeaderBar(
              showWindowControls:
                  config.showWindowControls && !controller.isFullscreen,
              start: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!hasNativeWindowControls && canClose)
                    AdwButton.flat(
                      onPressed: () {
                        if (onClose != null) {
                          onClose();
                        } else if (windowHandle != null) {
                          windowHandle.close();
                        } else {
                          Navigator.maybeOf(context)?.maybePop();
                        }
                      },
                      child: icons.resolveBack(context),
                    ),
                  AdwButton.flat(
                    onPressed: controller.toggleFullscreen,
                    child: controller.isFullscreen
                        ? icons.resolveUnfullscreen(context)
                        : icons.resolveFullscreen(context),
                  ),
                  ...widget.extraStartActions,
                ],
              ),
              titleWidget: AdwWindowTitle(
                title: current?.title ?? config.labels.defaultTitle,
              ),
              end: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...widget.extraEndActions,
                  if (!controller.isEmpty)
                    AdwButton.flat(
                      isChecked: controller.showProperties,
                      onPressed: controller.toggleProperties,
                      child: icons.resolveInfo(context),
                    ),
                  AdwButton.flat(
                    key: _menuButtonKey,
                    onPressed: () => _showPrimaryMenu(controller, config),
                    child: icons.resolveMenu(context),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
