import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../adw_drag_drop.dart';
import 'adw_image_canvas.dart';
import 'adw_image_item.dart';
import 'adw_image_osd_controls.dart';
import 'adw_image_properties_panel.dart';
import 'adw_image_viewer_backend.dart';
import 'adw_image_viewer_config.dart';
import 'adw_image_viewer_controller.dart';
import 'adw_image_viewer_header_bar.dart';
import 'adw_image_viewer_scope.dart';

/// Universal ready-to-use GNOME Image Viewer (`Loupe`-style) built from atomic
/// widgets.
///
/// Composes [AdwImageViewerScope], [AdwOverlaySplitView] (for the collapsible
/// [AdwImagePropertiesPanel]), [AdwImageViewerHeaderBar], [AdwImageCanvas]
/// (backed by [AdwZoomView]), and [AdwImageOsdControls] wired to
/// [AdwImageViewerController] and [AdwImageViewerBackend].
///
/// **Use cases:** Photo galleries, media inspection screens, attachment
/// previews, or full-screen lightboxes with zoom, pan, rotation, and EXIF/file
/// properties.
///
/// ```dart
/// const AdwImageViewer()
/// ```
///
/// {@category Universal Views}
/// [AdwImagePropertiesPanel]), [AdwImageCanvas], [AdwImageViewerHeaderBar], and
/// [AdwImageOsdControls] wired to [AdwImageViewerController].
class AdwImageViewer extends StatefulWidget {
  final AdwImageViewerController? controller;
  final AdwImageViewerConfig config;
  final AdwImageViewerBackend? backend;
  final List<AdwImageItem> initialImages;
  final int initialIndex;
  final String? initialFilePath;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;
  final void Function(bool isFullscreen)? onFullscreenChanged;
  final Widget? headerBar;
  final Widget? osdControls;
  final Widget? propertiesPanel;
  final Widget Function(BuildContext context)? emptyStateBuilder;
  final Widget Function(
    BuildContext context,
    AdwImageItem item,
    Widget defaultImage,
  )? imageBuilder;
  final List<Widget> extraHeaderStartActions;
  final List<Widget> extraHeaderEndActions;

  /// Optional extra keyboard shortcuts merged into this view's
  /// [CallbackShortcuts] bindings (overrides matching defaults).
  final Map<ShortcutActivator, VoidCallback>? extraShortcuts;

  const AdwImageViewer({
    super.key,
    this.controller,
    this.config = const AdwImageViewerConfig(),
    this.backend,
    this.initialImages = const [],
    this.initialIndex = 0,
    this.initialFilePath,
    this.windowHandle,
    this.onClose,
    this.onFullscreenChanged,
    this.headerBar,
    this.osdControls,
    this.propertiesPanel,
    this.emptyStateBuilder,
    this.imageBuilder,
    this.extraHeaderStartActions = const [],
    this.extraHeaderEndActions = const [],
    this.extraShortcuts,
  });

  @override
  State<AdwImageViewer> createState() => _AdwImageViewerState();
}

class _AdwImageViewerState extends State<AdwImageViewer> {
  AdwImageViewerController? _ownedController;
  AdwWindowController? _windowController;

  AdwImageViewerController get _effectiveController =>
      widget.controller ?? _ownedController!;

