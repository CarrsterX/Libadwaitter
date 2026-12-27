import 'dart:io';

/// Writes [content] to a readable `example.txt` file inside a private
/// app-scoped temp directory so external apps can receive it via native
/// Drag & Drop without colliding with shared files in `/tmp` or `%TEMP%`.
Future<String?> materializeExampleAssetFile(String content) async {
  try {
    final dir = await Directory.systemTemp.createTemp('adwaitter_demo_dnd_');
    final file = File('${dir.path}${Platform.pathSeparator}example.txt');
    await file.writeAsString(content);
    return file.path;
  } catch (_) {
    return null;
  }
}

/// Removes the private temporary directory created by
/// [materializeExampleAssetFile].
Future<void> cleanupExampleAssetFile(String? filePath) async {
  if (filePath == null || filePath.isEmpty) return;
  try {
    final dir = File(filePath).parent;
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  } catch (_) {}
}
