import 'dart:io';

import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_file_backend.dart';
import 'adw_file_backend_stub.dart' show AdwMemoryFileBackend;
import 'adw_file_entry.dart';

AdwFileBackend createBackend() => AdwLocalFileBackend();
AdwFileBackend createVirtualBackend() => AdwMemoryFileBackend();

/// Native `dart:io` filesystem backend for Linux, Windows, macOS, and Android.
class AdwLocalFileBackend implements AdwFileBackend {
  @override
  bool get isVirtual => false;

  @override
  String get pathSeparator => Platform.pathSeparator;

  @override
  String get homePath {
    if (Platform.isWindows) {
      return _normalize(
        Platform.environment['USERPROFILE'] ??
            Platform.environment['HOME'] ??
            Directory.current.path,
      );
    }
    if (Platform.isAndroid) {
      const storageRoot = '/storage/emulated/0';
      if (Directory(storageRoot).existsSync()) {
        return storageRoot;
      }
      return '/sdcard';
    }
    return _normalize(
      Platform.environment['HOME'] ?? Directory.current.path,
    );
  }

  @override
  String get homeLabel => Platform.isAndroid ? 'Internal Storage' : 'Home';

  String _normalize(String path) {
    if (path.isEmpty) return homePath;
    if (Platform.isWindows) {
      if (RegExp(r'^[A-Za-z]:\\?$').hasMatch(path)) {
        return '${path.substring(0, 2)}\\';
      }
      var p = path.replaceAll('/', '\\');
      while (p.length > 3 && p.endsWith('\\')) {
        p = p.substring(0, p.length - 1);
      }
      return p;
    }
    if (path == '/') return '/';
    var p = path;
    while (p.length > 1 && p.endsWith('/')) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }

  String _baseName(String path) {
    final sep = pathSeparator;
    final trimmed = _normalize(path);
    final idx = trimmed.lastIndexOf(sep);
    if (idx == -1) return trimmed;
    final sub = trimmed.substring(idx + 1);
    return sub.isEmpty ? trimmed : sub;
  }

  bool _isHiddenEntry(String path, String name) {
    if (name.startsWith('.')) return true;
    if (Platform.isWindows) {
      return _Win32FileAttributes.isHidden(path);
    }
    return false;
  }

  @override
  Stream<void> watchDirectory(String path) {
    if (Platform.isAndroid || !FileSystemEntity.isWatchSupported) {
      return const Stream<void>.empty();
    }
    try {
      final dir = Directory(_normalize(path));
      if (!dir.existsSync()) return const Stream<void>.empty();
      return dir.watch(events: FileSystemEvent.all).map((_) {});
    } catch (_) {
      return const Stream<void>.empty();
    }
  }

  @override
  Future<List<AdwFileEntry>> listDirectory(String path) async {
    final dir = Directory(_normalize(path));
    final result = <AdwFileEntry>[];
    await for (final entity in dir.list(followLinks: false)) {
      final entityPath = entity.path;
      final name = _baseName(entityPath);
      if (name.isEmpty) continue;
      final isLink = entity is Link;
      bool isDir = entity is Directory;
      int size = 0;
      DateTime? modified;
      try {
        final stat = await entity.stat();
        if (isLink) {
          isDir = stat.type == FileSystemEntityType.directory;
        }
        if (!isDir) {
          size = stat.size;
        }
        modified = stat.modified;
      } catch (_) {}

      result.add(
        AdwFileEntry(
          path: entityPath,
          name: name,
          isDirectory: isDir,
          sizeBytes: size,
          modified: modified,
          isHidden: _isHiddenEntry(entityPath, name),
          isSymlink: isLink,
        ),
      );
    }
    return result;
  }

