import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_file_backend.dart';
import 'adw_file_entry.dart';

AdwFileBackend createBackend() => AdwMemoryFileBackend();
AdwFileBackend createVirtualBackend() => AdwMemoryFileBackend();

/// In-memory virtual filesystem backend for Web/WASM, tests, and fallback use.
class AdwMemoryFileBackend implements AdwFileBackend {
  final Map<String, List<AdwFileEntry>> _tree = {};

  AdwMemoryFileBackend() {
    final now = DateTime.now();
    _tree['/home/user'] = [
      AdwFileEntry(
        path: '/home/user/Desktop',
        name: 'Desktop',
        isDirectory: true,
        modified: now.subtract(const Duration(days: 2)),
      ),
      AdwFileEntry(
        path: '/home/user/Documents',
        name: 'Documents',
        isDirectory: true,
        modified: now.subtract(const Duration(hours: 4)),
      ),
      AdwFileEntry(
        path: '/home/user/Downloads',
        name: 'Downloads',
        isDirectory: true,
        modified: now.subtract(const Duration(minutes: 30)),
      ),
      AdwFileEntry(
        path: '/home/user/Music',
        name: 'Music',
        isDirectory: true,
        modified: now.subtract(const Duration(days: 5)),
      ),
      AdwFileEntry(
        path: '/home/user/Pictures',
        name: 'Pictures',
        isDirectory: true,
        modified: now.subtract(const Duration(days: 1)),
      ),
      AdwFileEntry(
        path: '/home/user/Videos',
        name: 'Videos',
        isDirectory: true,
        modified: now.subtract(const Duration(days: 7)),
      ),
      AdwFileEntry(
        path: '/home/user/.config',
        name: '.config',
        isDirectory: true,
        isHidden: true,
        modified: now.subtract(const Duration(days: 14)),
      ),
      AdwFileEntry(
        path: '/home/user/README.md',
        name: 'README.md',
        isDirectory: false,
        sizeBytes: 2480,
        modified: now.subtract(const Duration(hours: 2)),
      ),
      AdwFileEntry(
        path: '/home/user/notes.txt',
        name: 'notes.txt',
        isDirectory: false,
        sizeBytes: 512,
        modified: now.subtract(const Duration(days: 1)),
      ),
    ];
    _tree['/home/user/Desktop'] = <AdwFileEntry>[];
    _tree['/home/user/Documents'] = [
      AdwFileEntry(
        path: '/home/user/Documents/Project Proposal.pdf',
        name: 'Project Proposal.pdf',
        isDirectory: false,
        sizeBytes: 1480200,
        modified: now.subtract(const Duration(hours: 5)),
      ),
      AdwFileEntry(
        path: '/home/user/Documents/Budget 2026.xlsx',
        name: 'Budget 2026.xlsx',
        isDirectory: false,
        sizeBytes: 84200,
        modified: now.subtract(const Duration(days: 3)),
      ),
      AdwFileEntry(
        path: '/home/user/Documents/demo.dart',
        name: 'demo.dart',
        isDirectory: false,
        sizeBytes: 3140,
        modified: now.subtract(const Duration(minutes: 45)),
      ),
    ];
    _tree['/home/user/Downloads'] = [
      AdwFileEntry(
        path: '/home/user/Downloads/libadwaita-archive.tar.gz',
        name: 'libadwaita-archive.tar.gz',
        isDirectory: false,
        sizeBytes: 18420000,
        modified: now.subtract(const Duration(minutes: 30)),
      ),
    ];
    _tree['/home/user/Music'] = [
      AdwFileEntry(
        path: '/home/user/Music/ambient_track.ogg',
        name: 'ambient_track.ogg',
        isDirectory: false,
        sizeBytes: 5240000,
        modified: now.subtract(const Duration(days: 5)),
      ),
    ];
    _tree['/home/user/Pictures'] = [
      AdwFileEntry(
        path: '/home/user/Pictures/gnome_wallpaper.png',
        name: 'gnome_wallpaper.png',
        isDirectory: false,
        sizeBytes: 3820000,
        modified: now.subtract(const Duration(days: 1)),
      ),
    ];
    _tree['/home/user/Videos'] = [
      AdwFileEntry(
        path: '/home/user/Videos/screencast.mp4',
        name: 'screencast.mp4',
        isDirectory: false,
        sizeBytes: 24500000,
        modified: now.subtract(const Duration(days: 7)),
      ),
    ];
    _tree['/home/user/.config'] = <AdwFileEntry>[];
    _tree['/home'] = [
      AdwFileEntry(
        path: '/home/user',
        name: 'user',
        isDirectory: true,
        modified: now,
      ),
    ];
    _tree['/'] = [
      AdwFileEntry(
        path: '/home',
        name: 'home',
        isDirectory: true,
        modified: now,
      ),
    ];
  }

  @override
  bool get isVirtual => true;

