import 'dart:convert';
import 'dart:io';

import '../../adw_portal.dart';
import 'adw_document_backend.dart';
import 'adw_document_item.dart';

/// Native filesystem + [AdwPortal] backend for [AdwDocumentView].
class AdwLocalDocumentBackend implements AdwDocumentBackend {
  const AdwLocalDocumentBackend();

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
    final result = await AdwPortal.openFiles(
      title: title ?? 'Open Document',
      multiple: false,
    );
    if (!result.isGranted) return null;
    final paths = result.value;
    if (paths == null || paths.isEmpty) return null;
    return readPath(paths.first, allowedExtensions: allowedExtensions);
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

    final file = File(path);
    final bytes = await file.readAsBytes();
    final String decoded;
    try {
      decoded = utf8.decode(bytes);
    } on FormatException {
      throw AdwUnsupportedDocumentFormatException(path);
    }

    final sep = Platform.pathSeparator;
    final idx = path.lastIndexOf(sep);
    final title = idx >= 0 ? path.substring(idx + 1) : path;
    final subtitle = idx > 0 ? path.substring(0, idx) : null;

    return AdwDocumentItem(
      id: path,
      title: title.isEmpty ? 'Untitled Document' : title,
      subtitle: subtitle,
      path: path,
      content: decoded,
    );
  }
}

AdwDocumentBackend createPlatformDocumentBackend() =>
    const AdwLocalDocumentBackend();
