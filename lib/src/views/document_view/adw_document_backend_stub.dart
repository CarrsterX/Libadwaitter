import 'package:flutter/foundation.dart' show kIsWeb;

import '../../adw_portal.dart';
import 'adw_document_backend.dart';
import 'adw_document_item.dart';

/// In-memory [AdwDocumentBackend] for Web, sandboxed demos, and unit tests.
class AdwMemoryDocumentBackend implements AdwDocumentBackend {
  final Map<String, String> files;
  String? nextOpenPath;

  AdwMemoryDocumentBackend({
    Map<String, String>? initialFiles,
    this.nextOpenPath,
  }) : files = Map<String, String>.from(initialFiles ?? const {});

  @override
  Future<AdwDocumentItem?> openDocument({
    String? title,
    Set<String> allowedExtensions = const {
      '.md',
      '.markdown',
      '.mdown',
      '.mkd'
    },
  }) async {
    final queued = nextOpenPath;
    if (queued != null) {
      nextOpenPath = null;
      return readPath(queued, allowedExtensions: allowedExtensions);
    }
    if (kIsWeb) {
      final result = await AdwPortal.openFiles(
        title: title ?? 'Open Document',
        multiple: false,
      );
      if (!result.isGranted) return null;
      final paths = result.value;
      if (paths == null || paths.isEmpty) return null;
      final path = paths.first;
      final fileName = AdwPortal.webFileNameFor(path) ?? path;
      if (!isAdwAllowedDocumentPath(fileName, allowedExtensions)) {
        await AdwPortal.readWebTextFile(path);
        throw AdwUnsupportedDocumentFormatException(fileName);
      }
      final content =
          await AdwPortal.readWebTextFile(path) ?? files[path] ?? '';
      files[path] = content;
      return AdwDocumentItem(
        id: path,
        title: fileName,
        subtitle: 'Web File',
        path: path,
        content: content,
      );
    }
    return null;
  }

  @override
  Future<AdwDocumentItem> readPath(
    String path, {
    Set<String> allowedExtensions = const {
      '.md',
      '.markdown',
      '.mdown',
      '.mkd'
    },
  }) async {
    if (!isAdwAllowedDocumentPath(path, allowedExtensions)) {
      throw AdwUnsupportedDocumentFormatException(path);
    }
    final content = files[path] ?? '';
    final idx = path.lastIndexOf('/');
    final title = idx >= 0 ? path.substring(idx + 1) : path;
    final subtitle = idx > 0 ? path.substring(0, idx) : 'Memory';
    return AdwDocumentItem(
      id: path,
      title: title.isEmpty ? 'Untitled Document' : title,
      subtitle: subtitle,
      path: path,
      content: content,
    );
  }
}

AdwDocumentBackend createPlatformDocumentBackend() =>
    AdwMemoryDocumentBackend();
