import 'dart:collection';
import 'package:flutter/widgets.dart';

import 'adw_image_item.dart';
import 'adw_image_viewer_backend.dart';
import 'adw_image_viewer_config.dart';

/// Controller managing gallery state, zoom/pan, rotation, OSD visibility,
/// properties panel, and fullscreen state for [AdwImageViewer].
class AdwImageViewerController extends ChangeNotifier {
  final AdwImageViewerBackend backend;
  AdwImageViewerConfig _config;

  final List<AdwImageItem> _images = [];
  final Map<String, double> _zoomById = {};
  final Map<String, int> _quarterTurnsById = {};
  int _currentIndex = 0;
  double _zoom = 1.0;
  int _quarterTurns = 0;
  bool _showControls = true;
  bool _showProperties = false;
  bool _isFullscreen = false;
  bool _isLoading = false;
  String? _errorMessage;
  Size? _resolvedImageSize;
  int _transformVersion = 0;

  void Function(String message)? onToast;
  void Function(bool isFullscreen)? onFullscreenChanged;

  AdwImageViewerController({
    AdwImageViewerBackend? backend,
    AdwImageViewerConfig config = const AdwImageViewerConfig(),
    List<AdwImageItem> initialImages = const [],
    int initialIndex = 0,
  })  : backend = backend ?? createDefaultImageViewerBackend(),
        _config = config {
    if (initialImages.isNotEmpty) {
      _images.addAll(initialImages);
      _currentIndex = initialIndex.clamp(0, _images.length - 1);
    }
  }

  AdwImageViewerConfig get config => _config;

  void updateConfig(AdwImageViewerConfig config) {
    _config = config;
  }

  UnmodifiableListView<AdwImageItem> get images =>
      UnmodifiableListView(_images);
  bool get isEmpty => _images.isEmpty;
  int get currentIndex => _currentIndex;
  AdwImageItem? get currentImage =>
      (_images.isEmpty || _currentIndex < 0 || _currentIndex >= _images.length)
          ? null
          : _images[_currentIndex];

  bool get hasPrevious => _currentIndex > 0;
  bool get hasNext => _currentIndex < _images.length - 1;

  double zoomFor(String imageId) => _zoomById[imageId] ?? 1.0;
  int quarterTurnsFor(String imageId) => _quarterTurnsById[imageId] ?? 0;

  double get zoom => _zoom;
  int get zoomPercent => (_zoom * 100).round();
  bool get isFitToWindow => (_zoom - 1.0).abs() < 0.005;

  int get quarterTurns => _quarterTurns;
  int get rotationDegrees => (((_quarterTurns % 4) + 4) % 4) * 90;

  bool get showControls => _showControls;
  bool get showProperties => _showProperties;
  bool get isFullscreen => _isFullscreen;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  Size? get resolvedImageSize => _resolvedImageSize;

  /// Incremented whenever the canvas should programmatically apply [_zoom].
  int get transformVersion => _transformVersion;

  void setImages(List<AdwImageItem> items, {int initialIndex = 0}) {
    _images
      ..clear()
      ..addAll(items);
    _zoomById.clear();
    _quarterTurnsById.clear();
    _currentIndex =
        _images.isEmpty ? 0 : initialIndex.clamp(0, _images.length - 1);
    _restoreCurrentImageTransform();
    notifyListeners();
  }

  void addImages(List<AdwImageItem> items, {bool selectFirstAdded = true}) {
    if (items.isEmpty) return;
    final startIdx = _images.length;
    _images.addAll(items);
    if (selectFirstAdded) {
      _currentIndex = startIdx;
      _restoreCurrentImageTransform();
    }
    notifyListeners();
  }

  void removeImageAt(int index) {
    if (index < 0 || index >= _images.length) return;
    final removed = _images.removeAt(index);
    _zoomById.remove(removed.id);
    _quarterTurnsById.remove(removed.id);
    if (_images.isEmpty) {
      _currentIndex = 0;
    } else if (_currentIndex >= _images.length) {
      _currentIndex = _images.length - 1;
    }
    _restoreCurrentImageTransform();
    notifyListeners();
  }

  void clear() {
    if (_images.isEmpty) return;
    _images.clear();
    _zoomById.clear();
    _quarterTurnsById.clear();
    _currentIndex = 0;
    _restoreCurrentImageTransform();
    notifyListeners();
  }

  void selectIndex(int index) {
    if (_images.isEmpty) return;
    final clamped = index.clamp(0, _images.length - 1);
    if (clamped == _currentIndex) return;
    _currentIndex = clamped;
    _restoreCurrentImageTransform();
    notifyListeners();
  }

  void previousImage() {
    if (!hasPrevious) return;
    selectIndex(_currentIndex - 1);
  }

  void nextImage() {
    if (!hasNext) return;
    selectIndex(_currentIndex + 1);
  }

