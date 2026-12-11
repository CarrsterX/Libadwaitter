import 'adw_text_editor_backend_stub.dart'
    if (dart.library.io) 'adw_text_editor_backend_io.dart' as impl;

export 'adw_text_editor_backend_stub.dart' show AdwMemoryTextEditorBackend;

/// Document payload returned by [AdwTextEditorBackend].
class AdwTextDocumentData {
  final String? path;
  final String title;
  final String? subtitle;
  final String content;

  const AdwTextDocumentData({
    this.path,
    required this.title,
    this.subtitle,
    required this.content,
  });
}

/// Pluggable storage backend for [AdwTextEditorView].
abstract class AdwTextEditorBackend {
  /// Opens a document via native file picker / portal. Returns `null` if cancelled.
  Future<AdwTextDocumentData?> openDocument({String? title});

  /// Reads a document directly from [path].
  Future<AdwTextDocumentData> readPath(String path);

  /// Saves [content] to [existingPath] if non-null, or prompts via Save As.
  /// Returns the saved path, or `null` if cancelled.
  Future<String?> saveDocument({
    required String content,
    String? existingPath,
    required String suggestedName,
  });

  /// Prompts for a destination path and saves [content].
  /// Returns the saved path, or `null` if cancelled.
  Future<String?> saveDocumentAs({
    required String content,
    required String suggestedName,
  });
}

/// Creates the default platform [AdwTextEditorBackend].
AdwTextEditorBackend createDefaultTextEditorBackend() =>
    impl.createDefaultTextEditorBackend();
