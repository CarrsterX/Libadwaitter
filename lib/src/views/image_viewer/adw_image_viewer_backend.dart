import 'adw_image_item.dart';
import 'adw_image_viewer_backend_stub.dart'
    if (dart.library.io) 'adw_image_viewer_backend_io.dart' as impl;

export 'adw_image_viewer_backend_stub.dart' show AdwMemoryImageViewerBackend;

/// Supported image file extensions for [AdwImageViewerBackend].
const Set<String> kAdwSupportedImageExtensions = {
  'png',
  'jpg',
  'jpeg',
  'webp',
  'gif',
  'bmp',
  'wbmp',
};

/// Returns `true` when [path] ends with a supported image extension.
bool isSupportedImagePath(String path) {
  final dot = path.lastIndexOf('.');
  if (dot < 0 || dot == path.length - 1) return false;
  final ext = path.substring(dot + 1).toLowerCase();
  return kAdwSupportedImageExtensions.contains(ext);
}

/// Pluggable image loading backend for [AdwImageViewer].
abstract class AdwImageViewerBackend {
  /// Opens one or more images via the platform file picker / portal.
  Future<List<AdwImageItem>> openImages({String? title, bool multiple = true});

  /// Loads a single image from [path], or returns `null` if unsupported/missing.
  Future<AdwImageItem?> loadFromPath(String path);

  /// Lists sibling supported images in the same directory as [path], sorted by name.
  Future<List<AdwImageItem>> listSiblingImages(String path);
}

/// Creates the default platform [AdwImageViewerBackend].
AdwImageViewerBackend createDefaultImageViewerBackend() =>
    impl.createDefaultImageViewerBackend();
