import 'dart:math' as math;

import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import '../../adw_icon_bridge.dart';

/// Icon-agnostic overrides for [AdwImageViewer] with built-in vector fallbacks.
@immutable
class AdwImageViewerIcons {
  final Widget? backIcon;
  final Widget? openIcon;
  final Widget? previousIcon;
  final Widget? nextIcon;
  final Widget? zoomInIcon;
  final Widget? zoomOutIcon;
  final Widget? zoomFitIcon;
  final Widget? zoomOriginalIcon;
  final Widget? rotateLeftIcon;
  final Widget? rotateRightIcon;
  final Widget? fullscreenIcon;
  final Widget? unfullscreenIcon;
  final Widget? infoIcon;
  final Widget? menuIcon;
  final Widget? closeIcon;
  final Widget? dropdownIcon;
  final Widget? imagePlaceholderIcon;
  final Widget? errorIcon;

  const AdwImageViewerIcons({
    this.backIcon,
    this.openIcon,
    this.previousIcon,
    this.nextIcon,
    this.zoomInIcon,
    this.zoomOutIcon,
    this.zoomFitIcon,
    this.zoomOriginalIcon,
    this.rotateLeftIcon,
    this.rotateRightIcon,
    this.fullscreenIcon,
    this.unfullscreenIcon,
    this.infoIcon,
    this.menuIcon,
    this.closeIcon,
    this.dropdownIcon,
    this.imagePlaceholderIcon,
    this.errorIcon,
  });

  AdwImageViewerIcons copyWith({
    Widget? backIcon,
    Widget? openIcon,
    Widget? previousIcon,
    Widget? nextIcon,
    Widget? zoomInIcon,
    Widget? zoomOutIcon,
    Widget? zoomFitIcon,
    Widget? zoomOriginalIcon,
    Widget? rotateLeftIcon,
    Widget? rotateRightIcon,
    Widget? fullscreenIcon,
    Widget? unfullscreenIcon,
    Widget? infoIcon,
    Widget? menuIcon,
    Widget? closeIcon,
    Widget? dropdownIcon,
    Widget? imagePlaceholderIcon,
    Widget? errorIcon,
  }) {
    return AdwImageViewerIcons(
      backIcon: backIcon ?? this.backIcon,
      openIcon: openIcon ?? this.openIcon,
      previousIcon: previousIcon ?? this.previousIcon,
      nextIcon: nextIcon ?? this.nextIcon,
      zoomInIcon: zoomInIcon ?? this.zoomInIcon,
      zoomOutIcon: zoomOutIcon ?? this.zoomOutIcon,
      zoomFitIcon: zoomFitIcon ?? this.zoomFitIcon,
      zoomOriginalIcon: zoomOriginalIcon ?? this.zoomOriginalIcon,
      rotateLeftIcon: rotateLeftIcon ?? this.rotateLeftIcon,
      rotateRightIcon: rotateRightIcon ?? this.rotateRightIcon,
      fullscreenIcon: fullscreenIcon ?? this.fullscreenIcon,
      unfullscreenIcon: unfullscreenIcon ?? this.unfullscreenIcon,
      infoIcon: infoIcon ?? this.infoIcon,
      menuIcon: menuIcon ?? this.menuIcon,
      closeIcon: closeIcon ?? this.closeIcon,
      dropdownIcon: dropdownIcon ?? this.dropdownIcon,
      imagePlaceholderIcon: imagePlaceholderIcon ?? this.imagePlaceholderIcon,
      errorIcon: errorIcon ?? this.errorIcon,
    );
  }

  Widget resolveBack(BuildContext context) =>
      backIcon ?? _fallback(context, _ImageViewerIconKind.back);

  Widget resolveOpen(BuildContext context) =>
      openIcon ?? _fallback(context, _ImageViewerIconKind.open);

  Widget resolvePrevious(BuildContext context) =>
      previousIcon ?? _fallback(context, _ImageViewerIconKind.previous);

  Widget resolveNext(BuildContext context) =>
      nextIcon ?? _fallback(context, _ImageViewerIconKind.next);

  Widget resolveZoomIn(BuildContext context) =>
      zoomInIcon ?? _fallback(context, _ImageViewerIconKind.zoomIn);

  Widget resolveZoomOut(BuildContext context) =>
      zoomOutIcon ?? _fallback(context, _ImageViewerIconKind.zoomOut);