  @override
  String get pathSeparator => '/';

  @override
  String get homePath => '/home/user';

  @override
  String get homeLabel => 'Home';

  @override
  Stream<void> watchDirectory(String path) => const Stream<void>.empty();

  @override
  Future<List<AdwFileEntry>> listDirectory(String path) async {
    return List<AdwFileEntry>.from(_tree[path] ?? const []);
  }

  @override
  Future<int?> countDirectoryItems(String path) async {
    return _tree[path]?.length;
  }

  @override
  Future<bool> directoryExists(String path) async => _tree.containsKey(path);

  @override
  String? parentPath(String path) {
    if (path == '/' || path.isEmpty) return null;
    final trimmed =
        path.endsWith('/') ? path.substring(0, path.length - 1) : path;
    final idx = trimmed.lastIndexOf('/');
    if (idx <= 0) return '/';
    return trimmed.substring(0, idx);
  }

  @override
  List<AdwFilePlace> getQuickPlaces() => const [
        AdwFilePlace(
          label: 'Home',
          path: '/home/user',
          kind: AdwFilePlaceKind.home,
        ),
        AdwFilePlace(
          label: 'Desktop',
          path: '/home/user/Desktop',
          kind: AdwFilePlaceKind.desktop,
        ),
        AdwFilePlace(
          label: 'Documents',
          path: '/home/user/Documents',
          kind: AdwFilePlaceKind.documents,
        ),
        AdwFilePlace(
          label: 'Downloads',
          path: '/home/user/Downloads',
          kind: AdwFilePlaceKind.downloads,
        ),
        AdwFilePlace(
          label: 'Music',
          path: '/home/user/Music',
          kind: AdwFilePlaceKind.music,
        ),
        AdwFilePlace(
          label: 'Pictures',
          path: '/home/user/Pictures',
          kind: AdwFilePlaceKind.pictures,
        ),
        AdwFilePlace(
          label: 'Videos',
          path: '/home/user/Videos',
          kind: AdwFilePlaceKind.videos,
        ),
      ];

