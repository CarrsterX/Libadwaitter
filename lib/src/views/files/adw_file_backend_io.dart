import 'dart:convert';
import 'dart:ffi' as ffi;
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
  static const String trashPath = 'trash:///';

  int? _cachedLinuxUid;

  String get _linuxTrashFilesDir {
    final dataHome = Platform.environment['XDG_DATA_HOME'];
    if (dataHome != null && dataHome.isNotEmpty) {
      return '$dataHome/Trash/files';
    }
    return '$homePath/.local/share/Trash/files';
  }

  int? _linuxUid() {
    if (!Platform.isLinux) return null;
    if (_cachedLinuxUid != null) return _cachedLinuxUid;
    try {
      for (final line in File('/proc/self/status').readAsLinesSync()) {
        if (line.startsWith('Uid:')) {
          final parts = line.substring(4).trim().split(RegExp(r'\s+'));
          if (parts.isNotEmpty) {
            _cachedLinuxUid = int.tryParse(parts.first);
            return _cachedLinuxUid;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  List<({String trashRoot, String filesDir, String baseDir})>
      _linuxTrashLocations() {
    final homeFiles = _normalize(_linuxTrashFilesDir);
    final homeRoot = Directory(homeFiles).parent.path;
    final results = <({String trashRoot, String filesDir, String baseDir})>[
      (trashRoot: homeRoot, filesDir: homeFiles, baseDir: homePath),
    ];
    final seenRoots = <String>{homeRoot};
    final uid = _linuxUid();
    if (uid == null) return results;
    try {
      const pseudoFs = {
        'proc',
        'sysfs',
        'tmpfs',
        'devtmpfs',
        'devpts',
        'cgroup',
        'cgroup2',
        'pstore',
        'securityfs',
        'debugfs',
        'tracefs',
        'configfs',
        'fusectl',
        'mqueue',
        'hugetlbfs',
        'autofs',
        'overlay',
        'squashfs',
        'efivarfs',
      };
      for (final line in File('/proc/mounts').readAsLinesSync()) {
        final parts = line.split(' ');
        if (parts.length < 3) continue;
        if (pseudoFs.contains(parts[2])) continue;
        final mountPoint = parts[1]
            .replaceAll(r'\040', ' ')
            .replaceAll(r'\011', '\t')
            .replaceAll(r'\012', '\n')
            .replaceAll(r'\134', '\\');
        if (mountPoint.isEmpty || mountPoint == '/') continue;
        final trashRoot = _normalize('$mountPoint/.Trash-$uid');
        if (!seenRoots.add(trashRoot)) continue;
        final filesDir = '$trashRoot/files';
        if (Directory(filesDir).existsSync()) {
          results.add((
            trashRoot: trashRoot,
            filesDir: filesDir,
            baseDir: _normalize(mountPoint),
          ));
        }
      }
    } catch (_) {}
    return results;
  }

  String _joinPath(String dir, String name) {
    if (dir == '/') return '/$name';
    if (dir.endsWith(pathSeparator)) return '$dir$name';
    return '$dir$pathSeparator$name';
  }

  static String? _parseSourcePath(String rawSource) {
    final trimmed = rawSource.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('file://')) {
      try {
        final uri = Uri.tryParse(trimmed);
        if (uri == null || !uri.isScheme('file')) return null;
        return uri.toFilePath(windows: Platform.isWindows);
      } catch (_) {
        return null;
      }
    }
    return trimmed;
  }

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

  String? _uncRoot(String path) {
    if (!Platform.isWindows) return null;
    final match = RegExp(r'^(\\\\[^\\]+\\[^\\]+)(?:\\|$)').firstMatch(path);
    if (match == null) return null;
    return '${match.group(1)}\\';
  }

  String _normalize(String path) {
    if (path.isEmpty) return homePath;
    if (Platform.isWindows) {
      if (RegExp(r'^[A-Za-z]:\\?$').hasMatch(path)) {
        return '${path.substring(0, 2)}\\';
      }
      var p = path.replaceAll('/', '\\');
      final uncRoot = _uncRoot(p);
      if (uncRoot != null) {
        while (p.length > uncRoot.length && p.endsWith('\\')) {
          p = p.substring(0, p.length - 1);
        }
        if (p.length + 1 == uncRoot.length && uncRoot.startsWith(p)) {
          return uncRoot;
        }
        return p;
      }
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
      final resolved = path == trashPath
          ? (Platform.isLinux ? _normalize(_linuxTrashFilesDir) : null)
          : _normalize(path);
      if (resolved == null) return const Stream<void>.empty();
      final dir = Directory(resolved);
      if (!dir.existsSync()) return const Stream<void>.empty();
      return dir.watch(events: FileSystemEvent.all).map((_) {});
    } catch (_) {
      return const Stream<void>.empty();
    }
  }

  @override
  Future<List<AdwFileEntry>> listDirectory(String path) async {
    if (path == trashPath) {
      return _listTrashDirectory();
    }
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
    if (path == trashPath) {
      return Platform.isLinux || Platform.isWindows;
    }
    try {
      return await Directory(_normalize(path)).exists();
    } catch (_) {
      return false;
    }
  }

  @override
  String? parentPath(String path) {
    if (path == trashPath) return null;
    final norm = _normalize(path);
    if (Platform.isWindows) {
      final uncRoot = _uncRoot(norm);
      if (uncRoot != null) {
        if (norm.toLowerCase() == uncRoot.toLowerCase()) return null;
        final idx = norm.lastIndexOf('\\');
        if (idx <= uncRoot.length - 1) return uncRoot;
        return norm.substring(0, idx);
      }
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
    if (Platform.isLinux || Platform.isWindows) {
      places.add(
        const AdwFilePlace(
          label: 'Trash',
          path: trashPath,
          kind: AdwFilePlaceKind.trash,
        ),
      );
    }
    return places;
  }

  Future<List<AdwFileEntry>> _listTrashDirectory() async {
    if (Platform.isLinux) {
      final result = <AdwFileEntry>[];
      for (final loc in _linuxTrashLocations()) {
        final dir = Directory(loc.filesDir);
        if (!dir.existsSync()) continue;
        try {
          result.addAll(await listDirectory(dir.path));
        } catch (_) {}
      }
      return result;
    }
    if (Platform.isWindows) {
      try {
        final res = await Process.run(
          'powershell',
          [
            '-NoProfile',
            '-NonInteractive',
            '-Command',
            r'(New-Object -ComObject Shell.Application).Namespace(10).Items() | ForEach-Object { [PSCustomObject]@{ Name = $_.Name; Path = $_.Path; IsFolder = $_.IsFolder; Size = $_.Size; ModifyDate = $_.ModifyDate.ToString("o") } } | ConvertTo-Json -Compress',
          ],
        );
        if (res.exitCode != 0) return const [];
        final raw = res.stdout.toString().trim();
        if (raw.isEmpty) return const [];
        final decoded = jsonDecode(raw);
        final items = decoded is List ? decoded : [decoded];
        final result = <AdwFileEntry>[];
        for (final item in items) {
          if (item is! Map<String, dynamic>) continue;
          final name = (item['Name'] ?? '').toString();
          final itemPath = (item['Path'] ?? '').toString();
          if (name.isEmpty || itemPath.isEmpty) continue;
          final isDir = item['IsFolder'] == true;
          final size = item['Size'] is num ? (item['Size'] as num).toInt() : 0;
          final modified =
              DateTime.tryParse((item['ModifyDate'] ?? '').toString());
          result.add(
            AdwFileEntry(
              path: itemPath,
              name: name,
              isDirectory: isDir,
              sizeBytes: size,
              modified: modified,
            ),
          );
        }
        return result;
      } catch (_) {
        return const [];
      }
    }
    return const [];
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
    if (path == trashPath) {
      return [
        AdwPathSegment(
          label: 'Trash',
          value: trashPath,
          isRoot: true,
          icon: iconBuilder(trashPath, false),
        ),
      ];
    }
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
      final uncRoot = _uncRoot(norm);
      if (uncRoot != null) {
        final rootParts =
            uncRoot.split('\\').where((p) => p.isNotEmpty).toList();
        final shareLabel = rootParts.length >= 2 ? rootParts[1] : uncRoot;
        final segments = <AdwPathSegment>[
          AdwPathSegment(
            label: shareLabel,
            value: uncRoot,
            isRoot: true,
            icon: iconBuilder(uncRoot, false),
          ),
        ];
        if (norm.length > uncRoot.length) {
          final rel = norm.substring(uncRoot.length);
          var acc = uncRoot.substring(0, uncRoot.length - 1);
          for (final part in rel.split('\\').where((p) => p.isNotEmpty)) {
            acc = '$acc\\$part';
            segments.add(AdwPathSegment(label: part, value: acc));
          }
        }
        return segments;
      }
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

  static void _validateEntryName(String name) {
    if (name.isEmpty ||
        name == '.' ||
        name == '..' ||
        name.contains('/') ||
        name.contains('\\') ||
        name.contains('\x00')) {
      throw ArgumentError.value(name, 'name', 'Invalid file or folder name');
    }
  }

  static bool _isCrossDeviceError(FileSystemException e) {
    final code = e.osError?.errorCode;
    if (code == null) return false;
    return Platform.isWindows ? code == 17 : code == 18;
  }

  Future<void> _moveCrossDevice(
    String source,
    String destination,
    FileSystemEntityType type,
  ) async {
    if (type == FileSystemEntityType.directory) {
      await _copyDirectory(Directory(source), Directory(destination));
      await Directory(source).delete(recursive: true);
    } else if (type == FileSystemEntityType.link) {
      final linkTarget = await Link(source).target();
      await Link(destination).create(linkTarget);
      await Link(source).delete();
    } else {
      await File(source).copy(destination);
      await File(source).delete();
    }
  }

  @override
  Future<void> createFolder(String parentDir, String name) async {
    _validateEntryName(name);
    final norm = _normalize(parentDir);
    final targetPath = _joinPath(norm, name);
    if (FileSystemEntity.typeSync(targetPath, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException('Destination already exists', targetPath);
    }
    await Directory(targetPath).create();
  }

  @override
  Future<void> renameEntry(String oldPath, String newName) async {
    _validateEntryName(newName);
    final normOld = _normalize(oldPath);
    final parent = parentPath(normOld);
    if (parent == null) return;
    final newPath = _joinPath(parent, newName);
    if (newPath == normOld) return;
    final caseInsensitiveSame = (Platform.isWindows || Platform.isMacOS) &&
        newPath.toLowerCase() == normOld.toLowerCase();
    if (!caseInsensitiveSame &&
        FileSystemEntity.typeSync(newPath, followLinks: false) !=
            FileSystemEntityType.notFound) {
      throw FileSystemException('Destination already exists', newPath);
    }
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
    final type = FileSystemEntity.typeSync(norm, followLinks: false);
    if (type == FileSystemEntityType.notFound) return;
    if (type == FileSystemEntityType.link) {
      await Link(norm).delete();
    } else if (type == FileSystemEntityType.directory) {
      await Directory(norm).delete(recursive: true);
    } else {
      await File(norm).delete();
    }
    // Remove companion Trash metadata when deleting individual entries inside
    // any XDG Trash directory so .trashinfo / $I* files are not orphaned.
    if (Platform.isLinux) {
      final normParent = parentPath(norm);
      for (final loc in _linuxTrashLocations()) {
        if (normParent == loc.filesDir) {
          final infoFile =
              File('${loc.trashRoot}/info/${_baseName(norm)}.trashinfo');
          if (infoFile.existsSync()) {
            try {
              await infoFile.delete();
            } catch (_) {}
          }
          break;
        }
      }
    } else if (Platform.isWindows) {
      final base = _baseName(norm);
      final lowerNorm = norm.toLowerCase();
      if (lowerNorm.contains(r'\$recycle.bin\') &&
          base.length > 2 &&
          base.toUpperCase().startsWith(r'$R')) {
        final parent = parentPath(norm);
        if (parent != null) {
          final metaFile = File(_joinPath(parent, '\$I${base.substring(2)}'));
          if (metaFile.existsSync()) {
            try {
              await metaFile.delete();
            } catch (_) {}
          }
        }
      }
    }
  }

  @override
  Future<bool> moveToTrash(AdwFileEntry entry) async {
    if (entry.path == trashPath) return false;
    final norm = _normalize(entry.path);
    if (Platform.isLinux) {
      try {
        final res = await Process.run('gio', ['trash', norm]);
        return res.exitCode == 0;
      } catch (_) {
        return false;
      }
    }
    if (Platform.isWindows) {
      if (_uncRoot(norm) != null) {
        return false;
      }
      return _Win32ShellTrash.moveToTrash(norm);
    }
    return false;
  }

  @override
  Future<bool> restoreFromTrash(AdwFileEntry entry) async {
    if (entry.path == trashPath) return false;
    if (Platform.isLinux) {
      return _restoreLinuxTrashEntry(entry);
    }
    if (Platform.isWindows) {
      return _restoreWindowsTrashEntry(entry);
    }
    return false;
  }

  Future<bool> _restoreLinuxTrashEntry(AdwFileEntry entry) async {
    try {
      final norm = _normalize(entry.path);
      final normParent = parentPath(norm);
      ({String trashRoot, String filesDir, String baseDir})? matchedLoc;
      for (final loc in _linuxTrashLocations()) {
        if (normParent == loc.filesDir) {
          matchedLoc = loc;
          break;
        }
      }
      if (matchedLoc == null) return false;
      final name = _baseName(norm);
      if (name.isEmpty || name == '.' || name == '..' || name.contains('/')) {
        return false;
      }
      final infoFile = File('${matchedLoc.trashRoot}/info/$name.trashinfo');
      if (!infoFile.existsSync()) return false;

      String? originalPath;
      for (final rawLine in infoFile.readAsLinesSync()) {
        final line = rawLine.trim();
        if (line.startsWith('Path=')) {
          originalPath = Uri.decodeComponent(line.substring(5));
          break;
        }
      }
      if (originalPath == null ||
          originalPath.isEmpty ||
          originalPath.contains('\x00') ||
          originalPath.contains('\\')) {
        return false;
      }
      // Reject path traversal segments ('.' / '..') in Trash Path=.
      final rawSegments = originalPath.split('/');
      if (rawSegments.any((seg) => seg == '..' || seg == '.')) {
        return false;
      }
      if (!originalPath.startsWith('/')) {
        // Per XDG Trash Spec, relative paths resolve against the trash base
        // directory (home directory for home trash, mount root for .Trash-$uid).
        originalPath = _normalize('${matchedLoc.baseDir}/$originalPath');
      } else {
        originalPath = _normalize(originalPath);
      }

      final targetParent = parentPath(originalPath);
      if (targetParent != null) {
        final parentDir = Directory(targetParent);
        if (!parentDir.existsSync()) {
          await parentDir.create(recursive: true);
        }
      }

      final targetName = _baseName(originalPath);
      final destPath = targetParent != null
          ? _uniqueDestinationPath(targetParent, targetName)
          : originalPath;

      final type = FileSystemEntity.typeSync(norm, followLinks: false);
      if (type == FileSystemEntityType.notFound) return false;

      try {
        if (type == FileSystemEntityType.directory) {
          await Directory(norm).rename(destPath);
        } else if (type == FileSystemEntityType.link) {
          await Link(norm).rename(destPath);
        } else {
          await File(norm).rename(destPath);
        }
      } on FileSystemException catch (e) {
        if (!_isCrossDeviceError(e)) rethrow;
        await _moveCrossDevice(norm, destPath, type);
      }

      await infoFile.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _restoreWindowsTrashEntry(AdwFileEntry entry) async {
    try {
      final res = await Process.run(
        'powershell',
        [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          r'$target = $env:ADW_RESTORE_PATH; '
              r'$shell = New-Object -ComObject Shell.Application; '
              r'$bin = $shell.Namespace(10); '
              r'$item = $bin.Items() | Where-Object { $_.Path -eq $target } | Select-Object -First 1; '
              r'if (-not $item) { exit 1 }; '
              r'$verb = $item.Verbs() | Where-Object { ($_.Name -replace "&", "") -match "^(Restore|Restaurar)$" } | Select-Object -First 1; '
              r'if ($verb) { $verb.DoIt() } else { $item.InvokeVerb("undelete") }; '
              r'Start-Sleep -Milliseconds 150; '
              r'$stillThere = $bin.Items() | Where-Object { $_.Path -eq $target } | Select-Object -First 1; '
              r'if ($stillThere) { exit 1 } else { exit 0 }',
        ],
        environment: {'ADW_RESTORE_PATH': entry.path},
      );
      return res.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> hasTrashItems() async {
    if (Platform.isLinux) {
      for (final loc in _linuxTrashLocations()) {
        try {
          final dir = Directory(loc.filesDir);
          if (!dir.existsSync()) continue;
          final hasAny =
              await dir.list(followLinks: false).isEmpty.then((e) => !e);
          if (hasAny) return true;
        } catch (_) {}
      }
      return false;
    }
    if (Platform.isWindows) {
      return _Win32ShellTrash.hasItems();
    }
    return false;
  }

  @override
  Future<bool> emptyTrash() async {
    if (Platform.isLinux) {
      try {
        for (final loc in _linuxTrashLocations()) {
          final filesDir = Directory(loc.filesDir);
          final infoDir = Directory('${loc.trashRoot}${pathSeparator}info');
          for (final dir in [filesDir, infoDir]) {
            if (!dir.existsSync()) continue;
            await for (final entity in dir.list(followLinks: false)) {
              await entity.delete(recursive: true);
            }
          }
        }
        return true;
      } catch (_) {
        return false;
      }
    }
    if (Platform.isWindows) {
      return _Win32ShellTrash.emptyTrash();
    }
    return false;
  }

  @override
  Future<int> importExternalPaths(
    List<String> sourcePaths,
    String destinationDir,
  ) async {
    final normalizedDest = _normalize(destinationDir);
    int imported = 0;
    for (final rawSource in sourcePaths) {
      final parsed = _parseSourcePath(rawSource);
      if (parsed == null) continue;
      final source = _normalize(parsed);
      final type = FileSystemEntity.typeSync(source, followLinks: false);
      if (type == FileSystemEntityType.notFound) continue;
      final name = _baseName(source);
      final destPath = _uniqueDestinationPath(normalizedDest, name);
      if (type == FileSystemEntityType.directory) {
        await _copyDirectory(Directory(source), Directory(destPath));
      } else if (type == FileSystemEntityType.link) {
        final linkTarget = await Link(source).target();
        await Link(destPath).create(linkTarget);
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
    final cmpDest =
        Platform.isWindows ? normalizedDest.toLowerCase() : normalizedDest;
    int moved = 0;
    for (final rawSource in sourcePaths) {
      final parsed = _parseSourcePath(rawSource);
      if (parsed == null) continue;
      final source = _normalize(parsed);
      final type = FileSystemEntity.typeSync(source, followLinks: false);
      if (type == FileSystemEntityType.notFound) continue;

      final srcParent = parentPath(source);
      final cmpSrc = Platform.isWindows ? source.toLowerCase() : source;
      final cmpParent =
          Platform.isWindows ? srcParent?.toLowerCase() : srcParent;
      final cmpSrcPrefix =
          cmpSrc.endsWith(pathSeparator) ? cmpSrc : '$cmpSrc$pathSeparator';
      if (cmpParent != null && cmpParent == cmpDest) continue;
      if (cmpDest == cmpSrc || cmpDest.startsWith(cmpSrcPrefix)) {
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
      } on FileSystemException catch (e) {
        if (!_isCrossDeviceError(e)) rethrow;
        await _moveCrossDevice(source, destPath, type);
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
    var candidate = _joinPath(destDir, fileName);
    if (FileSystemEntity.typeSync(candidate, followLinks: false) ==
        FileSystemEntityType.notFound) {
      return candidate;
    }
    final dot = fileName.lastIndexOf('.');
    final stem = dot > 0 ? fileName.substring(0, dot) : fileName;
    final ext = dot > 0 ? fileName.substring(dot) : '';
    for (int i = 1; i < 1000; i++) {
      candidate = _joinPath(destDir, '$stem ($i)$ext');
      if (FileSystemEntity.typeSync(candidate, followLinks: false) ==
          FileSystemEntityType.notFound) {
        return candidate;
      }
    }
    return _joinPath(
      destDir,
      '${DateTime.now().millisecondsSinceEpoch}_$fileName',
    );
  }

  Future<void> _copyDirectory(Directory source, Directory target) async {
    await target.create(recursive: true);
    await for (final entity in source.list(followLinks: false)) {
      final name = _baseName(entity.path);
      final targetChildPath = _joinPath(target.path, name);
      if (entity is Link) {
        final linkTarget = await entity.target();
        await Link(targetChildPath).create(linkTarget);
      } else if (entity is Directory) {
        await _copyDirectory(entity, Directory(targetChildPath));
      } else if (entity is File) {
        await entity.copy(targetChildPath);
      }
    }
  }
}

abstract final class _Win32FileAttributes {
  static const int _invalidFileAttributes = 0xFFFFFFFF;
  static const int _fileAttributeHidden = 0x00000002;
  static const int _fileAttributeSystem = 0x00000004;

  static bool _initialized = false;
  static ffi.Pointer<ffi.Void>? _processHeap;
  static int Function(ffi.Pointer<ffi.Uint16>)? _getFileAttributesW;
  static ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>, int, int)?
      _heapAlloc;
  static int Function(ffi.Pointer<ffi.Void>, int, ffi.Pointer<ffi.Void>)?
      _heapFree;

  static bool _ensureInitialized() {
    if (_initialized) {
      return _getFileAttributesW != null &&
          _processHeap != null &&
          _heapAlloc != null &&
          _heapFree != null;
    }
    _initialized = true;
    try {
      final kernel32 = ffi.DynamicLibrary.open('kernel32.dll');
      final getProcessHeap = kernel32.lookupFunction<
          ffi.Pointer<ffi.Void> Function(),
          ffi.Pointer<ffi.Void> Function()>('GetProcessHeap');
      final heap = getProcessHeap();
      if (heap == ffi.nullptr) return false;
      _processHeap = heap;
      _getFileAttributesW = kernel32.lookupFunction<
          ffi.Uint32 Function(ffi.Pointer<ffi.Uint16>),
          int Function(ffi.Pointer<ffi.Uint16>)>('GetFileAttributesW');
      _heapAlloc = kernel32.lookupFunction<
          ffi.Pointer<ffi.Void> Function(
              ffi.Pointer<ffi.Void>, ffi.Uint32, ffi.Size),
          ffi.Pointer<ffi.Void> Function(
              ffi.Pointer<ffi.Void>, int, int)>('HeapAlloc');
      _heapFree = kernel32.lookupFunction<
          ffi.Int32 Function(
              ffi.Pointer<ffi.Void>, ffi.Uint32, ffi.Pointer<ffi.Void>),
          int Function(
              ffi.Pointer<ffi.Void>, int, ffi.Pointer<ffi.Void>)>('HeapFree');
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool isHidden(String path) {
    if (path.isEmpty || !_ensureInitialized()) return false;
    final heap = _processHeap!;
    final heapAlloc = _heapAlloc!;
    final heapFree = _heapFree!;
    final getFileAttributesW = _getFileAttributesW!;

    final units = path.codeUnits;
    final byteLength = (units.length + 1) * 2;
    final rawPtr = heapAlloc(heap, 0, byteLength);
    if (rawPtr == ffi.nullptr) return false;
    final ptr = rawPtr.cast<ffi.Uint16>();
    try {
      final buffer = ptr.asTypedList(units.length + 1);
      buffer.setAll(0, units);
      buffer[units.length] = 0;
      final attrs = getFileAttributesW(ptr);
      if (attrs == _invalidFileAttributes) return false;
      return (attrs & (_fileAttributeHidden | _fileAttributeSystem)) != 0;
    } finally {
      heapFree(heap, 0, rawPtr);
    }
  }
}

final class _ShFileOpStructW extends ffi.Struct {
  external ffi.Pointer<ffi.Void> hwnd;

  @ffi.Uint32()
  external int wFunc;

  external ffi.Pointer<ffi.Uint16> pFrom;
  external ffi.Pointer<ffi.Uint16> pTo;

  @ffi.Uint16()
  external int fFlags;

  @ffi.Int32()
  external int fAnyOperationsAborted;

  external ffi.Pointer<ffi.Void> hNameMappings;
  external ffi.Pointer<ffi.Uint16> lpszProgressTitle;
}

final class _ShQueryRbInfo extends ffi.Struct {
  @ffi.Uint32()
  external int cbSize;

  @ffi.Int64()
  external int i64Size;

  @ffi.Int64()
  external int i64NumItems;
}

abstract final class _Win32ShellTrash {
  static const int _heapZeroMemory = 0x00000008;
  static const int _foDelete = 0x0003;
  static const int _fofSilent = 0x0004;
  static const int _fofNoConfirmation = 0x0010;
  static const int _fofAllowUndo = 0x0040;
  static const int _fofNoErrorUi = 0x0400;
  static const int _sherbNoConfirmation = 0x00000001;
  static const int _sherbNoProgressUi = 0x00000002;
  static const int _sherbNoSound = 0x00000004;

  static bool _initialized = false;
  static ffi.Pointer<ffi.Void>? _processHeap;
  static ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>, int, int)?
      _heapAlloc;
  static int Function(ffi.Pointer<ffi.Void>, int, ffi.Pointer<ffi.Void>)?
      _heapFree;
  static int Function(ffi.Pointer<_ShFileOpStructW>)? _shFileOperationW;
  static int Function(ffi.Pointer<ffi.Uint16>, ffi.Pointer<_ShQueryRbInfo>)?
      _shQueryRecycleBinW;
  static int Function(
    ffi.Pointer<ffi.Void>,
    ffi.Pointer<ffi.Uint16>,
    int,
  )? _shEmptyRecycleBinW;

  static bool _ensureInitialized() {
    if (_initialized) {
      return _processHeap != null &&
          _heapAlloc != null &&
          _heapFree != null &&
          _shFileOperationW != null &&
          _shQueryRecycleBinW != null &&
          _shEmptyRecycleBinW != null;
    }
    _initialized = true;
    // Only use the natural-aligned struct layout on 64-bit Windows.
    if (ffi.sizeOf<ffi.IntPtr>() != 8) return false;
    try {
      final kernel32 = ffi.DynamicLibrary.open('kernel32.dll');
      final shell32 = ffi.DynamicLibrary.open('shell32.dll');
      final getProcessHeap = kernel32.lookupFunction<
          ffi.Pointer<ffi.Void> Function(),
          ffi.Pointer<ffi.Void> Function()>('GetProcessHeap');
      final heap = getProcessHeap();
      if (heap == ffi.nullptr) return false;
      _processHeap = heap;
      _heapAlloc = kernel32.lookupFunction<
          ffi.Pointer<ffi.Void> Function(
              ffi.Pointer<ffi.Void>, ffi.Uint32, ffi.Size),
          ffi.Pointer<ffi.Void> Function(
              ffi.Pointer<ffi.Void>, int, int)>('HeapAlloc');
      _heapFree = kernel32.lookupFunction<
          ffi.Int32 Function(
              ffi.Pointer<ffi.Void>, ffi.Uint32, ffi.Pointer<ffi.Void>),
          int Function(
              ffi.Pointer<ffi.Void>, int, ffi.Pointer<ffi.Void>)>('HeapFree');
      _shFileOperationW = shell32.lookupFunction<
          ffi.Int32 Function(ffi.Pointer<_ShFileOpStructW>),
          int Function(ffi.Pointer<_ShFileOpStructW>)>('SHFileOperationW');
      _shQueryRecycleBinW = shell32.lookupFunction<
          ffi.Int32 Function(
              ffi.Pointer<ffi.Uint16>, ffi.Pointer<_ShQueryRbInfo>),
          int Function(ffi.Pointer<ffi.Uint16>, ffi.Pointer<_ShQueryRbInfo>)>(
        'SHQueryRecycleBinW',
      );
      _shEmptyRecycleBinW = shell32.lookupFunction<
          ffi.Int32 Function(
            ffi.Pointer<ffi.Void>,
            ffi.Pointer<ffi.Uint16>,
            ffi.Uint32,
          ),
          int Function(
            ffi.Pointer<ffi.Void>,
            ffi.Pointer<ffi.Uint16>,
            int,
          )>('SHEmptyRecycleBinW');
      return true;
    } catch (_) {
      _processHeap = null;
      _heapAlloc = null;
      _heapFree = null;
      _shFileOperationW = null;
      _shQueryRecycleBinW = null;
      _shEmptyRecycleBinW = null;
      return false;
    }
  }

  static bool emptyTrash() {
    if (!_ensureInitialized()) return false;
    final shEmptyRecycleBinW = _shEmptyRecycleBinW;
    if (shEmptyRecycleBinW == null) return false;
    try {
      final hr = shEmptyRecycleBinW(
        ffi.nullptr,
        ffi.nullptr,
        _sherbNoConfirmation | _sherbNoProgressUi | _sherbNoSound,
      );
      return hr == 0;
    } catch (_) {
      return false;
    }
  }

  static bool hasItems() {
    if (!_ensureInitialized()) return false;
    final shQueryRecycleBinW = _shQueryRecycleBinW;
    if (shQueryRecycleBinW == null) return false;
    final heap = _processHeap!;
    final heapAlloc = _heapAlloc!;
    final heapFree = _heapFree!;

    final structSize = ffi.sizeOf<_ShQueryRbInfo>();
    final infoRaw = heapAlloc(heap, _heapZeroMemory, structSize);
    if (infoRaw == ffi.nullptr) return false;
    try {
      final infoPtr = infoRaw.cast<_ShQueryRbInfo>();
      infoPtr.ref.cbSize = structSize;
      final hr = shQueryRecycleBinW(ffi.nullptr, infoPtr);
      return hr == 0 && infoPtr.ref.i64NumItems > 0;
    } catch (_) {
      return false;
    } finally {
      heapFree(heap, 0, infoRaw);
    }
  }

  static bool moveToTrash(String path) {
    if (path.isEmpty || !_ensureInitialized()) return false;
    final heap = _processHeap!;
    final heapAlloc = _heapAlloc!;
    final heapFree = _heapFree!;
    final shFileOperationW = _shFileOperationW!;

    final units = path.codeUnits;
    // SHFILEOPSTRUCTW.pFrom must be double null-terminated.
    final fromBytes = (units.length + 2) * 2;
    final fromRaw = heapAlloc(heap, _heapZeroMemory, fromBytes);
    if (fromRaw == ffi.nullptr) return false;

    final opRaw =
        heapAlloc(heap, _heapZeroMemory, ffi.sizeOf<_ShFileOpStructW>());
    if (opRaw == ffi.nullptr) {
      heapFree(heap, 0, fromRaw);
      return false;
    }

    try {
      final fromPtr = fromRaw.cast<ffi.Uint16>();
      final buffer = fromPtr.asTypedList(units.length + 2);
      buffer.setAll(0, units);
      buffer[units.length] = 0;
      buffer[units.length + 1] = 0;

      final opPtr = opRaw.cast<_ShFileOpStructW>();
      opPtr.ref.hwnd = ffi.nullptr;
      opPtr.ref.wFunc = _foDelete;
      opPtr.ref.pFrom = fromPtr;
      opPtr.ref.pTo = ffi.nullptr;
      opPtr.ref.fFlags =
          _fofAllowUndo | _fofNoConfirmation | _fofSilent | _fofNoErrorUi;

      final result = shFileOperationW(opPtr);
      return result == 0 && opPtr.ref.fAnyOperationsAborted == 0;
    } catch (_) {
      return false;
    } finally {
      heapFree(heap, 0, opRaw);
      heapFree(heap, 0, fromRaw);
    }
  }
}
