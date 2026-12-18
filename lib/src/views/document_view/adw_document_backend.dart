import 'adw_document_backend_stub.dart'
    if (dart.library.io) 'adw_document_backend_io.dart' as platform;
import 'adw_document_item.dart';

export 'adw_document_backend_stub.dart' show AdwMemoryDocumentBackend;

/// Exception thrown when opening a file whose format is not supported by
/// [AdwDocumentView] (for example, non-Markdown or non-UTF-8 files).
class AdwUnsupportedDocumentFormatException implements Exception {
  final String path;
  const AdwUnsupportedDocumentFormatException(this.path);

  @override
  String toString() => 'AdwUnsupportedDocumentFormatException($path)';
}

/// Returns `true` when [path] matches one of [allowedExtensions]
/// (case-insensitive), or when [allowedExtensions] is empty.
bool isAdwAllowedDocumentPath(String path, Set<String> allowedExtensions) {
  if (allowedExtensions.isEmpty) return true;
  final lower = path.toLowerCase();
  return allowedExtensions.any((ext) => lower.endsWith(ext.toLowerCase()));
}

/// Abstract pluggable backend for opening Markdown/text documents in
/// [AdwDocumentView].
abstract class AdwDocumentBackend {
  Future<AdwDocumentItem?> openDocument({
    String? title,
    Set<String> allowedExtensions = const {
      '.md',
      '.markdown',
      '.mdown',
      '.mkd'
    },
  });

  Future<AdwDocumentItem> readPath(
    String path, {
    Set<String> allowedExtensions = const {
      '.md',
      '.markdown',
      '.mdown',
      '.mkd'
    },
  });
}

/// Creates the default platform [AdwDocumentBackend] (native filesystem +
/// [AdwPortal] on IO platforms, in-memory/Web portal on Web).
AdwDocumentBackend createAdwPlatformDocumentBackend() =>
    platform.createPlatformDocumentBackend();