  Widget resolveZoomFit(BuildContext context) =>
      zoomFitIcon ?? _fallback(context, _ImageViewerIconKind.zoomFit);

  Widget resolveZoomOriginal(BuildContext context) =>
      zoomOriginalIcon ?? _fallback(context, _ImageViewerIconKind.zoomOriginal);

  Widget resolveRotateLeft(BuildContext context) =>
      rotateLeftIcon ?? _fallback(context, _ImageViewerIconKind.rotateLeft);

  Widget resolveRotateRight(BuildContext context) =>
      rotateRightIcon ?? _fallback(context, _ImageViewerIconKind.rotateRight);

  Widget resolveFullscreen(BuildContext context) =>
      fullscreenIcon ?? _fallback(context, _ImageViewerIconKind.fullscreen);

  Widget resolveUnfullscreen(BuildContext context) =>
      unfullscreenIcon ?? _fallback(context, _ImageViewerIconKind.unfullscreen);

  Widget resolveInfo(BuildContext context) =>
      infoIcon ?? _fallback(context, _ImageViewerIconKind.info);

  Widget resolveMenu(BuildContext context) =>
      menuIcon ?? _fallback(context, _ImageViewerIconKind.menu);

  Widget resolveClose(BuildContext context) =>
      closeIcon ?? _fallback(context, _ImageViewerIconKind.close);

  Widget resolveDropdown(BuildContext context) =>
      dropdownIcon ?? _fallback(context, _ImageViewerIconKind.dropdown);

  Widget resolveImagePlaceholder(BuildContext context) =>
      imagePlaceholderIcon ??
      _fallback(
        context,
        _ImageViewerIconKind.imagePlaceholder,
        size: 96,
        color: AdwTheme.of(context).colors.statusIconColor,
      );

  Widget resolveError(BuildContext context) =>
      errorIcon ??
      _fallback(
        context,
        _ImageViewerIconKind.error,
        size: 72,
        color: AdwTheme.of(context).colors.statusIconColor,
      );

  Widget _fallback(
    BuildContext context,
    _ImageViewerIconKind kind, {
    double size = 16,
    Color? color,
  }) {
    final resolvedColor = color ??
        IconTheme.of(context).color ??
        AdwTheme.of(context).colors.foreground;
    final fallback = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ImageViewerFallbackIconPainter(
          kind: kind,
          color: resolvedColor,
        ),
      ),
    );
    final xdgName = switch (kind) {
      _ImageViewerIconKind.back => 'go-previous-symbolic',
      _ImageViewerIconKind.open => 'document-open-symbolic',
      _ImageViewerIconKind.previous => 'go-previous-symbolic',
      _ImageViewerIconKind.next => 'go-next-symbolic',
      _ImageViewerIconKind.zoomIn => 'zoom-in-symbolic',
      _ImageViewerIconKind.zoomOut => 'zoom-out-symbolic',
      _ImageViewerIconKind.zoomFit => 'zoom-fit-best-symbolic',
      _ImageViewerIconKind.zoomOriginal => 'zoom-original-symbolic',
      _ImageViewerIconKind.rotateLeft => 'object-rotate-left-symbolic',
      _ImageViewerIconKind.rotateRight => 'object-rotate-right-symbolic',
      _ImageViewerIconKind.fullscreen => 'view-fullscreen-symbolic',
      _ImageViewerIconKind.unfullscreen => 'view-restore-symbolic',
      _ImageViewerIconKind.info => 'help-about-symbolic',
      _ImageViewerIconKind.menu => 'open-menu-symbolic',
      _ImageViewerIconKind.close => 'window-close-symbolic',
      _ImageViewerIconKind.dropdown => 'pan-down-symbolic',
      _ImageViewerIconKind.imagePlaceholder => 'image-x-generic-symbolic',
      _ImageViewerIconKind.error => 'image-missing-symbolic',
    };
    return AdwIconBridge.resolveByXdgName(
      context,
      xdgName,
      size: size,
      color: resolvedColor,
      fallback: fallback,
    );
  }
}

