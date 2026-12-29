import 'dart:typed_data';

import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

/// Opens a GNOME Image Viewer (`Loupe`) window on desktop OSes
/// or pushes a full-screen Image Viewer route on mobile/Web.
AdwSubWindowHandle openImageViewerDemoWindow(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return AdwSubWindowManager.instance.openWindow(
    context: context,
    size: const Size(920, 640),
    title: l10n.pageImageViewer,
    delegateSafeAreaToChild: true,
    builder: (context, handle) => _ImageViewerWindowContent(
      windowHandle: handle,
    ),
  );
}

/// Launcher page for the GNOME Image Viewer (`Loupe`) demo.
class ImageViewerPage extends StatelessWidget {
  const ImageViewerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);
    return AdwStatusPage(
      icon: AdwIcon(
        AdwIcons.image_x_generic_symbolic,
        size: 128,
        color: theme.colors.statusIconColor,
      ),
      title: Text(l10n.pageImageViewer),
      description: Text(l10n.imageViewerDesc),
      child: Center(
        child: AdwButton.pill(
          onPressed: () => openImageViewerDemoWindow(context),
          child: Text(l10n.imageViewerOpen),
        ),
      ),
    );
  }
}

class _ImageViewerWindowContent extends StatefulWidget {
  final AdwSubWindowHandle windowHandle;

  const _ImageViewerWindowContent({
    required this.windowHandle,
  });

  @override
  State<_ImageViewerWindowContent> createState() =>
      _ImageViewerWindowContentState();
}

class _ImageViewerWindowContentState extends State<_ImageViewerWindowContent> {
  List<AdwImageItem>? _initialImages;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _initialImages ??= _buildSampleImages(AppLocalizations.of(context)!);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwImageViewer(
      windowHandle: widget.windowHandle,
      initialImages: _initialImages ?? const <AdwImageItem>[],
      config: AdwImageViewerConfig(
        labels: AdwImageViewerLabels(
          defaultTitle: l10n.pageImageViewer,
          openLabel: l10n.editorOpen,
          openImageLabel: l10n.imageViewerOpenImage,
          propertiesLabel: l10n.filesProperties,
          imagePropertiesLabel: l10n.imageViewerImageProperties,
          rotateLeftLabel: l10n.imageRotateLeft,
          rotateRightLabel: l10n.imageRotateRight,
          zoomInLabel: l10n.imageViewerZoomIn,
          zoomOutLabel: l10n.imageViewerZoomOut,
          resetZoomLabel: l10n.imageViewerResetZoom,
          fullscreenLabel: l10n.imageViewerFullscreen,
          exitFullscreenLabel: l10n.imageViewerExitFullscreen,
          noImageSelectedLabel: l10n.imageViewerNoImageSelected,
          folderLabel: l10n.imageViewerFolder,
          nameLabel: l10n.imageViewerName,
          imageSizeLabel: l10n.imageViewerImageSize,
          imageFormatLabel: l10n.imageViewerImageFormat,
          fileSizeLabel: l10n.imageViewerFileSize,
          rotationLabel: l10n.imageViewerRotation,
          viewImagesTitle: l10n.imageViewerViewImagesTitle,
          viewImagesDescription: l10n.imageViewerViewImagesDesc,
          openFilesLabel: l10n.imageViewerOpenFiles,
          unableToDisplayImageTitle: l10n.imageViewerUnableToDisplay,
          bestFitLabel: l10n.imageViewerBestFit,
        ),
        icons: const AdwImageViewerIcons(
          backIcon: AdwIcon(AdwIcons.go_previous_symbolic, size: 16),
          openIcon: AdwIcon(AdwIcons.document_open_symbolic, size: 16),
          previousIcon: AdwIcon(AdwIcons.go_previous_symbolic, size: 16),
          nextIcon: AdwIcon(AdwIcons.go_next_symbolic, size: 16),
          zoomInIcon: AdwIcon(AdwIcons.zoom_in_symbolic, size: 16),
          zoomOutIcon: AdwIcon(AdwIcons.zoom_out_symbolic, size: 16),
          zoomFitIcon: AdwIcon(AdwIcons.zoom_fit_best_symbolic, size: 16),
          zoomOriginalIcon: AdwIcon(AdwIcons.zoom_original_symbolic, size: 16),
          rotateLeftIcon:
              AdwIcon(AdwIcons.object_rotate_left_symbolic, size: 16),
          rotateRightIcon:
              AdwIcon(AdwIcons.object_rotate_right_symbolic, size: 16),
          fullscreenIcon: AdwIcon(AdwIcons.view_fullscreen_symbolic, size: 16),
          unfullscreenIcon: AdwIcon(AdwIcons.view_restore_symbolic, size: 16),
          infoIcon: AdwIcon(AdwIcons.help_about_symbolic, size: 16),
          menuIcon: AdwIcon(AdwIcons.open_menu_symbolic, size: 16),
          closeIcon: AdwIcon(AdwIcons.window_close_symbolic, size: 16),
          dropdownIcon: AdwIcon(AdwIcons.pan_down_symbolic, size: 16),
          imagePlaceholderIcon: AdwIcon(
            AdwIcons.image_x_generic_symbolic,
            size: 96,
          ),
          errorIcon: AdwIcon(AdwIcons.image_missing_symbolic, size: 72),
        ),
      ),
    );
  }
}

