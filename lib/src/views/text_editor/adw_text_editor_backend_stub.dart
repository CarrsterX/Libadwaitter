import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../adw_portal.dart';
import 'adw_text_editor_backend.dart';

/// In-memory [AdwTextEditorBackend] for Web, sandboxed demos, and unit tests.
class AdwMemoryTextEditorBackend implements AdwTextEditorBackend {
  final Map<String, String> files;

  /// Optional queued path returned by [openDocument] in tests.
  String? nextOpenPath;

  /// Optional queued path returned by [saveDocumentAs] in tests.
  String? nextSavePath;

  AdwMemoryTextEditorBackend({
    Map<String, String>? initialFiles,
    this.nextOpenPath,
    this.nextSavePath,
  }) : files = Map<String, String>.from(initialFiles ?? const {});

  @override
  Future<AdwTextDocumentData?> openDocument({String? title}) async {
    final queued = nextOpenPath;
    if (queued != null) {
      nextOpenPath = null;
      return readPath(queued);
    }
    if (kIsWeb) {
      final result = await AdwPortal.openFiles(
        title: title ?? 'Open File',
        multiple: false,
      );
      if (!result.isGranted) return null;
      final paths = result.value;
      if (paths == null || paths.isEmpty) return null;
      final path = paths.first;
      final fileName = AdwPortal.webFileNameFor(path) ?? 'Opened Document';
      final content =
          await AdwPortal.readWebTextFile(path) ?? files[path] ?? '';
      files[path] = content;
      return AdwTextDocumentData(
        path: path,
        title: fileName,
        subtitle: 'Web File',
        content: content,
      );
    }
    return null;
  }

  @override
  Future<AdwTextDocumentData> readPath(String path) async {
    final content = files[path] ?? '';
    final idx = path.lastIndexOf('/');
    final title = idx >= 0 ? path.substring(idx + 1) : path;
    final subtitle = idx > 0 ? path.substring(0, idx) : 'Memory';
    return AdwTextDocumentData(
      path: path,
      title: title.isEmpty ? 'Untitled Document' : title,
      subtitle: subtitle,
      content: content,
    );
  }

  @override
  Future<String?> saveDocument({
    required String content,
    String? existingPath,
    required String suggestedName,
  }) async {
    if (kIsWeb) {
      return saveDocumentAs(
        content: content,
        suggestedName: suggestedName,
      );
    }
    if (existingPath != null && existingPath.isNotEmpty) {
      files[existingPath] = content;
      return existingPath;
    }
    return saveDocumentAs(
      content: content,
      suggestedName: suggestedName,
    );
  }

  @override
  Future<String?> saveDocumentAs({
    required String content,
    required String suggestedName,
  }) async {
    if (kIsWeb) {
      final result = await AdwPortal.saveFileBytes(
        fileName: suggestedName,
        bytes: utf8.encode(content),
        mimeType: 'text/plain',
      );
      if (!result.isGranted) return null;
      files[suggestedName] = content;
      return suggestedName;
    }
    final target = nextSavePath ?? '/memory/$suggestedName';
    nextSavePath = null;
    files[target] = content;
    return target;
  }
}

AdwTextEditorBackend createDefaultTextEditorBackend() =>
    AdwMemoryTextEditorBackend();