/// Configurable UI labels for [AdwImageViewer].
@immutable
class AdwImageViewerLabels {
  final String defaultTitle;
  final String openLabel;
  final String openImageLabel;
  final String propertiesLabel;
  final String imagePropertiesLabel;
  final String rotateLeftLabel;
  final String rotateRightLabel;
  final String zoomInLabel;
  final String zoomOutLabel;
  final String resetZoomLabel;
  final String fullscreenLabel;
  final String exitFullscreenLabel;
  final String noImageSelectedLabel;
  final String folderLabel;
  final String nameLabel;
  final String imageSizeLabel;
  final String imageFormatLabel;
  final String fileSizeLabel;
  final String rotationLabel;
  final String viewImagesTitle;
  final String viewImagesDescription;
  final String openFilesLabel;
  final String unableToDisplayImageTitle;
  final String bestFitLabel;

  const AdwImageViewerLabels({
    this.defaultTitle = 'Image Viewer',
    this.openLabel = 'Open…',
    this.openImageLabel = 'Open Image…',
    this.propertiesLabel = 'Properties',
    this.imagePropertiesLabel = 'Image Properties',
    this.rotateLeftLabel = 'Rotate Left',
    this.rotateRightLabel = 'Rotate Right',
    this.zoomInLabel = 'Zoom In',
    this.zoomOutLabel = 'Zoom Out',
    this.resetZoomLabel = 'Reset Zoom',
    this.fullscreenLabel = 'Fullscreen',
    this.exitFullscreenLabel = 'Exit Fullscreen',
    this.noImageSelectedLabel = 'No image selected',
    this.folderLabel = 'Folder',
    this.nameLabel = 'Name',
    this.imageSizeLabel = 'Image Size',
    this.imageFormatLabel = 'Image Format',
    this.fileSizeLabel = 'File Size',
    this.rotationLabel = 'Rotation',
    this.viewImagesTitle = 'View Images',
    this.viewImagesDescription = 'Drag and drop images here or open files',
    this.openFilesLabel = 'Open Files…',
    this.unableToDisplayImageTitle = 'Unable to Display Image',
    this.bestFitLabel = 'Best Fit',
  });
}

/// Configuration for [AdwImageViewer].
@immutable
class AdwImageViewerConfig {
  final AdwImageViewerLabels labels;
  final AdwImageViewerIcons icons;
  final double minZoom;
  final double maxZoom;
  final double zoomStepFactor;
  final bool showHeaderBar;
  final bool showOsdControls;
  final bool showCheckerboard;
  final bool showWindowControls;
  final bool enablePortalOpen;
  final bool enableDragAndDrop;
  final bool enableKeyboardShortcuts;
  final bool loadSiblingImages;
  final bool allowLongSwipes;
  final double propertiesCollapseBreakpoint;
  final double propertiesPanelWidth;
  final bool elevatedPropertiesPanel;
  final bool propertiesMatchContentBackground;
  final double propertiesBottomHeightFraction;
  final List<AdwPopoverMenuItem> extraMenuItems;

  const AdwImageViewerConfig({
    this.labels = const AdwImageViewerLabels(),
    this.icons = const AdwImageViewerIcons(),
    this.minZoom = 0.1,
    this.maxZoom = 8.0,
    this.zoomStepFactor = 1.25,
    this.showHeaderBar = true,
    this.showOsdControls = true,
    this.showCheckerboard = true,
    this.showWindowControls = true,
    this.enablePortalOpen = true,
    this.enableDragAndDrop = true,
    this.enableKeyboardShortcuts = true,
    this.loadSiblingImages = true,
    this.allowLongSwipes = false,
    this.propertiesCollapseBreakpoint = 600.0,
    this.propertiesPanelWidth = 300.0,
    this.elevatedPropertiesPanel = false,
    this.propertiesMatchContentBackground = false,
    this.propertiesBottomHeightFraction = 0.45,
    this.extraMenuItems = const [],
  });

