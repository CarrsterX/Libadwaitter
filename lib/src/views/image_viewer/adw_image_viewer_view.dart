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

/// Configurable keyboard shortcuts for [AdwImageViewer].
///
/// Each field defaults to [adwDefaultShortcut], which uses the platform-aware
/// GNOME Image Viewer default (`Cmd` on macOS, `Ctrl` elsewhere). Pass a custom
/// [ShortcutActivator] to replace a binding, or `null` to disable it.
class AdwImageViewerShortcuts {
  final ShortcutActivator? previousImage;
  final ShortcutActivator? nextImage;
  final ShortcutActivator? rotateClockwise;
  final ShortcutActivator? rotateCounterClockwise;
  final ShortcutActivator? toggleProperties;
  final ShortcutActivator? toggleFullscreen;
  final ShortcutActivator? escape;
  final ShortcutActivator? open;
  final ShortcutActivator? zoomIn;
  final ShortcutActivator? zoomOut;
  final ShortcutActivator? resetZoom;

  const AdwImageViewerShortcuts({
    this.previousImage = adwDefaultShortcut,
    this.nextImage = adwDefaultShortcut,
    this.rotateClockwise = adwDefaultShortcut,
    this.rotateCounterClockwise = adwDefaultShortcut,
    this.toggleProperties = adwDefaultShortcut,
    this.toggleFullscreen = adwDefaultShortcut,
    this.escape = adwDefaultShortcut,
    this.open = adwDefaultShortcut,
    this.zoomIn = adwDefaultShortcut,
    this.zoomOut = adwDefaultShortcut,
    this.resetZoom = adwDefaultShortcut,
  });
}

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

  /// Configurable keyboard shortcuts for built-in image viewer actions.
  final AdwImageViewerShortcuts shortcuts;

  /// Optional extra keyboard shortcuts merged into this view's
  /// [AdwShortcutScope] bindings (overrides matching defaults).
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
    this.shortcuts = const AdwImageViewerShortcuts(),
    this.extraShortcuts,
  });

  @override
  State<AdwImageViewer> createState() => _AdwImageViewerState();
}

class _AdwImageViewerState extends State<AdwImageViewer> {
  AdwImageViewerController? _ownedController;
  AdwWindowController? _windowController;
  AdwImageViewerController? _wiredController;
  void Function(bool isFullscreen)? _wiredFullscreenCallback;
  void Function(String message)? _wiredToastCallback;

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

  void _onWindowStateChanged() {
    if (!mounted) return;
    final wc = _windowController;
    if (wc != null && wc.isFullscreen != _effectiveController.isFullscreen) {
      _effectiveController.setFullscreen(wc.isFullscreen);
    }
  }

  void _attachWindowController(AdwWindowController? controller) {
    if (identical(_windowController, controller)) return;
    _windowController?.windowStateListenable
        ?.removeListener(_onWindowStateChanged);
    _windowController = controller;
    controller?.windowStateListenable?.addListener(_onWindowStateChanged);
    if (controller != null &&
        controller.isFullscreen != _effectiveController.isFullscreen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _effectiveController.setFullscreen(controller.isFullscreen);
      });
    }
  }

  void _unwireController(AdwImageViewerController? controller) {
    if (controller == null) return;
    if (identical(controller.onFullscreenChanged, _wiredFullscreenCallback)) {
      controller.onFullscreenChanged = null;
    }
    if (identical(controller.onToast, _wiredToastCallback)) {
      controller.onToast = null;
    }
    if (identical(_wiredController, controller)) {
      _wiredController = null;
      _wiredFullscreenCallback = null;
      _wiredToastCallback = null;
    }
  }

  void _wireController(AdwImageViewerController controller) {
    if (!identical(_wiredController, controller)) {
      _unwireController(_wiredController);
    }
    controller.updateConfig(widget.config);
    void handleFullscreen(bool isFullscreen) {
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
    }

    void handleToast(String message) {
      if (!mounted) return;
      AdwToastOverlay.maybeOf(context)?.addToast(
        AdwToast(title: Text(message)),
      );
    }

    _wiredController = controller;
    _wiredFullscreenCallback = handleFullscreen;
    _wiredToastCallback = handleToast;
    controller.onFullscreenChanged = handleFullscreen;
    controller.onToast = handleToast;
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
      _unwireController(_wiredController);
      if (widget.controller != null && _ownedController != null) {
        _ownedController!.dispose();
        _ownedController = null;
      } else if (widget.controller == null && _ownedController == null) {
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
    _windowController?.windowStateListenable
        ?.removeListener(_onWindowStateChanged);
    _windowController = null;
    if (_isMobilePlatform && _effectiveController.isFullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _unwireController(_wiredController);
    _ownedController?.dispose();
    super.dispose();
  }

  Map<ShortcutActivator, VoidCallback> _buildShortcuts(
    AdwImageViewerController controller,
  ) {
    final shortcuts = widget.shortcuts;
    final bindings = <ShortcutActivator, VoidCallback>{};
    addAdwShortcut(
      bindings,
      shortcuts.previousImage,
      const SingleActivator(LogicalKeyboardKey.arrowLeft),
      controller.previousImage,
    );
    addAdwShortcut(
      bindings,
      shortcuts.nextImage,
      const SingleActivator(LogicalKeyboardKey.arrowRight),
      controller.nextImage,
    );
    addAdwShortcut(
      bindings,
      shortcuts.rotateClockwise,
      const SingleActivator(LogicalKeyboardKey.keyR),
      controller.rotateClockwise,
    );
    addAdwShortcut(
      bindings,
      shortcuts.rotateCounterClockwise,
      const SingleActivator(LogicalKeyboardKey.keyR, shift: true),
      controller.rotateCounterClockwise,
    );
    addAdwShortcut(
      bindings,
      shortcuts.toggleProperties,
      const SingleActivator(LogicalKeyboardKey.keyI),
      controller.toggleProperties,
    );
    addAdwShortcut(
      bindings,
      shortcuts.toggleFullscreen,
      const SingleActivator(LogicalKeyboardKey.f11),
      controller.toggleFullscreen,
    );
    addAdwShortcut(
      bindings,
      shortcuts.escape,
      const SingleActivator(LogicalKeyboardKey.escape),
      () {
        if (controller.isFullscreen) {
          controller.setFullscreen(false);
        } else if (controller.showProperties) {
          controller.setShowProperties(false);
        }
      },
    );
    if (widget.config.enablePortalOpen) {
      addAdwShortcut(
        bindings,
        shortcuts.open,
        adwPrimaryActivator(LogicalKeyboardKey.keyO),
        controller.openImagesFromPortal,
      );
    }
    addAdwZoomShortcuts(
      bindings,
      onZoomIn: controller.zoomIn,
      onZoomOut: controller.zoomOut,
      onResetZoom: controller.resetZoom,
      zoomIn: shortcuts.zoomIn,
      zoomOut: shortcuts.zoomOut,
      resetZoom: shortcuts.resetZoom,
      requirePrimaryModifier: false,
    );
    return bindings;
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

    viewer = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) => adwHandleMouseNavigationEvent(
        event,
        onBack: controller.hasPrevious ? controller.previousImage : null,
        onForward: controller.hasNext ? controller.nextImage : null,
      ),
      child: viewer,
    );

    if (config.enableKeyboardShortcuts) {
      viewer = AdwShortcutScope(
        debugLabel: 'AdwImageViewer',
        bindings: _buildShortcuts(controller),
        extraShortcuts: widget.extraShortcuts,
        child: viewer,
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
