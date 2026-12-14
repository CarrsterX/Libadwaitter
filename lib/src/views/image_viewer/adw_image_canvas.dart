import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_image_item.dart';
import 'adw_image_viewer_config.dart';
import 'adw_image_viewer_controller.dart';
import 'adw_image_viewer_scope.dart';

/// Atomic interactive image canvas composing [AdwCarousel.builder] (with
/// `allowLongSwipes: false`) and [AdwZoomView] for per-image zoom, pan,
/// rotation, and intrinsic dimension resolution.
class AdwImageCanvas extends StatefulWidget {
  final AdwImageViewerController? controller;
  final AdwImageViewerConfig? config;
  final Widget Function(BuildContext context)? emptyStateBuilder;
  final Widget Function(
    BuildContext context,
    AdwImageItem item,
    Widget defaultImage,
  )? imageBuilder;

  const AdwImageCanvas({
    super.key,
    this.controller,
    this.config,
    this.emptyStateBuilder,
    this.imageBuilder,
  });

  @override
  State<AdwImageCanvas> createState() => _AdwImageCanvasState();
}

class _AdwImageCanvasState extends State<AdwImageCanvas> {
  late AdwCarouselController _carouselController;
  final Map<String, AdwZoomController> _zoomControllersById = {};
  final Map<String, Size> _resolvedSizesById = {};

  int _lastTransformVersion = -1;
  int _lastSyncedIndex = -1;
  String? _lastImageId;
  ImageStream? _imageStream;
  ImageStreamListener? _imageListener;
  Object? _decodeError;

  @override
  void initState() {
    super.initState();
    _carouselController = AdwCarouselController();
  }

  AdwImageViewerController _resolveController(BuildContext context) =>
      widget.controller ?? AdwImageViewerScope.of(context).controller;