  @override
  Future<int?> countDirectoryItems(String path) async {
    try {
      int count = 0;
      await for (final _
          in Directory(_normalize(path)).list(followLinks: false)) {
        count++;
      }
      return count;
    } catch (_) {
      return null;
    }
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
  String? parentPath(String path) {
    final norm = _normalize(path);
    if (Platform.isWindows) {
      if (RegExp(r'^[A-Za-z]:\\$').hasMatch(norm)) return null;
      final idx = norm.lastIndexOf('\\');
      if (idx == -1) return null;
      if (idx == 2 && norm[1] == ':') return '${norm.substring(0, 2)}\\';
      return norm.substring(0, idx);
    }
    if (norm == '/') return null;
    final idx = norm.lastIndexOf('/');
    if (idx <= 0) return '/';
    return norm.substring(0, idx);
  }

  @override
  List<AdwFilePlace> getQuickPlaces() {
    final home = homePath;
    final sep = pathSeparator;
    final places = <AdwFilePlace>[
      AdwFilePlace(
        label: homeLabel,
        path: home,
        kind: AdwFilePlaceKind.home,
      ),
    ];

    if (Platform.isLinux) {
      final xdgPlaces = _readLinuxXdgUserDirs(home);
      if (xdgPlaces.isNotEmpty) {
        places.addAll(xdgPlaces);
      } else {
        _addCandidatePlaces(places, home, sep, const [
          ('Desktop', 'Desktop', AdwFilePlaceKind.desktop),
          ('Documents', 'Documents', AdwFilePlaceKind.documents),
          ('Downloads', 'Downloads', AdwFilePlaceKind.downloads),
          ('Music', 'Music', AdwFilePlaceKind.music),
          ('Pictures', 'Pictures', AdwFilePlaceKind.pictures),
          ('Videos', 'Videos', AdwFilePlaceKind.videos),
        ]);
      }
    } else {
      final candidates = Platform.isAndroid
          ? <(String, String, AdwFilePlaceKind)>[
              ('Documents', 'Documents', AdwFilePlaceKind.documents),
              ('Downloads', 'Download', AdwFilePlaceKind.downloads),
              ('Music', 'Music', AdwFilePlaceKind.music),
              ('Pictures', 'Pictures', AdwFilePlaceKind.pictures),
              ('DCIM', 'DCIM', AdwFilePlaceKind.pictures),
              ('Movies', 'Movies', AdwFilePlaceKind.videos),
            ]
          : <(String, String, AdwFilePlaceKind)>[
              ('Desktop', 'Desktop', AdwFilePlaceKind.desktop),
              ('Documents', 'Documents', AdwFilePlaceKind.documents),
              ('Downloads', 'Downloads', AdwFilePlaceKind.downloads),
              ('Music', 'Music', AdwFilePlaceKind.music),
              ('Pictures', 'Pictures', AdwFilePlaceKind.pictures),
              ('Videos', 'Videos', AdwFilePlaceKind.videos),
            ];
      _addCandidatePlaces(places, home, sep, candidates);
    }

    if (!Platform.isAndroid && !Platform.isWindows) {
      places.add(
        const AdwFilePlace(
          label: 'Computer',
          path: '/',
          kind: AdwFilePlaceKind.drive,
        ),
      );
    } else if (Platform.isWindows) {
      final drive = home.length >= 3 ? home.substring(0, 3) : 'C:\\';
      places.add(
        AdwFilePlace(
          label: 'Local Disk ($drive)',
          path: drive,
          kind: AdwFilePlaceKind.drive,
        ),
      );
    }
    return places;
  }

  void _addCandidatePlaces(
    List<AdwFilePlace> places,
    String home,
    String sep,
    List<(String, String, AdwFilePlaceKind)> candidates,
  ) {
    for (final (label, sub, kind) in candidates) {
      final candidatePath = '$home$sep$sub';
      if (Directory(candidatePath).existsSync()) {
        places.add(
          AdwFilePlace(label: label, path: candidatePath, kind: kind),
        );
      }
    }
  }

  List<AdwFilePlace> _readLinuxXdgUserDirs(String home) {
    final configHome =
        Platform.environment['XDG_CONFIG_HOME'] ?? '$home/.config';
    final file = File('$configHome/user-dirs.dirs');
    if (!file.existsSync()) return const [];
    try {
      const mapping = <String, AdwFilePlaceKind>{
        'XDG_DESKTOP_DIR': AdwFilePlaceKind.desktop,
        'XDG_DOCUMENTS_DIR': AdwFilePlaceKind.documents,
        'XDG_DOWNLOAD_DIR': AdwFilePlaceKind.downloads,
        'XDG_MUSIC_DIR': AdwFilePlaceKind.music,
        'XDG_PICTURES_DIR': AdwFilePlaceKind.pictures,
        'XDG_VIDEOS_DIR': AdwFilePlaceKind.videos,
      };
      final result = <AdwFilePlace>[];
      final seen = <String>{};
      for (final rawLine in file.readAsLinesSync()) {
        final line = rawLine.trim();
        if (line.isEmpty || line.startsWith('#')) continue;
        final eq = line.indexOf('=');
        if (eq <= 0) continue;
        final key = line.substring(0, eq).trim();
        final kind = mapping[key];
        if (kind == null) continue;
        var val = line.substring(eq + 1).trim();
        if (val.length >= 2 &&
            ((val.startsWith('"') && val.endsWith('"')) ||
                (val.startsWith("'") && val.endsWith("'")))) {
          val = val.substring(1, val.length - 1);
        }
        val = val.replaceFirst(r'$HOME', home);
        final normalized = _normalize(val);
        if (normalized == home ||
            !seen.add(normalized) ||
            !Directory(normalized).existsSync()) {
          continue;
        }
        result.add(
          AdwFilePlace(
            label: _baseName(normalized),
            path: normalized,
            kind: kind,
          ),
        );
      }
      return result;
    } catch (_) {
      return const [];
    }
  }

  @override
  List<AdwPathSegment> buildBreadcrumbs(
    String path,
    Widget Function(String path, bool isHome) iconBuilder,
  ) {
    final norm = _normalize(path);
    final home = homePath;
    final sep = pathSeparator;

    bool isInsideHome = false;
    if (Platform.isWindows) {
      isInsideHome = norm.toLowerCase() == home.toLowerCase() ||
          norm.toLowerCase().startsWith('${home.toLowerCase()}$sep');
    } else {
      isInsideHome = norm == home || norm.startsWith('$home$sep');
    }

    if (isInsideHome) {
      final segments = <AdwPathSegment>[
        AdwPathSegment(
          label: homeLabel,
          value: home,
          isRoot: true,
          icon: iconBuilder(home, true),
        ),
      ];
      if (norm.length > home.length) {
        final rel = norm.substring(home.length + 1);
        var acc = home;
        for (final part in rel.split(sep).where((p) => p.isNotEmpty)) {
          acc = '$acc$sep$part';
          segments.add(AdwPathSegment(label: part, value: acc));
        }
      }
      return segments;
    }

    if (Platform.isWindows) {
      final parts = norm.split('\\').where((p) => p.isNotEmpty).toList();
      if (parts.isEmpty) {
        return [
          AdwPathSegment(
            label: 'C:\\',
            value: 'C:\\',
            isRoot: true,
            icon: iconBuilder('C:\\', false),
          ),
        ];
      }
      final root = '${parts.first}\\';
      final segments = <AdwPathSegment>[
        AdwPathSegment(
          label: root,
          value: root,
          isRoot: true,
          icon: iconBuilder(root, false),
        ),
      ];
      var acc = parts.first;
      for (int i = 1; i < parts.length; i++) {
        acc = '$acc\\${parts[i]}';
        segments.add(AdwPathSegment(label: parts[i], value: acc));
      }
      return segments;
    }

    final segments = <AdwPathSegment>[
      AdwPathSegment(
        label: 'Computer',
        value: '/',
        isRoot: true,
        icon: iconBuilder('/', false),
      ),
    ];
    var acc = '';
    for (final part in norm.split('/').where((p) => p.isNotEmpty)) {
      acc = '$acc/$part';
      segments.add(AdwPathSegment(label: part, value: acc));
    }
    return segments;
  }

  @override
  Future<void> createFolder(String parentDir, String name) async {
    final norm = _normalize(parentDir);
    final prefix = norm == '/' ? '' : norm;
    await Directory('$prefix$pathSeparator$name').create();
  }

  @override
  Future<void> renameEntry(String oldPath, String newName) async {
    final normOld = _normalize(oldPath);
    final parent = parentPath(normOld);
    if (parent == null) return;
    final prefix = parent == '/' ? '' : parent;
    final newPath = '$prefix$pathSeparator$newName';
    final type = FileSystemEntity.typeSync(normOld, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      await Directory(normOld).rename(newPath);
    } else if (type == FileSystemEntityType.link) {
      await Link(normOld).rename(newPath);
    } else {
      await File(normOld).rename(newPath);
    }
  }

  @override
  Future<void> deleteEntry(AdwFileEntry entry) async {
    final norm = _normalize(entry.path);
    if (entry.isSymlink) {
      await Link(norm).delete();
    } else if (entry.isDirectory) {
      await Directory(norm).delete(recursive: true);
    } else {
      await File(norm).delete();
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
          source = uri.toFilePath(windows: Platform.isWindows);
        }
      }
      final type = FileSystemEntity.typeSync(source, followLinks: false);
      if (type == FileSystemEntityType.notFound) continue;
      final name = _baseName(source);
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
          source = uri.toFilePath(windows: Platform.isWindows);
        }
      }
      source = _normalize(source);
      final type = FileSystemEntity.typeSync(source, followLinks: false);
      if (type == FileSystemEntityType.notFound) continue;

      final srcParent = parentPath(source);
      if (srcParent != null && srcParent == normalizedDest) continue;
      if (normalizedDest == source ||
          normalizedDest.startsWith('$source$pathSeparator')) {
        continue;
      }

      final name = _baseName(source);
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
      candidate = '$prefix$pathSeparator$stem ($i)$ext';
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
  static bool isHidden(String path) => false;
}
