import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../adw_portal.dart';
import 'adw_image_item.dart';
import 'adw_image_viewer_backend.dart';

/// Native filesystem + [AdwPortal] backend for [AdwImageViewer].
class AdwLocalImageViewerBackend implements AdwImageViewerBackend {
  const AdwLocalImageViewerBackend();

  @override
  Future<List<AdwImageItem>> openImages({
    String? title,
    bool multiple = true,
  }) async {
    final result = await AdwPortal.openFiles(
      title: title ?? 'Open Image',
      multiple: multiple,
    );
    if (!result.isGranted) return const [];
    final paths = result.value;
    if (paths == null || paths.isEmpty) return const [];

    final items = <AdwImageItem>[];
    for (final path in paths) {
      final item = await loadFromPath(path);
      if (item != null) items.add(item);
    }
    return items;
  }

  @override
  Future<AdwImageItem?> loadFromPath(String path) async {
    final file = File(path);
    if (!await file.exists()) return null;
    final stat = await file.stat();
    final sep = Platform.pathSeparator;
    final idx = path.lastIndexOf(sep);
    final title = idx >= 0 ? path.substring(idx + 1) : path;
    final ext = _extensionOf(title);
    return AdwImageItem(
      id: path,
      title: title.isEmpty ? 'Image' : title,
      path: path,
      imageProvider: FileImage(file),
      fileSizeBytes: stat.size,
      mimeType: _mimeTypeForExtension(ext),
    );
  }

  @override
  Future<List<AdwImageItem>> listSiblingImages(String path) async {
    final file = File(path);
    final parent = file.parent;
    List<FileSystemEntity> entities;
    try {
      if (!await parent.exists()) {
        final single = await loadFromPath(path);
        return single == null ? const [] : [single];
      }
      entities = await parent.list(followLinks: false).toList();
    } catch (_) {
      final single = await loadFromPath(path);
      return single == null ? const [] : [single];
    }

    final imageFiles = <File>[];
    for (final entity in entities) {
      if (!isSupportedImagePath(entity.path)) continue;
      if (entity is File) {
        imageFiles.add(entity);
      } else if (entity is Link) {
        try {
          final targetStat = await FileStat.stat(entity.path);
          if (targetStat.type == FileSystemEntityType.file) {
            imageFiles.add(File(entity.path));
          }
        } catch (_) {
          // Ignore broken or inaccessible symlinks.
        }
      }
    }
    if (!imageFiles.any((f) => f.path == path) && await file.exists()) {
      imageFiles.add(file);
    }
    imageFiles.sort(
      (a, b) => _basename(a.path)
          .toLowerCase()
          .compareTo(_basename(b.path).toLowerCase()),
    );

    final items = <AdwImageItem>[];
    for (final img in imageFiles) {
      final item = await loadFromPath(img.path);
      if (item != null) items.add(item);
    }
    return items;
  }

  static String _basename(String path) {
    final sep = Platform.pathSeparator;
    final idx = path.lastIndexOf(sep);
    return idx >= 0 ? path.substring(idx + 1) : path;
  }

  static String _extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  static String? _mimeTypeForExtension(String ext) {
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'bmp':
        return 'image/bmp';
      case 'wbmp':
        return 'image/vnd.wap.wbmp';
      default:
        return null;
    }
  }
}

AdwImageViewerBackend createDefaultImageViewerBackend() =>
    const AdwLocalImageViewerBackend();
