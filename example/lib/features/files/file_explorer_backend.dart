import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import 'file_entry.dart';
import 'file_explorer_backend_stub.dart'
    if (dart.library.io) 'file_explorer_backend_io.dart' as impl;

/// Quick-access place entry shown in the File Explorer places menu.
class QuickPlace {
  final String label;
  final String path;
  final IconData icon;

  const QuickPlace({
    required this.label,
    required this.path,
    required this.icon,
  });
}

/// Abstract filesystem backend used by [FileExplorerPage].
abstract class FileExplorerBackend {
  bool get isVirtual;
  String get pathSeparator;
  String get homePath;
  String get homeLabel;

  Future<List<DemoFileEntry>> listDirectory(String path);
  Future<int?> countDirectoryItems(String path);
  Future<bool> directoryExists(String path);
  String? parentPath(String path);
  List<QuickPlace> getQuickPlaces();
  List<AdwPathSegment> buildBreadcrumbs(
    String path,
    Widget Function(String path, bool isHome) iconBuilder,
  );

  Future<void> createFolder(String parentPath, String name);
  Future<void> renameEntry(String oldPath, String newName);
  Future<void> deleteEntry(DemoFileEntry entry);
  Future<int> importExternalPaths(List<String> sourcePaths, String destinationDir);
  Future<int> movePaths(List<String> sourcePaths, String destinationDir);
  Future<String> createTextFile(
    String destinationDir,
    String baseName,
    String content,
  );
  Future<void> exportFileTo(String sourcePath, String destinationPath);
  Future<List<int>?> readFileBytes(String sourcePath);
}

/// Creates the native `dart:io` backend on desktop/mobile, or the virtual
/// in-memory backend on Web/WASM.
FileExplorerBackend createPlatformFileBackend() => impl.createBackend();

/// Creates an in-memory virtual filesystem backend (used on Web or as fallback).
FileExplorerBackend createVirtualFileBackend() => impl.createVirtualBackend();