  @override
  List<AdwPathSegment> buildBreadcrumbs(
    String path,
    Widget Function(String path, bool isHome) iconBuilder,
  ) {
    if (path == homePath || path.startsWith('$homePath/')) {
      final rel = path.length == homePath.length
          ? ''
          : path.substring(homePath.length + 1);
      final parts = rel.isEmpty ? const <String>[] : rel.split('/');
      final segments = <AdwPathSegment>[
        AdwPathSegment(
          label: homeLabel,
          value: homePath,
          isRoot: true,
          icon: iconBuilder(homePath, true),
        ),
      ];
      var acc = homePath;
      for (final part in parts) {
        acc = '$acc/$part';
        segments.add(AdwPathSegment(label: part, value: acc));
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
    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    var acc = '';
    for (final part in parts) {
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

  static String _joinPath(String dir, String name) {
    if (dir == '/' || dir.isEmpty) return '/$name';
    final trimmed = dir.endsWith('/') ? dir.substring(0, dir.length - 1) : dir;
    return '$trimmed/$name';
  }

  void _rewriteSubtreePaths(String oldPrefix, String newPrefix) {
    final prefixSlash = '$oldPrefix/';
    final matchingKeys = _tree.keys
        .where((k) => k == oldPrefix || k.startsWith(prefixSlash))
        .toList(growable: false);
    final updated = <String, List<AdwFileEntry>>{};
    for (final key in matchingKeys) {
      final entries = _tree.remove(key)!;
      final nextKey = '$newPrefix${key.substring(oldPrefix.length)}';
      updated[nextKey] = entries.map((e) {
        final nextEntryPath = e.path.startsWith(prefixSlash)
            ? '$newPrefix${e.path.substring(oldPrefix.length)}'
            : e.path;
        return AdwFileEntry(
          path: nextEntryPath,
          name: e.name,
          isDirectory: e.isDirectory,
          sizeBytes: e.sizeBytes,
          modified: e.modified,
          isHidden: e.isHidden,
          isSymlink: e.isSymlink,
        );
      }).toList();
    }
    _tree.addAll(updated);
  }

  @override
  Future<void> createFolder(String parentDir, String name) async {
    _validateEntryName(name);
    final list = _tree.putIfAbsent(parentDir, () => <AdwFileEntry>[]);
    final newPath = _joinPath(parentDir, name);
    if (list.any((e) => e.name == name)) {
      throw StateError('Destination already exists: $newPath');
    }
    list.add(
      AdwFileEntry(
        path: newPath,
        name: name,
        isDirectory: true,
        isHidden: name.startsWith('.'),
        modified: DateTime.now(),
      ),
    );
    _tree[newPath] = <AdwFileEntry>[];
  }

  @override
  Future<void> renameEntry(String oldPath, String newName) async {
    _validateEntryName(newName);
    final parent = parentPath(oldPath);
    if (parent == null) return;
    final list = _tree[parent];
    if (list == null) return;
    final idx = list.indexWhere((e) => e.path == oldPath);
    if (idx == -1) return;
    final old = list[idx];
    final newPath = _joinPath(parent, newName);
    if (newPath == oldPath) return;
    if (list.any((e) => e.path == newPath)) {
      throw StateError('Destination already exists: $newPath');
    }
    list[idx] = AdwFileEntry(
      path: newPath,
      name: newName,
      isDirectory: old.isDirectory,
      sizeBytes: old.sizeBytes,
      modified: DateTime.now(),
      isHidden: newName.startsWith('.'),
      isSymlink: old.isSymlink,
    );
    if (old.isDirectory) {
      _rewriteSubtreePaths(oldPath, newPath);
    }
  }

  @override
  Future<void> deleteEntry(AdwFileEntry entry) async {
    final parent = parentPath(entry.path);
    if (parent == null) return;
    _tree[parent]?.removeWhere((e) => e.path == entry.path);
    if (entry.isDirectory) {
      final prefix = '${entry.path}/';
      _tree.removeWhere((k, _) => k == entry.path || k.startsWith(prefix));
    }
  }

  @override
  Future<bool> moveToTrash(AdwFileEntry entry) async => false;

  @override
  Future<bool> restoreFromTrash(AdwFileEntry entry) async => false;

  @override
  Future<bool> hasTrashItems() async => false;

  @override
  Future<bool> emptyTrash() async => false;

  @override
  Future<int> importExternalPaths(
    List<String> sourcePaths,
    String destinationDir,
  ) async {
    final list = _tree.putIfAbsent(destinationDir, () => <AdwFileEntry>[]);
    int count = 0;
    for (final src in sourcePaths) {
      final rawName = src.split('/').where((s) => s.isNotEmpty).lastOrNull ??
          'Imported File';
      final name = _uniqueName(list, rawName);
      list.add(
        AdwFileEntry(
          path: _joinPath(destinationDir, name),
          name: name,
          isDirectory: false,
          sizeBytes: 1024,
          modified: DateTime.now(),
        ),
      );
      count++;
    }
    return count;
  }

  @override
  Future<int> movePaths(
    List<String> sourcePaths,
    String destinationDir,
  ) async {
    final destList = _tree.putIfAbsent(destinationDir, () => <AdwFileEntry>[]);
    int moved = 0;
    for (final source in sourcePaths) {
      final srcParent = parentPath(source);
      if (srcParent == null || srcParent == destinationDir) continue;
      if (destinationDir == source || destinationDir.startsWith('$source/')) {
        continue;
      }
      final srcList = _tree[srcParent];
      final idx = srcList?.indexWhere((e) => e.path == source) ?? -1;
      if (srcList != null && idx != -1) {
        final existing = srcList.removeAt(idx);
        final uniqueName = _uniqueName(destList, existing.name);
        final newPath = _joinPath(destinationDir, uniqueName);
        destList.add(
          AdwFileEntry(
            path: newPath,
            name: uniqueName,
            isDirectory: existing.isDirectory,
            sizeBytes: existing.sizeBytes,
            modified: DateTime.now(),
            isHidden: existing.isHidden,
            isSymlink: existing.isSymlink,
          ),
        );
        if (existing.isDirectory) {
          _rewriteSubtreePaths(source, newPath);
        }
        moved++;
      } else {
        moved += await importExternalPaths([source], destinationDir);
      }
    }
    return moved;
  }

  @override
  Future<String> createTextFile(
    String destinationDir,
    String baseName,
    String content,
  ) async {
    final list = _tree.putIfAbsent(destinationDir, () => <AdwFileEntry>[]);
    final uniqueName = _uniqueName(list, baseName);
    list.add(
      AdwFileEntry(
        path: _joinPath(destinationDir, uniqueName),
        name: uniqueName,
        isDirectory: false,
        sizeBytes: content.length,
        modified: DateTime.now(),
      ),
    );
    return uniqueName;
  }

  @override
  Future<void> exportFileTo(String sourcePath, String destinationPath) async {}

  @override
  Future<List<int>?> readFileBytes(String sourcePath) async {
    final name = sourcePath.split('/').last;
    return 'Virtual file: $name\n'.codeUnits;
  }

  String _uniqueName(List<AdwFileEntry> existing, String baseName) {
    final names = existing.map((e) => e.name).toSet();
    if (!names.contains(baseName)) return baseName;
    final dot = baseName.lastIndexOf('.');
    final stem = dot > 0 ? baseName.substring(0, dot) : baseName;
    final ext = dot > 0 ? baseName.substring(dot) : '';
    for (int i = 1; i < 1000; i++) {
      final candidate = '$stem ($i)$ext';
      if (!names.contains(candidate)) return candidate;
    }
    return '${DateTime.now().millisecondsSinceEpoch}_$baseName';
  }
}
