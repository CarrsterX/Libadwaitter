import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_file_backend_stub.dart'
    if (dart.library.io) 'adw_file_backend_io.dart' as impl;
import 'adw_file_entry.dart';

/// Abstract filesystem backend used by [AdwFileView].
abstract class AdwFileBackend {
  bool get isVirtual;
  String get pathSeparator;
  String get homePath;
  String get homeLabel;

  Future<List<AdwFileEntry>> listDirectory(String path);
  Stream<void> watchDirectory(String path);
  Future<int?> countDirectoryItems(String path);
  Future<bool> directoryExists(String path);
  String? parentPath(String path);
  List<AdwFilePlace> getQuickPlaces();
  List<AdwPathSegment> buildBreadcrumbs(
    String path,
    Widget Function(String path, bool isHome) iconBuilder,
  );

  Future<void> createFolder(String parentPath, String name);
  Future<void> renameEntry(String oldPath, String newName);
  Future<void> deleteEntry(AdwFileEntry entry);

  /// Moves [entry] to the OS trash/recycle bin when supported.
  ///
  /// Returns `true` if moved to trash, or `false` if the platform or path
  /// does not support trash (e.g., Android, Web, or Windows UNC/WSL paths).
  Future<bool> moveToTrash(AdwFileEntry entry);

  /// Restores [entry] from the OS trash/recycle bin to its original location.
  ///
  /// Returns `true` if restored successfully, or `false` if unsupported or
  /// the original location could not be determined.
  Future<bool> restoreFromTrash(AdwFileEntry entry);

  /// Returns `true` when the OS trash/recycle bin currently contains items.
  Future<bool> hasTrashItems();

  /// Permanently deletes all items inside the OS trash/recycle bin.
  Future<bool> emptyTrash();
  Future<int> importExternalPaths(
    List<String> sourcePaths,
    String destinationDir,
  );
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
AdwFileBackend createAdwPlatformFileBackend() => impl.createBackend();

/// Creates an in-memory virtual filesystem backend (used on Web or as fallback).
AdwFileBackend createAdwMemoryFileBackend() => impl.createVirtualBackend();