  AdwImageViewerConfig copyWith({
    AdwImageViewerIcons? icons,
    double? minZoom,
    double? maxZoom,
    double? zoomStepFactor,
    bool? showHeaderBar,
    bool? showOsdControls,
    bool? showCheckerboard,
    bool? showWindowControls,
    bool? enablePortalOpen,
    bool? enableDragAndDrop,
    bool? enableKeyboardShortcuts,
    bool? loadSiblingImages,
    bool? allowLongSwipes,
    double? propertiesCollapseBreakpoint,
    double? propertiesPanelWidth,
    bool? elevatedPropertiesPanel,
    bool? propertiesMatchContentBackground,
    double? propertiesBottomHeightFraction,
    List<AdwPopoverMenuItem>? extraMenuItems,
  }) {
    return AdwImageViewerConfig(
      icons: icons ?? this.icons,
      minZoom: minZoom ?? this.minZoom,
      maxZoom: maxZoom ?? this.maxZoom,
      zoomStepFactor: zoomStepFactor ?? this.zoomStepFactor,
      showHeaderBar: showHeaderBar ?? this.showHeaderBar,
      showOsdControls: showOsdControls ?? this.showOsdControls,
      showCheckerboard: showCheckerboard ?? this.showCheckerboard,
      showWindowControls: showWindowControls ?? this.showWindowControls,
      enablePortalOpen: enablePortalOpen ?? this.enablePortalOpen,
      enableDragAndDrop: enableDragAndDrop ?? this.enableDragAndDrop,
      enableKeyboardShortcuts:
          enableKeyboardShortcuts ?? this.enableKeyboardShortcuts,
      loadSiblingImages: loadSiblingImages ?? this.loadSiblingImages,
      allowLongSwipes: allowLongSwipes ?? this.allowLongSwipes,
      propertiesCollapseBreakpoint:
          propertiesCollapseBreakpoint ?? this.propertiesCollapseBreakpoint,
      propertiesPanelWidth: propertiesPanelWidth ?? this.propertiesPanelWidth,
      elevatedPropertiesPanel:
          elevatedPropertiesPanel ?? this.elevatedPropertiesPanel,
      propertiesMatchContentBackground: propertiesMatchContentBackground ??
          this.propertiesMatchContentBackground,
      propertiesBottomHeightFraction:
          propertiesBottomHeightFraction ?? this.propertiesBottomHeightFraction,
      extraMenuItems: extraMenuItems ?? this.extraMenuItems,
    );
  }
}

enum _ImageViewerIconKind {
  back,
  open,
  previous,
  next,
  zoomIn,
  zoomOut,
  zoomFit,
  zoomOriginal,
  rotateLeft,
  rotateRight,
  fullscreen,
  unfullscreen,
  info,
  menu,
  close,
  dropdown,
  imagePlaceholder,
  error,
}

class _ImageViewerFallbackIconPainter extends CustomPainter {
  final _ImageViewerIconKind kind;
  final Color color;