  bool get _isMobilePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _ownedController = AdwImageViewerController(
        backend: widget.backend,
        config: widget.config,
        initialImages: widget.initialImages,
        initialIndex: widget.initialIndex,
      );
    }
    _wireController(_effectiveController);
    if (widget.initialFilePath != null && widget.initialFilePath!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _effectiveController.openImagePaths([widget.initialFilePath!]);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _attachWindowController(
      widget.windowHandle?.adwController ??
          AdwWindowScope.maybeOf(context)?.controller,
    );
  }

  void _attachWindowController(AdwWindowController? controller) {
    _windowController = controller;
    if (controller != null &&
        controller.isFullscreen != _effectiveController.isFullscreen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _effectiveController.setFullscreen(controller.isFullscreen);
      });
    }
  }

  void _wireController(AdwImageViewerController controller) {
    controller.updateConfig(widget.config);
    controller.onFullscreenChanged = (isFullscreen) {
      final wc = _windowController;
      if (wc != null && wc.isFullscreen != isFullscreen) {
        wc.setFullscreen(isFullscreen);
      }
      if (_isMobilePlatform) {
        SystemChrome.setEnabledSystemUIMode(
          isFullscreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
        );
      }
      widget.onFullscreenChanged?.call(isFullscreen);
    };
    controller.onToast = (message) {
      if (!mounted) return;
      AdwToastOverlay.maybeOf(context)?.addToast(
        AdwToast(title: Text(message)),
      );
    };
  }

  @override
  void didUpdateWidget(covariant AdwImageViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.windowHandle != widget.windowHandle) {
      _attachWindowController(
        widget.windowHandle?.adwController ??
            AdwWindowScope.maybeOf(context)?.controller,
      );
    }
    if (oldWidget.controller != widget.controller) {
      if (widget.controller == null && _ownedController == null) {
        _ownedController = AdwImageViewerController(
          backend: widget.backend,
          config: widget.config,
          initialImages: widget.initialImages,
          initialIndex: widget.initialIndex,
        );
      }
      _wireController(_effectiveController);
    } else if (oldWidget.config != widget.config ||
        oldWidget.onFullscreenChanged != widget.onFullscreenChanged) {
      _wireController(_effectiveController);
    }
  }

  @override
  void dispose() {
    if (_isMobilePlatform && _effectiveController.isFullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _ownedController?.dispose();
    super.dispose();
  }

  Map<ShortcutActivator, VoidCallback> _buildShortcuts(
    AdwImageViewerController controller,
  ) {
    return <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.arrowLeft):
          controller.previousImage,
      const SingleActivator(LogicalKeyboardKey.arrowRight):
          controller.nextImage,
      const SingleActivator(LogicalKeyboardKey.equal): controller.zoomIn,
      const SingleActivator(LogicalKeyboardKey.add): controller.zoomIn,
      const SingleActivator(LogicalKeyboardKey.minus): controller.zoomOut,
      const SingleActivator(LogicalKeyboardKey.numpadSubtract):
          controller.zoomOut,
      const SingleActivator(LogicalKeyboardKey.digit0): controller.resetZoom,
      const SingleActivator(LogicalKeyboardKey.keyR):
          controller.rotateClockwise,
      const SingleActivator(LogicalKeyboardKey.keyR, shift: true):
          controller.rotateCounterClockwise,
      const SingleActivator(LogicalKeyboardKey.keyI):
          controller.toggleProperties,
      const SingleActivator(LogicalKeyboardKey.f11):
          controller.toggleFullscreen,
      const SingleActivator(LogicalKeyboardKey.escape): () {
        if (controller.isFullscreen) {
          controller.setFullscreen(false);
        } else if (controller.showProperties) {
          controller.setShowProperties(false);
        }
      },
      if (widget.config.enablePortalOpen)
        const SingleActivator(LogicalKeyboardKey.keyO, control: true):
            controller.openImagesFromPortal,
    };
  }

  @override
  Widget build(BuildContext context) {
    final controller = _effectiveController;
    final config = widget.config;

    Widget viewer = ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final isMobile =
                constraints.maxWidth < config.propertiesCollapseBreakpoint;

            final imageStage = Stack(
              children: [
                Positioned.fill(
                  child: AdwImageCanvas(
                    emptyStateBuilder: widget.emptyStateBuilder,
                    imageBuilder: widget.imageBuilder,
                  ),
                ),
                if (config.showOsdControls)
                  Positioned.fill(
                    child: widget.osdControls ?? const AdwImageOsdControls(),
                  ),
              ],
            );

            final propertiesPanel =
                widget.propertiesPanel ?? const AdwImagePropertiesPanel();

            final body = AdwOverlaySplitView(
              sidebarPosition: AdwSplitViewPosition.end,
              collapsed: isMobile,
              collapsedMode: AdwSplitViewCollapsedMode.bottom,
              elevatedSidebar: config.elevatedPropertiesPanel,
              matchContentBackground: config.propertiesMatchContentBackground,
              autoHideOnCollapse: false,
              collapsedBottomHeightFraction:
                  config.propertiesBottomHeightFraction,
              showSidebar: controller.showProperties,
              onShowSidebarChanged: controller.setShowProperties,
              sidebarWidth: config.propertiesPanelWidth,
              sidebar: propertiesPanel,
              content: imageStage,
            );

            return AdwToolbarView(
              topBarStyle: AdwToolbarStyle.raised,
              bottomSafeArea: false,
              topBar: config.showHeaderBar
                  ? (widget.headerBar ??
                      AdwImageViewerHeaderBar(
                        extraStartActions: widget.extraHeaderStartActions,
                        extraEndActions: widget.extraHeaderEndActions,
                      ))
                  : null,
              content: body,
            );
          },
        );
      },
    );

    if (config.enableDragAndDrop) {
      viewer = AdwDropTarget(
        onDrop: (files, _) {
          if (files.isNotEmpty) {
            controller.openImagePaths(files);
          }
        },
        child: viewer,
      );
    }

    if (config.enableKeyboardShortcuts) {
      viewer = CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          ..._buildShortcuts(controller),
          ...?widget.extraShortcuts,
        },
        child: Focus(autofocus: true, child: viewer),
      );
    }

    if (AdwToastOverlay.maybeOf(context) == null) {
      viewer = AdwToastOverlay(child: viewer);
    }

    return AdwImageViewerScope(
      controller: controller,
      config: config,
      windowHandle: widget.windowHandle,
      onClose: widget.onClose,
      child: viewer,
    );
  }
}
