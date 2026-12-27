import 'dart:convert';
import 'dart:io';

import '../../adw_portal.dart';
import 'adw_text_editor_backend.dart';

/// Native filesystem + [AdwPortal] backend for [AdwTextEditorView].
class AdwLocalTextEditorBackend implements AdwTextEditorBackend {
  const AdwLocalTextEditorBackend();

  @override
  Future<AdwTextDocumentData?> openDocument({String? title}) async {
    final result = await AdwPortal.openFiles(
      title: title ?? 'Open File',
      multiple: false,
    );
    if (!result.isGranted) return null;
    final paths = result.value;
    if (paths == null || paths.isEmpty) return null;
    return readPath(paths.first);
  }

  static int _lastSeparatorIndex(String path) {
    final slash = path.lastIndexOf('/');
    final backslash = path.lastIndexOf('\\');
    return slash > backslash ? slash : backslash;
  }

  @override
  Future<AdwTextDocumentData> readPath(String path) async {
    final file = File(path);
    final content = await file.readAsString();

    if (Platform.isAndroid) {
      final infoRes = await AdwPortal.getFileInfo(path);
      final info = infoRes.isGranted ? infoRes.value : null;
      if (info != null) {
        final displayPath = info['displayPath'] ?? path;
        final idx = _lastSeparatorIndex(displayPath);
        final title = idx >= 0
            ? displayPath.substring(idx + 1)
            : (info['displayName'] ?? displayPath);
        final subtitle =
            idx > 0 ? displayPath.substring(0, idx) : 'Device Storage';
        return AdwTextDocumentData(
          path: info['uri'] ?? path,
          title: title.isEmpty ? 'Untitled Document' : title,
          subtitle: subtitle,
          content: content,
        );
      }
    }

    final idx = _lastSeparatorIndex(path);
    final title = idx >= 0 ? path.substring(idx + 1) : path;
    final subtitle = idx > 0 ? path.substring(0, idx) : null;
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
    if (existingPath != null && existingPath.isNotEmpty) {
      if (existingPath.startsWith('content://')) {
        final res = await AdwPortal.writeUriBytes(
          uri: existingPath,
          bytes: utf8.encode(content),
        );
        return res.isGranted && (res.value ?? false) ? existingPath : null;
      }
      await File(existingPath).writeAsString(content);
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
    final result = await AdwPortal.saveFile(
      title: 'Save File',
      currentName: suggestedName,
    );
    if (!result.isGranted) return null;
    final path = result.value;
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('content://')) {
      final res = await AdwPortal.writeUriBytes(
        uri: path,
        bytes: utf8.encode(content),
      );
      return res.isGranted && (res.value ?? false) ? path : null;
    }
    await File(path).writeAsString(content);
    return path;
  }
}

AdwTextEditorBackend createDefaultTextEditorBackend() =>
    const AdwLocalTextEditorBackend();
