import 'dart:ffi';
import 'dart:io';

import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import 'file_entry.dart';
import 'file_explorer_backend.dart';
import 'file_explorer_backend_stub.dart' show VirtualFileExplorerBackend;

FileExplorerBackend createBackend() => IoFileExplorerBackend();
FileExplorerBackend createVirtualBackend() => VirtualFileExplorerBackend();

/// Native `dart:io` filesystem backend for Linux, Windows, macOS, Android, and iOS.
class IoFileExplorerBackend implements FileExplorerBackend {
  late final String _homePath = _resolveHomePath();

  @override
  bool get isVirtual => false;

  @override
  String get pathSeparator => Platform.pathSeparator;

  @override
  String get homePath => _homePath;

  @override
  String get homeLabel =>
      Platform.isAndroid ? 'Internal Storage' : 'Home';

  static String _resolveHomePath() {
    if (Platform.isWindows) {
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null && userProfile.isNotEmpty) {
        return _stripTrailingSeparator(userProfile, '\\');
      }
      final drive = Platform.environment['HOMEDRIVE'] ?? 'C:';
      final homePath = Platform.environment['HOMEPATH'] ?? '\\';
      return _stripTrailingSeparator('$drive$homePath', '\\');
    }

    if (Platform.isAndroid) {
      const candidates = [
        '/storage/emulated/0',
        '/sdcard',
        '/storage/sdcard0',
      ];
      for (final candidate in candidates) {
        try {
          if (Directory(candidate).existsSync()) {
            return candidate;
          }
        } catch (_) {}
      }
      return '/storage/emulated/0';
    }

    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      return _stripTrailingSeparator(home, '/');
    }
    return '/';
  }

  static String _stripTrailingSeparator(String path, String sep) {
    if (path.length <= 1) return path;
    if (Platform.isWindows && path.length == 3 && path.endsWith(':\\')) {
      return path;
    }
    var result = path;
    while (result.length > 1 && result.endsWith(sep)) {
      if (Platform.isWindows && result.length == 3 && result.endsWith(':\\')) {
        break;
      }
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  String _normalize(String rawPath) {
    var p = rawPath.trim();
    if (Platform.isWindows) {
      p = p.replaceAll('/', '\\');
    }
    return _stripTrailingSeparator(p, pathSeparator);
  }

  @override
  Future<bool> directoryExists(String path) async {
    try {
      return await Directory(_normalize(path)).exists();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<int?> countDirectoryItems(String path) async {
    try {
      return await Directory(_normalize(path)).list(followLinks: false).length;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<DemoFileEntry>> listDirectory(String path) async {
    final normalized = _normalize(path);
    final dir = Directory(normalized);
    final entities = await dir.list(followLinks: false).toList();
    final entries = <DemoFileEntry>[];

    for (final entity in entities) {
      final entityPath = entity.path;
      final name = _baseName(entityPath);
      if (name.isEmpty) continue;

      bool isDir = entity is Directory;
      bool isSymlink = entity is Link;
      int size = 0;
      DateTime? modified;

      try {
        final stat = await entity.stat();
        isDir = stat.type == FileSystemEntityType.directory;
        isSymlink = stat.type == FileSystemEntityType.link;
        size = isDir ? 0 : stat.size;
        modified = stat.modified;
      } catch (_) {}

      entries.add(
        DemoFileEntry(
          path: entityPath,
          name: name,
          isDirectory: isDir,
          sizeBytes: size,
          modified: modified,
          isHidden: name.startsWith('.') ||
              _Win32FileAttributes.isHiddenOrSystem(entityPath),
          isSymlink: isSymlink,
        ),
      );
    }

    return entries;
  }

  String _baseName(String path) {
    final normalized = _stripTrailingSeparator(path, pathSeparator);
    final idx = normalized.lastIndexOf(pathSeparator);
    if (idx == -1) return normalized;
    return normalized.substring(idx + 1);
  }

  @override
  String? parentPath(String path) {
    final normalized = _normalize(path);
    if (normalized == '/' ||
        (Platform.isWindows &&
            normalized.length == 3 &&
            normalized.endsWith(':\\'))) {
      return null;
    }
    final parent = Directory(normalized).parent.path;
    final normParent = _normalize(parent);
    if (normParent == normalized) return null;
    return normParent;
  }

  @override
  List<QuickPlace> getQuickPlaces() {
    final places = <QuickPlace>[
      QuickPlace(
        label: homeLabel,
        path: _homePath,
        icon: Platform.isAndroid
            ? AdwIcons.phone_symbolic
            : AdwIcons.user_home_symbolic,
      ),
    ];

    final candidates = Platform.isAndroid
        ? <(String, IconData)>[
            ('Download', AdwIcons.folder_download_symbolic),
            ('Documents', AdwIcons.folder_documents_symbolic),
            ('DCIM', AdwIcons.folder_pictures_symbolic),
            ('Pictures', AdwIcons.folder_pictures_symbolic),
            ('Music', AdwIcons.folder_music_symbolic),
            ('Movies', AdwIcons.folder_videos_symbolic),
          ]
        : <(String, IconData)>[
            ('Desktop', AdwIcons.user_desktop_symbolic),
            ('Documents', AdwIcons.folder_documents_symbolic),
            ('Downloads', AdwIcons.folder_download_symbolic),
            ('Music', AdwIcons.folder_music_symbolic),
            ('Pictures', AdwIcons.folder_pictures_symbolic),
            ('Videos', AdwIcons.folder_videos_symbolic),
          ];

    for (final (folderName, icon) in candidates) {
      final candidate = '$_homePath$pathSeparator$folderName';
      try {
        if (Directory(candidate).existsSync()) {
          places.add(QuickPlace(label: folderName, path: candidate, icon: icon));
        }
      } catch (_) {}
    }

    if (!Platform.isAndroid) {
      final rootPath = Platform.isWindows
          ? '${_homePath.substring(0, 2)}\\'
          : '/';
      places.add(
        QuickPlace(
          label: Platform.isWindows ? 'Local Disk' : 'File System',
          path: rootPath,
          icon: AdwIcons.drive_harddisk_symbolic,
        ),
      );
    }

    return places;
  }

  @override
  List<AdwPathSegment> buildBreadcrumbs(
    String path,
    Widget Function(String path, bool isHome) iconBuilder,
  ) {
    final normalized = _normalize(path);
    final segments = <AdwPathSegment>[];

    final bool underHome = normalized == _homePath ||
        normalized.startsWith('$_homePath$pathSeparator');

    if (underHome) {
      segments.add(
        AdwPathSegment(
          label: homeLabel,
          value: _homePath,
          icon: iconBuilder(_homePath, true),
          isRoot: true,
        ),
      );
      if (normalized.length > _homePath.length) {
        final rest = normalized.substring(_homePath.length + 1);
        final parts = rest.split(pathSeparator).where((p) => p.isNotEmpty);
        var current = _homePath;
        for (final part in parts) {
          current = '$current$pathSeparator$part';
          segments.add(AdwPathSegment(label: part, value: current));
        }
      }
      return segments;
    }

    if (Platform.isWindows) {
      final parts = normalized.split('\\').where((p) => p.isNotEmpty).toList();
      if (parts.isEmpty) {
        return [
          AdwPathSegment(
            label: 'C:\\',
            value: 'C:\\',
            icon: iconBuilder('C:\\', false),
            isRoot: true,
          ),
        ];
      }
      final driveRoot = '${parts.first}\\';
      segments.add(
        AdwPathSegment(
          label: driveRoot,
          value: driveRoot,
          icon: iconBuilder(driveRoot, false),
          isRoot: true,
        ),
      );
      var current = parts.first;
      for (int i = 1; i < parts.length; i++) {
        current = '$current\\${parts[i]}';
        segments.add(AdwPathSegment(label: parts[i], value: current));
      }
      return segments;
    }

    segments.add(
      AdwPathSegment(
        label: '/',
        value: '/',
        icon: iconBuilder('/', false),
        isRoot: true,
      ),
    );
    final parts = normalized.split('/').where((p) => p.isNotEmpty);
    var current = '';
    for (final part in parts) {
      current = '$current/$part';
      segments.add(AdwPathSegment(label: part, value: current));
    }
    return segments;
  }

  @override
  Future<void> createFolder(String parentPath, String name) async {
    final target = '${_normalize(parentPath)}$pathSeparator$name';
    await Directory(target).create();
  }

  @override
  Future<void> renameEntry(String oldPath, String newName) async {
    final normalized = _normalize(oldPath);
    final parent = parentPath(normalized);
    final newPath = parent == null
        ? newName
        : (parent == '/' ? '/$newName' : '$parent$pathSeparator$newName');
    final type = FileSystemEntity.typeSync(normalized, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      await Directory(normalized).rename(newPath);
    } else if (type == FileSystemEntityType.link) {
      await Link(normalized).rename(newPath);
    } else {
      await File(normalized).rename(newPath);
    }
  }

  @override
  Future<void> deleteEntry(DemoFileEntry entry) async {
    if (entry.isDirectory) {
      await Directory(entry.path).delete(recursive: true);
    } else if (entry.isSymlink) {
      await Link(entry.path).delete();
    } else {
      await File(entry.path).delete();
    }
  }

  @override
  Future<int> importExternalPaths(
    List<String> sourcePaths,
    String destinationDir,
  ) async {
    final normalizedDest = _normalize(destinationDir);
    int imported = 0;
    for (final rawSource in sourcePaths) {
      var source = rawSource.trim();
      if (source.isEmpty) continue;
      if (source.startsWith('file://')) {
        final uri = Uri.tryParse(source);
        if (uri != null) {
          try {
            source = uri.toFilePath();
          } catch (_) {}
        }
      }
      source = _normalize(source);
      final type = FileSystemEntity.typeSync(source, followLinks: false);
      if (type == FileSystemEntityType.notFound) continue;
      if (parentPath(source) == normalizedDest || source == normalizedDest) {
        continue;
      }
      if (type == FileSystemEntityType.directory &&
          normalizedDest.startsWith('$source$pathSeparator')) {
        continue;
      }

      final name = _baseName(source);
      if (name.isEmpty) continue;
      final destPath = _uniqueDestinationPath(normalizedDest, name);
      if (type == FileSystemEntityType.directory) {
        await _copyDirectory(Directory(source), Directory(destPath));
      } else {
        await File(source).copy(destPath);
      }
      imported++;
    }
    return imported;
  }

  @override
  Future<int> movePaths(
    List<String> sourcePaths,
    String destinationDir,
  ) async {
    final normalizedDest = _normalize(destinationDir);
    int moved = 0;
    for (final rawSource in sourcePaths) {
      var source = rawSource.trim();
      if (source.isEmpty) continue;
      if (source.startsWith('file://')) {
        final uri = Uri.tryParse(source);
        if (uri != null) {
          try {
            source = uri.toFilePath();
          } catch (_) {}
        }
      }
      source = _normalize(source);
      final type = FileSystemEntity.typeSync(source, followLinks: false);
      if (type == FileSystemEntityType.notFound) continue;
      if (parentPath(source) == normalizedDest || source == normalizedDest) {
        continue;
      }
      if (type == FileSystemEntityType.directory &&
          normalizedDest.startsWith('$source$pathSeparator')) {
        continue;
      }

      final name = _baseName(source);
      if (name.isEmpty) continue;
      final destPath = _uniqueDestinationPath(normalizedDest, name);
      try {
        if (type == FileSystemEntityType.directory) {
          await Directory(source).rename(destPath);
        } else if (type == FileSystemEntityType.link) {
          await Link(source).rename(destPath);
        } else {
          await File(source).rename(destPath);
        }
      } on FileSystemException {
        if (type == FileSystemEntityType.directory) {
          await _copyDirectory(Directory(source), Directory(destPath));
          await Directory(source).delete(recursive: true);
        } else {
          await File(source).copy(destPath);
          await File(source).delete();
        }
      }
      moved++;
    }
    return moved;
  }

  @override
  Future<String> createTextFile(
    String destinationDir,
    String baseName,
    String content,
  ) async {
    final normalizedDest = _normalize(destinationDir);
    final destPath = _uniqueDestinationPath(normalizedDest, baseName);
    await File(destPath).writeAsString(content);
    return _baseName(destPath);
  }

  @override
  Future<void> exportFileTo(String sourcePath, String destinationPath) async {
    await File(_normalize(sourcePath)).copy(_normalize(destinationPath));
  }

  @override
  Future<List<int>?> readFileBytes(String sourcePath) async {
    return File(_normalize(sourcePath)).readAsBytes();
  }

  String _uniqueDestinationPath(String destDir, String fileName) {
    final prefix = destDir == '/' ? '' : destDir;
    var candidate = '$prefix$pathSeparator$fileName';
    if (FileSystemEntity.typeSync(candidate, followLinks: false) ==
        FileSystemEntityType.notFound) {
      return candidate;
    }
    final dot = fileName.lastIndexOf('.');
    final stem = dot > 0 ? fileName.substring(0, dot) : fileName;
    final ext = dot > 0 ? fileName.substring(dot) : '';
    for (int i = 1; i < 1000; i++) {
      final suffix = i == 1 ? ' (copy)' : ' (copy $i)';
      candidate = '$prefix$pathSeparator$stem$suffix$ext';
      if (FileSystemEntity.typeSync(candidate, followLinks: false) ==
          FileSystemEntityType.notFound) {
        return candidate;
      }
    }
    return '$prefix$pathSeparator${DateTime.now().millisecondsSinceEpoch}_$fileName';
  }

  Future<void> _copyDirectory(Directory source, Directory target) async {
    await target.create(recursive: true);
    await for (final entity in source.list(followLinks: false)) {
      final name = _baseName(entity.path);
      final targetChildPath = '${target.path}$pathSeparator$name';
      if (entity is Directory) {
        await _copyDirectory(entity, Directory(targetChildPath));
      } else if (entity is File) {
        await entity.copy(targetChildPath);
      }
    }
  }
}

abstract final class _Win32FileAttributes {
  static const int _fileAttributeHidden = 0x02;
  static const int _fileAttributeSystem = 0x04;
  static const int _invalidFileAttributes = 0xFFFFFFFF;

  static DynamicLibrary? _kernel32;
  static int Function(Pointer<Uint16>)? _getFileAttributesW;
  static Pointer<Void> Function()? _getProcessHeap;
  static Pointer<Uint16> Function(Pointer<Void>, int, int)? _heapAlloc;
  static int Function(Pointer<Void>, int, Pointer<Uint16>)? _heapFree;
  static bool _initialized = false;

  static void _ensureInitialized() {
    if (_initialized) return;
    _initialized = true;
    if (!Platform.isWindows) return;
    try {
      final lib = DynamicLibrary.open('kernel32.dll');
      _kernel32 = lib;
      _getFileAttributesW = lib.lookupFunction<Uint32 Function(Pointer<Uint16>),
          int Function(Pointer<Uint16>)>('GetFileAttributesW');
      _getProcessHeap = lib.lookupFunction<Pointer<Void> Function(),
          Pointer<Void> Function()>('GetProcessHeap');
      _heapAlloc = lib.lookupFunction<
          Pointer<Uint16> Function(Pointer<Void>, Uint32, IntPtr),
          Pointer<Uint16> Function(Pointer<Void>, int, int)>('HeapAlloc');
      _heapFree = lib.lookupFunction<
          Int32 Function(Pointer<Void>, Uint32, Pointer<Uint16>),
          int Function(Pointer<Void>, int, Pointer<Uint16>)>('HeapFree');
    } catch (_) {
      _kernel32 = null;
    }
  }

  static bool isHiddenOrSystem(String path) {
    if (!Platform.isWindows) return false;
    _ensureInitialized();
    final getAttrs = _getFileAttributesW;
    final getHeap = _getProcessHeap;
    final alloc = _heapAlloc;
    final free = _heapFree;
    if (_kernel32 == null ||
        getAttrs == null ||
        getHeap == null ||
        alloc == null ||
        free == null) {
      return false;
    }

    final units = path.codeUnits;
    final heap = getHeap();
    final ptr = alloc(heap, 0, (units.length + 1) * 2);
    if (ptr == nullptr) return false;

    try {
      final buf = ptr.asTypedList(units.length + 1);
      for (var i = 0; i < units.length; i++) {
        buf[i] = units[i];
      }
      buf[units.length] = 0;

      final attrs = getAttrs(ptr);
      if (attrs == _invalidFileAttributes) return false;
      return (attrs & (_fileAttributeHidden | _fileAttributeSystem)) != 0;
    } finally {
      free(heap, 0, ptr);
    }
  }
}
