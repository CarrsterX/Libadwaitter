import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_image_viewer_scope.dart';

/// Atomic floating header bar for [AdwImageViewer].
class AdwImageViewerHeaderBar extends StatefulWidget {
  final List<Widget> extraStartActions;
  final List<Widget> extraEndActions;

  const AdwImageViewerHeaderBar({
    super.key,
    this.extraStartActions = const [],
    this.extraEndActions = const [],
  });

  @override
  State<AdwImageViewerHeaderBar> createState() =>
      _AdwImageViewerHeaderBarState();
}

class _AdwImageViewerHeaderBarState extends State<AdwImageViewerHeaderBar> {
  final GlobalKey _menuButtonKey = GlobalKey();

  void _showPrimaryMenu(AdwImageViewerScope scope) {
    final anchorContext = _menuButtonKey.currentContext;
    if (anchorContext == null) return;
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchorRect = box.localToGlobal(Offset.zero) & box.size;
    final controller = scope.controller;
    final config = scope.config;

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
                    label: 'Open Image…',
                    trailing: Text('Ctrl+O', style: shortcutStyle),
                    onTap: () {
                      handle.dismiss();
                      controller.openImagesFromPortal();
                    },
                  ),
                  Container(height: 1, color: theme.colors.borderColor),
                ],
                AdwPopoverMenuItem(
                  label: 'Rotate Left',
                  trailing: Text('Shift+R', style: shortcutStyle),
                  onTap: controller.isEmpty
                      ? null
                      : () {
                          handle.dismiss();
                          controller.rotateCounterClockwise();
                        },
                ),
                AdwPopoverMenuItem(
                  label: 'Rotate Right',
                  trailing: Text('R', style: shortcutStyle),
                  onTap: controller.isEmpty
                      ? null
                      : () {
                          handle.dismiss();
                          controller.rotateClockwise();
                        },
                ),
                Container(height: 1, color: theme.colors.borderColor),
                AdwPopoverMenuItem(
                  label: 'Zoom In',
                  trailing: Text('+', style: shortcutStyle),
                  onTap: controller.isEmpty
                      ? null
                      : () {
                          handle.dismiss();
                          controller.zoomIn();
                        },
                ),
                AdwPopoverMenuItem(
                  label: 'Zoom Out',
                  trailing: Text('−', style: shortcutStyle),
                  onTap: controller.isEmpty
                      ? null
                      : () {
                          handle.dismiss();
                          controller.zoomOut();
                        },
                ),
                AdwPopoverMenuItem(
                  label: 'Reset Zoom',
                  trailing: Text('0', style: shortcutStyle),
                  onTap: controller.isEmpty
                      ? null
                      : () {
                          handle.dismiss();
                          controller.resetZoom();
                        },
                ),
                Container(height: 1, color: theme.colors.borderColor),
                AdwPopoverMenuItem(
                  label: 'Image Properties',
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
                      ? 'Exit Fullscreen'
                      : 'Fullscreen',
                  trailing: Text('F11', style: shortcutStyle),
                  onTap: () {
                    handle.dismiss();
                    controller.toggleFullscreen();
                  },
                ),
                if (config.extraMenuItems.isNotEmpty) ...[
                  Container(height: 1, color: theme.colors.borderColor),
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
    final scope = AdwImageViewerScope.of(context);
    final controller = scope.controller;
    final config = scope.config;
    final icons = config.icons;
    final current = controller.currentImage;
    final isVisible =
        controller.showControls ||
        controller.isEmpty ||
        controller.showProperties;

    final hasNativeWindowControls =
        scope.windowHandle?.isNativeWindow ?? false;
    final canClose =
        scope.onClose != null ||
        scope.windowHandle != null ||
        (Navigator.maybeOf(context)?.canPop() ?? false);

    return IgnorePointer(
      ignoring: !isVisible,
      child: AnimatedOpacity(
        opacity: isVisible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 180),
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
                    if (scope.onClose != null) {
                      scope.onClose!();
                    } else if (scope.windowHandle != null) {
                      scope.windowHandle!.close();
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
            title: current?.title ?? 'Image Viewer',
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
                onPressed: () => _showPrimaryMenu(scope),
                child: icons.resolveMenu(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