  const _ImageViewerFallbackIconPainter({
    required this.kind,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, w * 0.1)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (kind) {
      case _ImageViewerIconKind.back:
      case _ImageViewerIconKind.previous:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.65, h * 0.22)
            ..lineTo(w * 0.35, h * 0.5)
            ..lineTo(w * 0.65, h * 0.78),
          paint,
        );
      case _ImageViewerIconKind.next:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.35, h * 0.22)
            ..lineTo(w * 0.65, h * 0.5)
            ..lineTo(w * 0.35, h * 0.78),
          paint,
        );
      case _ImageViewerIconKind.open:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.14, h * 0.28, w * 0.72, h * 0.54),
            Radius.circular(w * 0.08),
          ),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.14, h * 0.36)
            ..lineTo(w * 0.14, h * 0.2)
            ..lineTo(w * 0.44, h * 0.2)
            ..lineTo(w * 0.54, h * 0.28),
          paint,
        );
      case _ImageViewerIconKind.zoomIn:
        canvas.drawLine(
            Offset(w * 0.5, h * 0.22), Offset(w * 0.5, h * 0.78), paint);
        canvas.drawLine(
            Offset(w * 0.22, h * 0.5), Offset(w * 0.78, h * 0.5), paint);
      case _ImageViewerIconKind.zoomOut:
        canvas.drawLine(
            Offset(w * 0.22, h * 0.5), Offset(w * 0.78, h * 0.5), paint);
      case _ImageViewerIconKind.zoomFit:
      case _ImageViewerIconKind.fullscreen:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.2, h * 0.38)
            ..lineTo(w * 0.2, h * 0.2)
            ..lineTo(w * 0.38, h * 0.2)
            ..moveTo(w * 0.62, h * 0.2)
            ..lineTo(w * 0.8, h * 0.2)
            ..lineTo(w * 0.8, h * 0.38)
            ..moveTo(w * 0.8, h * 0.62)
            ..lineTo(w * 0.8, h * 0.8)
            ..lineTo(w * 0.62, h * 0.8)
            ..moveTo(w * 0.38, h * 0.8)
            ..lineTo(w * 0.2, h * 0.8)
            ..lineTo(w * 0.2, h * 0.62),
          paint,
        );
      case _ImageViewerIconKind.zoomOriginal:
        canvas.drawRect(
          Rect.fromLTWH(w * 0.24, h * 0.24, w * 0.52, h * 0.52),
          paint,
        );
      case _ImageViewerIconKind.unfullscreen:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.36, h * 0.2)
            ..lineTo(w * 0.36, h * 0.36)
            ..lineTo(w * 0.2, h * 0.36)
            ..moveTo(w * 0.64, h * 0.2)
            ..lineTo(w * 0.64, h * 0.36)
            ..lineTo(w * 0.8, h * 0.36)
            ..moveTo(w * 0.8, h * 0.64)
            ..lineTo(w * 0.64, h * 0.64)
            ..lineTo(w * 0.64, h * 0.8)
            ..moveTo(w * 0.2, h * 0.64)
            ..lineTo(w * 0.36, h * 0.64)
            ..lineTo(w * 0.36, h * 0.8),
          paint,
        );
      case _ImageViewerIconKind.rotateLeft:
        canvas.drawArc(
          Rect.fromCircle(center: Offset(w * 0.5, h * 0.54), radius: w * 0.28),
          -math.pi * 0.75,
          math.pi * 1.45,
          false,
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.22, h * 0.28)
            ..lineTo(w * 0.26, h * 0.44)
            ..lineTo(w * 0.42, h * 0.38),
          paint,
        );
      case _ImageViewerIconKind.rotateRight:
        canvas.drawArc(
          Rect.fromCircle(center: Offset(w * 0.5, h * 0.54), radius: w * 0.28),
          -math.pi * 0.25,
          -math.pi * 1.45,
          false,
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.78, h * 0.28)
            ..lineTo(w * 0.74, h * 0.44)
            ..lineTo(w * 0.58, h * 0.38),
          paint,
        );
      case _ImageViewerIconKind.info:
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.34, paint);
        canvas.drawLine(
            Offset(w * 0.5, h * 0.44), Offset(w * 0.5, h * 0.66), paint);
        canvas.drawCircle(
          Offset(w * 0.5, h * 0.32),
          w * 0.03,
          paint..style = PaintingStyle.fill,
        );
      case _ImageViewerIconKind.menu:
        for (final y in const [0.28, 0.5, 0.72]) {
          canvas.drawLine(
              Offset(w * 0.2, h * y), Offset(w * 0.8, h * y), paint);
        }
      case _ImageViewerIconKind.close:
        canvas.drawLine(
            Offset(w * 0.25, h * 0.25), Offset(w * 0.75, h * 0.75), paint);
        canvas.drawLine(
            Offset(w * 0.75, h * 0.25), Offset(w * 0.25, h * 0.75), paint);
      case _ImageViewerIconKind.dropdown:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.26, h * 0.38)
            ..lineTo(w * 0.5, h * 0.64)
            ..lineTo(w * 0.74, h * 0.38),
          paint,
        );
      case _ImageViewerIconKind.imagePlaceholder:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.14, h * 0.2, w * 0.72, h * 0.6),
            Radius.circular(w * 0.08),
          ),
          paint,
        );
        canvas.drawCircle(Offset(w * 0.35, h * 0.38), w * 0.07, paint);
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.2, h * 0.7)
            ..lineTo(w * 0.42, h * 0.5)
            ..lineTo(w * 0.56, h * 0.62)
            ..lineTo(w * 0.68, h * 0.46)
            ..lineTo(w * 0.8, h * 0.7),
          paint,
        );
      case _ImageViewerIconKind.error:
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.36, paint);
        canvas.drawLine(
            Offset(w * 0.5, h * 0.32), Offset(w * 0.5, h * 0.54), paint);
        canvas.drawCircle(
          Offset(w * 0.5, h * 0.66),
          w * 0.035,
          paint..style = PaintingStyle.fill,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _ImageViewerFallbackIconPainter oldDelegate) {
    return oldDelegate.kind != kind || oldDelegate.color != color;
  }
}