  void zoomIn() {
    setZoom(_zoom * _config.zoomStepFactor);
  }

  void zoomOut() {
    setZoom(_zoom / _config.zoomStepFactor);
  }

  void resetZoom() {
    _zoom = 1.0;
    final current = currentImage;
    if (current != null) {
      _zoomById[current.id] = 1.0;
    }
    _transformVersion++;
    notifyListeners();
  }

  void setZoom(double value) {
    final clamped = value.clamp(_config.minZoom, _config.maxZoom);
    if ((clamped - _zoom).abs() < 0.0005 && _transformVersion > 0) return;
    _zoom = clamped;
    final current = currentImage;
    if (current != null) {
      _zoomById[current.id] = clamped;
    }
    _transformVersion++;
    notifyListeners();
  }

  /// Updates [_zoom] from an active pinch/wheel gesture without triggering
  /// a programmatic matrix override in [AdwImageCanvas].
  void syncZoomFromGesture(double value) {
    final clamped = value.clamp(_config.minZoom, _config.maxZoom);
    if ((clamped - _zoom).abs() < 0.0005) return;
    _zoom = clamped;
    final current = currentImage;
    if (current != null) {
      _zoomById[current.id] = clamped;
    }
    notifyListeners();
  }

  void rotateClockwise() {
    _quarterTurns++;
    final current = currentImage;
    if (current != null) {
      _quarterTurnsById[current.id] = _quarterTurns;
    }
    notifyListeners();
  }

  void rotateCounterClockwise() {
    _quarterTurns--;
    final current = currentImage;
    if (current != null) {
      _quarterTurnsById[current.id] = _quarterTurns;
    }
    notifyListeners();
  }

  void toggleControls() {
    setShowControls(!_showControls);
  }

  void setShowControls(bool visible) {
    if (_showControls == visible) return;
    _showControls = visible;
    notifyListeners();
  }

  void toggleProperties() {
    setShowProperties(!_showProperties);
  }

  void setShowProperties(bool visible) {
    if (_showProperties == visible) return;
    _showProperties = visible;
    notifyListeners();
  }

  void toggleFullscreen() {
    setFullscreen(!_isFullscreen);
  }

  void setFullscreen(bool value) {
    if (_isFullscreen == value) return;
    _isFullscreen = value;
    onFullscreenChanged?.call(value);
    notifyListeners();
  }

  void setResolvedImageSize(Size? size) {
    if (_resolvedImageSize == size) return;
    _resolvedImageSize = size;
    notifyListeners();
  }

  void setError(String? message) {
    if (_errorMessage == message) return;
    _errorMessage = message;
    notifyListeners();
  }

  Future<void> openImagesFromPortal({String? title}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final picked = await backend.openImages(title: title);
      if (picked.isEmpty) {
        _isLoading = false;
        notifyListeners();
        return;
      }
      if (picked.length == 1 &&
          _config.loadSiblingImages &&
          picked.first.path != null) {
        final targetPath = picked.first.path!;
        final siblings = await backend.listSiblingImages(targetPath);
        if (siblings.isNotEmpty) {
          final targetIndex = siblings.indexWhere((e) => e.path == targetPath);
          setImages(
            siblings,
            initialIndex: targetIndex >= 0 ? targetIndex : 0,
          );
          _isLoading = false;
          notifyListeners();
          return;
        }
      }
      setImages(picked, initialIndex: 0);
    } catch (e) {
      _errorMessage = 'Failed to open image: $e';
      onToast?.call('Failed to open image');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> openImagePaths(List<String> paths) async {
    final supported = paths.where(isSupportedImagePath).toList();
    if (supported.isEmpty) {
      onToast?.call('No supported image files found');
      return;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      if (supported.length == 1 && _config.loadSiblingImages) {
        final targetPath = supported.first;
        final siblings = await backend.listSiblingImages(targetPath);
        if (siblings.isNotEmpty) {
          final targetIndex = siblings.indexWhere((e) => e.path == targetPath);
          setImages(
            siblings,
            initialIndex: targetIndex >= 0 ? targetIndex : 0,
          );
          _isLoading = false;
          notifyListeners();
          return;
        }
      }

      final loaded = <AdwImageItem>[];
      for (final path in supported) {
        final item = await backend.loadFromPath(path);
        if (item != null) loaded.add(item);
      }
      if (loaded.isNotEmpty) {
        setImages(loaded, initialIndex: 0);
      }
    } catch (e) {
      _errorMessage = 'Failed to load image: $e';
      onToast?.call('Failed to load image');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _restoreCurrentImageTransform() {
    final current = currentImage;
    _zoom = current != null ? zoomFor(current.id) : 1.0;
    _quarterTurns = current != null ? quarterTurnsFor(current.id) : 0;
    _resolvedImageSize = null;
    _errorMessage = null;
    _transformVersion++;
  }
}
