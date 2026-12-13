import 'adw_image_item.dart';
import 'adw_image_viewer_backend.dart';

/// In-memory [AdwImageViewerBackend] for Web and unit tests.
class AdwMemoryImageViewerBackend implements AdwImageViewerBackend {
  final List<AdwImageItem> Function()? onOpenImages;
  final Map<String, AdwImageItem> initialItems;

  const AdwMemoryImageViewerBackend({
    this.onOpenImages,
    this.initialItems = const {},
  });

  @override
  Future<List<AdwImageItem>> openImages({
    String? title,
    bool multiple = true,
  }) async {
    final result = onOpenImages?.call() ?? const <AdwImageItem>[];
    if (!multiple && result.length > 1) {
      return [result.first];
    }
    return result;
  }

  @override
  Future<AdwImageItem?> loadFromPath(String path) async {
    return initialItems[path];
  }

  @override
  Future<List<AdwImageItem>> listSiblingImages(String path) async {
    final item = initialItems[path];
    if (item == null) return const [];
    return [item];
  }
}

AdwImageViewerBackend createDefaultImageViewerBackend() =>
    const AdwMemoryImageViewerBackend();