  AdwImageViewerConfig _resolveConfig(BuildContext context) =>
      widget.config ??
      AdwImageViewerScope.maybeOf(context)?.config ??
      const AdwImageViewerConfig();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = _resolveController(context);
    final config = _resolveConfig(context);
    _syncPageFromController(controller);
    _syncTransformFromController(controller, config);
    _resolveImageDimensions(controller);
  }

  @override
  void dispose() {
    _detachImageListener();
    for (final zoomController in _zoomControllersById.values) {
      zoomController.dispose();
    }
    _zoomControllersById.clear();
    _carouselController.dispose();
    super.dispose();
  }

  AdwZoomController _zoomControllerFor(
    AdwImageItem item,
    AdwImageViewerConfig config,
    AdwImageViewerController controller,
  ) {
    return _zoomControllersById.putIfAbsent(
      item.id,
      () => AdwZoomController(
        minZoom: config.minZoom,
        maxZoom: config.maxZoom,
        zoomStepFactor: config.zoomStepFactor,
        initialZoom: controller.zoomFor(item.id),
        initialQuarterTurns: controller.quarterTurnsFor(item.id),
      ),
    );
  }

  void _syncPageFromController(AdwImageViewerController controller) {
    final targetIndex = controller.currentIndex;
    if (_lastSyncedIndex == targetIndex) return;
    final isFirstSync = _lastSyncedIndex < 0;
    _lastSyncedIndex = targetIndex;

    if (!_carouselController.pageController.hasClients) {
      _carouselController.dispose();
      _carouselController = AdwCarouselController(initialPage: targetIndex);
      return;
    }

    final currentPage = _carouselController.currentPage;
    if (currentPage == targetIndex) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_carouselController.pageController.hasClients) return;
      if (isFirstSync || (currentPage - targetIndex).abs() > 2) {
        _carouselController.jumpToPage(targetIndex);
      } else {
        _carouselController.animateToPage(
          targetIndex,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _syncTransformFromController(
    AdwImageViewerController controller,
    AdwImageViewerConfig config,
  ) {
    if (_lastTransformVersion == controller.transformVersion) return;
    _lastTransformVersion = controller.transformVersion;
    final current = controller.currentImage;
    if (current != null) {
      final zoomController = _zoomControllerFor(current, config, controller);
      zoomController.setZoom(controller.zoom);
      zoomController.setQuarterTurns(controller.quarterTurns);
    }
  }

  void _resolveImageDimensions(AdwImageViewerController controller) {
    final item = controller.currentImage;
    if (item == null) {
      _lastImageId = null;
      _detachImageListener();
      return;
    }
    if (_lastImageId == item.id) return;
    _lastImageId = item.id;
    _decodeError = null;
    _detachImageListener();

    final stream = item.imageProvider.resolve(
      createLocalImageConfiguration(context),
    );
    _imageStream = stream;
    _imageListener = ImageStreamListener(
      (info, _) {
        if (!mounted) return;
        final w = info.image.width.toDouble();
        final h = info.image.height.toDouble();
        final logicalSize = Size(w / info.scale, h / info.scale);
        _resolvedSizesById[item.id] = logicalSize;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          controller.setResolvedImageSize(Size(w, h));
        });
      },
      onError: (error, _) {
        if (!mounted) return;
        setState(() => _decodeError = error);
      },
    );
    stream.addListener(_imageListener!);
  }

  void _detachImageListener() {
    if (_imageStream != null && _imageListener != null) {
      _imageStream!.removeListener(_imageListener!);
    }
    _imageStream = null;
    _imageListener = null;
  }

  Size? _contentSizeFor(AdwImageItem item) {
    final resolved = _resolvedSizesById[item.id];
    if (resolved != null && !resolved.isEmpty) return resolved;
    if (item.width != null &&
        item.height != null &&
        item.width! > 0 &&
        item.height! > 0) {
      return Size(item.width!.toDouble(), item.height!.toDouble());
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final controller = _resolveController(context);
    final config = _resolveConfig(context);
    final theme = AdwTheme.of(context);

    if (controller.isEmpty) {
      if (widget.emptyStateBuilder != null) {
        return widget.emptyStateBuilder!(context);
      }
      return Center(
        child: AdwStatusPage(
          icon: config.icons.resolveImagePlaceholder(context),
          title: Text(config.labels.viewImagesTitle),
          description: Text(config.labels.viewImagesDescription),
          child: config.enablePortalOpen
              ? Center(
                  child: AdwButton.pill(
                    onPressed: controller.openImagesFromPortal,
                    child: Text(config.labels.openFilesLabel),
                  ),
                )
              : null,
        ),
      );
    }

    if (_decodeError != null) {
      return Center(
        child: AdwStatusPage(
          icon: config.icons.resolveError(context),
          title: Text(config.labels.unableToDisplayImageTitle),
          description: Text(controller.currentImage?.title ?? ''),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(color: theme.colors.windowBackground),
      child: AdwCarousel.builder(
        controller: _carouselController,
        allowLongSwipes: config.allowLongSwipes,
        allowScrollWheel: false,
        allowDirectDrag: false,
        interactive: true,
        itemCount: controller.images.length,
        onPageChanged: (index) {
          _lastSyncedIndex = index;
          if (index != controller.currentIndex) {
            controller.selectIndex(index);
          }
        },
        itemBuilder: (context, index) {
          final item = controller.images[index];
          final isActive = index == controller.currentIndex;
          final zoomController = _zoomControllerFor(item, config, controller);
          if (isActive && zoomController.quarterTurns != controller.quarterTurns) {
            zoomController.setQuarterTurns(controller.quarterTurns);
          }

          Widget imageWidget = Image(
            key: ValueKey(item.id),
            image: item.imageProvider,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            errorBuilder: (context, error, stackTrace) {
              return Center(
                child: AdwStatusPage(
                  icon: config.icons.resolveError(context),
                  title: Text(config.labels.unableToDisplayImageTitle),
                  description: Text(item.title),
                ),
              );
            },
          );

          if (config.showCheckerboard) {
            final isDark =
                theme.colors.windowBackground.computeLuminance() < 0.5;
            imageWidget = CustomPaint(
              painter: _CheckerboardPainter(
                lightColor: isDark
                    ? const Color(0xFF28282C)
                    : const Color(0xFFEAEAEF),
                darkColor: isDark
                    ? const Color(0xFF1E1E22)
                    : const Color(0xFFDADAE0),
              ),
              child: imageWidget,
            );
          }

          if (widget.imageBuilder != null) {
            imageWidget = widget.imageBuilder!(context, item, imageWidget);
          }

          return AdwZoomView(
            controller: zoomController,
            carouselController: _carouselController,
            contentSize: _contentSizeFor(item),
            minZoom: config.minZoom,
            maxZoom: config.maxZoom,
            zoomStepFactor: config.zoomStepFactor,
            backgroundColor: theme.colors.windowBackground,
            onTap: controller.toggleControls,
            onZoomChanged: isActive ? controller.syncZoomFromGesture : null,
            child: imageWidget,
          );
        },
      ),
    );
  }
}

class _CheckerboardPainter extends CustomPainter {
  final Color lightColor;
  final Color darkColor;

  const _CheckerboardPainter({
    required this.lightColor,
    required this.darkColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const cellSize = 12.0;
    final lightPaint = Paint()..color = lightColor;
    final darkPaint = Paint()..color = darkColor;
    final cols = (size.width / cellSize).ceil();
    final rows = (size.height / cellSize).ceil();

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final rect = Rect.fromLTWH(
          c * cellSize,
          r * cellSize,
          cellSize,
          cellSize,
        );
        canvas.drawRect(rect, (r + c).isEven ? lightPaint : darkPaint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CheckerboardPainter oldDelegate) {
    return oldDelegate.lightColor != lightColor ||
        oldDelegate.darkColor != darkColor;
  }
}