final Uint8List _sampleGradientBytes = _generateBmp(
  width: 320,
  height: 200,
  pixelAt: (x, y, w, h) {
    final tx = x / w;
    final ty = y / h;
    final r = (53 + tx * 165).round().clamp(0, 255);
    final g = (132 + (1.0 - ty) * 80).round().clamp(0, 255);
    final b = (228 - tx * 60 + ty * 20).round().clamp(0, 255);
    return (r, g, b);
  },
);

final Uint8List _sampleGeometricBytes = _generateBmp(
  width: 280,
  height: 280,
  pixelAt: (x, y, w, h) {
    final dx = (x - w / 2) / (w / 2);
    final dy = (y - h / 2) / (h / 2);
    final dist = dx * dx + dy * dy;
    if (dist < 0.25) {
      return (246, 211, 45); // GNOME Yellow
    } else if (dist < 0.55) {
      return (224, 27, 36); // GNOME Red
    } else if (dist < 0.85) {
      return (53, 132, 228); // GNOME Blue
    }
    return (36, 31, 49); // Dark background
  },
);

final Uint8List _sampleNightBytes = _generateBmp(
  width: 320,
  height: 200,
  pixelAt: (x, y, w, h) {
    final ty = y / h;
    final r = (24 + ty * 32).round().clamp(0, 255);
    final g = (24 + ty * 48).round().clamp(0, 255);
    final b = (42 + (1.0 - ty) * 90).round().clamp(0, 255);
    return (r, g, b);
  },
);

List<AdwImageItem> _buildSampleImages(AppLocalizations l10n) {
  return [
    AdwImageItem(
      id: 'sample-adwaita-day',
      title: 'Adwaita-Day.bmp',
      imageProvider: MemoryImage(_sampleGradientBytes),
      fileSizeBytes: _sampleGradientBytes.length,
      mimeType: 'image/bmp',
      width: 320,
      height: 200,
      metadata: {
        l10n.imageViewerColorSpace: 'sRGB',
        l10n.imageViewerSource: l10n.imageViewerDemoSample,
      },
    ),
    AdwImageItem(
      id: 'sample-gnome-rings',
      title: 'GNOME-Rings.bmp',
      imageProvider: MemoryImage(_sampleGeometricBytes),
      fileSizeBytes: _sampleGeometricBytes.length,
      mimeType: 'image/bmp',
      width: 280,
      height: 280,
      metadata: {
        l10n.imageViewerColorSpace: 'sRGB',
        l10n.imageViewerSource: l10n.imageViewerDemoSample,
      },
    ),
    AdwImageItem(
      id: 'sample-adwaita-night',
      title: 'Adwaita-Night.bmp',
      imageProvider: MemoryImage(_sampleNightBytes),
      fileSizeBytes: _sampleNightBytes.length,
      mimeType: 'image/bmp',
      width: 320,
      height: 200,
      metadata: {
        l10n.imageViewerColorSpace: 'sRGB',
        l10n.imageViewerSource: l10n.imageViewerDemoSample,
      },
    ),
  ];
}

/// Generates an uncompressed 24-bit BMP image in memory.
Uint8List _generateBmp({
  required int width,
  required int height,
  required (int r, int g, int b) Function(int x, int y, int w, int h) pixelAt,
}) {
  final rowStride = ((width * 3 + 3) ~/ 4) * 4;
  final pixelDataSize = rowStride * height;
  const headerSize = 54;
  final fileSize = headerSize + pixelDataSize;
  final bytes = Uint8List(fileSize);
  final bd = ByteData.sublistView(bytes);

  // BMP File Header (14 bytes)
  bytes[0] = 0x42; // 'B'
  bytes[1] = 0x4D; // 'M'
  bd.setUint32(2, fileSize, Endian.little);
  bd.setUint32(10, headerSize, Endian.little);

  // DIB Header (BITMAPINFOHEADER, 40 bytes)
  bd.setUint32(14, 40, Endian.little);
  bd.setInt32(18, width, Endian.little);
  bd.setInt32(22, -height, Endian.little); // top-down
  bd.setUint16(26, 1, Endian.little);
  bd.setUint16(28, 24, Endian.little);
  bd.setUint32(34, pixelDataSize, Endian.little);

  for (var y = 0; y < height; y++) {
    final rowOffset = headerSize + y * rowStride;
    for (var x = 0; x < width; x++) {
      final (r, g, b) = pixelAt(x, y, width, height);
      final idx = rowOffset + x * 3;
      bytes[idx] = b;
      bytes[idx + 1] = g;
      bytes[idx + 2] = r;
    }
  }
  return bytes;
}
