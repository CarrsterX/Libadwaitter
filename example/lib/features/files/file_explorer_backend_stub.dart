import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import 'file_entry.dart';
import 'file_explorer_backend.dart';

FileExplorerBackend createBackend() => VirtualFileExplorerBackend();
FileExplorerBackend createVirtualBackend() => VirtualFileExplorerBackend();

/// In-memory virtual filesystem backend used on Web/WASM and as a fallback
/// when native storage permissions are unavailable.
class VirtualFileExplorerBackend implements FileExplorerBackend {
  final Map<String, List<DemoFileEntry>> _tree = {};

  VirtualFileExplorerBackend() {
    final now = DateTime.now();
    _tree['/home/user'] = [
      DemoFileEntry(
        path: '/home/user/Desktop',
        name: 'Desktop',
        isDirectory: true,
        modified: now.subtract(const Duration(days: 5)),
      ),
      DemoFileEntry(
        path: '/home/user/Documents',
        name: 'Documents',
        isDirectory: true,
        modified: now.subtract(const Duration(hours: 3)),
      ),
      DemoFileEntry(
        path: '/home/user/Downloads',
        name: 'Downloads',
        isDirectory: true,
        modified: now.subtract(const Duration(hours: 1)),
      ),
      DemoFileEntry(
        path: '/home/user/Music',
        name: 'Music',
        isDirectory: true,
        modified: now.subtract(const Duration(days: 12)),
      ),
      DemoFileEntry(
        path: '/home/user/Pictures',
        name: 'Pictures',
        isDirectory: true,
        modified: now.subtract(const Duration(days: 2)),
      ),
      DemoFileEntry(
        path: '/home/user/Projects',
        name: 'Projects',
        isDirectory: true,
        modified: now.subtract(const Duration(minutes: 25)),
      ),
      DemoFileEntry(
        path: '/home/user/Videos',
        name: 'Videos',
        isDirectory: true,
        modified: now.subtract(const Duration(days: 20)),
      ),
      DemoFileEntry(
        path: '/home/user/.bashrc',
        name: '.bashrc',
        isDirectory: false,
        sizeBytes: 3526,
        modified: now.subtract(const Duration(days: 40)),
        isHidden: true,
      ),
      DemoFileEntry(
        path: '/home/user/Welcome.md',
        name: 'Welcome.md',
        isDirectory: false,
        sizeBytes: 2480,
        modified: now.subtract(const Duration(hours: 6)),
      ),
      DemoFileEntry(
        path:
            '/home/user/Screenshot_20261205_224044_libadwaitter_grid_preview.png',
        name: 'Screenshot_20261205_224044_libadwaitter_grid_preview.png',
        isDirectory: false,
        sizeBytes: 384200,
        modified: now.subtract(const Duration(minutes: 10)),
      ),
    ];

    _tree['/home/user/Documents'] = [
      DemoFileEntry(
        path: '/home/user/Documents/Notes.txt',
        name: 'Notes.txt',
        isDirectory: false,
        sizeBytes: 1420,
        modified: now.subtract(const Duration(hours: 4)),
      ),
      DemoFileEntry(
        path: '/home/user/Documents/Budget.ods',
        name: 'Budget.ods',
        isDirectory: false,
        sizeBytes: 48200,
        modified: now.subtract(const Duration(days: 3)),
      ),
      DemoFileEntry(
        path: '/home/user/Documents/Design Spec.pdf',
        name: 'Design Spec.pdf',
        isDirectory: false,
        sizeBytes: 1245184,
        modified: now.subtract(const Duration(days: 7)),
      ),
    ];

    _tree['/home/user/Downloads'] = [
      DemoFileEntry(
        path: '/home/user/Downloads/libadwaitter.tar.gz',
        name: 'libadwaitter.tar.gz',
        isDirectory: false,
        sizeBytes: 4823449,
        modified: now.subtract(const Duration(hours: 2)),
      ),
      DemoFileEntry(
        path: '/home/user/Downloads/wallpaper.png',
        name: 'wallpaper.png',
        isDirectory: false,
        sizeBytes: 2621440,
        modified: now.subtract(const Duration(days: 1)),
      ),
    ];

    _tree['/home/user/Projects'] = [
      DemoFileEntry(
        path: '/home/user/Projects/main.dart',
        name: 'main.dart',
        isDirectory: false,
        sizeBytes: 4120,
        modified: now.subtract(const Duration(minutes: 25)),
      ),
      DemoFileEntry(
        path: '/home/user/Projects/pubspec.yaml',
        name: 'pubspec.yaml',
        isDirectory: false,
        sizeBytes: 860,
        modified: now.subtract(const Duration(days: 1)),
      ),
    ];

    _tree['/home/user/Pictures'] = [
      DemoFileEntry(
        path: '/home/user/Pictures/Vacation.jpg',
        name: 'Vacation.jpg',
        isDirectory: false,
        sizeBytes: 3421000,
        modified: now.subtract(const Duration(days: 2)),
      ),
    ];

    _tree['/home/user/Music'] = [
      DemoFileEntry(
        path: '/home/user/Music/Track.flac',
        name: 'Track.flac',
        isDirectory: false,
        sizeBytes: 28400000,
        modified: now.subtract(const Duration(days: 12)),
      ),
    ];

    _tree['/home/user/Desktop'] = [];
    _tree['/home/user/Videos'] = [];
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
  Future<bool> directoryExists(String path) async => _tree.containsKey(path);

  @override
  Future<int?> countDirectoryItems(String path) async => _tree[path]?.length;

  @override
  Future<List<DemoFileEntry>> listDirectory(String path) async {
    final list = _tree[path];
    if (list == null) {
      throw Exception('Directory not found: $path');
    }
    return List<DemoFileEntry>.from(list);
  }

  @override
  String? parentPath(String path) {
    if (path == '/' || path == homePath) return null;
    final idx = path.lastIndexOf('/');
    if (idx <= 0) return '/';
    return path.substring(0, idx);
  }

  @override
  List<QuickPlace> getQuickPlaces() => const [
        QuickPlace(
          label: 'Home',
          path: '/home/user',
          icon: AdwIcons.user_home_symbolic,
        ),
        QuickPlace(
          label: 'Documents',
          path: '/home/user/Documents',
          icon: AdwIcons.folder_documents_symbolic,
        ),
        QuickPlace(
          label: 'Downloads',
          path: '/home/user/Downloads',
          icon: AdwIcons.folder_download_symbolic,
        ),
        QuickPlace(
          label: 'Music',
          path: '/home/user/Music',
          icon: AdwIcons.folder_music_symbolic,
        ),
        QuickPlace(
          label: 'Pictures',
          path: '/home/user/Pictures',
          icon: AdwIcons.folder_pictures_symbolic,
        ),
        QuickPlace(
          label: 'Projects',
          path: '/home/user/Projects',
          icon: AdwIcons.folder_projects_symbolic,
        ),
      ];

  @override
  List<AdwPathSegment> buildBreadcrumbs(
    String path,
    Widget Function(String path, bool isHome) iconBuilder,
  ) {
    final segments = <AdwPathSegment>[
      AdwPathSegment(
        label: homeLabel,
        value: homePath,
        icon: iconBuilder(homePath, true),
        isRoot: true,
      ),
    ];
    if (path.startsWith('$homePath/')) {
      final rest = path.substring(homePath.length + 1);
      var current = homePath;
      for (final part in rest.split('/').where((p) => p.isNotEmpty)) {
        current = '$current/$part';
        segments.add(AdwPathSegment(label: part, value: current));
      }
    }
    return segments;
  }

  @override
  Future<void> createFolder(String parentPath, String name) async {
    final list = _tree[parentPath];
    if (list == null) return;
    final newPath = '$parentPath/$name';
    list.add(
      DemoFileEntry(
        path: newPath,
        name: name,
        isDirectory: true,
        modified: DateTime.now(),
      ),
    );
    _tree[newPath] = [];
  }

  @override
  Future<void> renameEntry(String oldPath, String newName) async {
    final parent = parentPath(oldPath);
    if (parent == null) return;
    final list = _tree[parent];
    if (list == null) return;
    final idx = list.indexWhere((e) => e.path == oldPath);
    if (idx == -1) return;
    final old = list[idx];
    final newPath = '$parent/$newName';
    list[idx] = DemoFileEntry(
      path: newPath,
      name: newName,
      isDirectory: old.isDirectory,
      sizeBytes: old.sizeBytes,
      modified: DateTime.now(),
      isHidden: newName.startsWith('.'),
      isSymlink: old.isSymlink,
    );
    if (old.isDirectory && _tree.containsKey(oldPath)) {
      _tree[newPath] = _tree.remove(oldPath)!;
    }
  }

  @override
  Future<void> deleteEntry(DemoFileEntry entry) async {
    final parent = parentPath(entry.path);
    if (parent == null) return;
    _tree[parent]?.removeWhere((e) => e.path == entry.path);
    if (entry.isDirectory) {
      _tree.remove(entry.path);
    }
  }

  @override
  Future<int> importExternalPaths(
    List<String> sourcePaths,
    String destinationDir,
  ) async {
    final list = _tree[destinationDir];
    if (list == null) return 0;
    int imported = 0;
    for (final source in sourcePaths) {
      final webName = AdwPortal.webFileNameFor(source);
      final rawName = (webName != null && webName.isNotEmpty)
          ? webName
          : source.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).lastOrNull;
      if (rawName == null || rawName.isEmpty) continue;
      final uniqueName = _uniqueName(list, rawName);
      list.add(
        DemoFileEntry(
          path: '$destinationDir/$uniqueName',
          name: uniqueName,
          isDirectory: false,
          sizeBytes: 0,
          modified: DateTime.now(),
        ),
      );
      imported++;
    }
    return imported;
  }

  @override
  Future<int> movePaths(
    List<String> sourcePaths,
    String destinationDir,
  ) async {
    final destList = _tree[destinationDir];
    if (destList == null) return 0;
    int moved = 0;
    for (final source in sourcePaths) {
      if (source == destinationDir ||
          destinationDir.startsWith('$source/')) {
        continue;
      }
      final sourceParent = parentPath(source);
      if (sourceParent == destinationDir) continue;
      final sourceList = sourceParent != null ? _tree[sourceParent] : null;
      final idx =
          sourceList?.indexWhere((e) => e.path == source) ?? -1;
      if (sourceList != null && idx != -1) {
        final existing = sourceList.removeAt(idx);
        final uniqueName = _uniqueName(destList, existing.name);
        final newPath = '$destinationDir/$uniqueName';
        destList.add(
          DemoFileEntry(
            path: newPath,
            name: uniqueName,
            isDirectory: existing.isDirectory,
            sizeBytes: existing.sizeBytes,
            modified: DateTime.now(),
            isHidden: existing.isHidden,
            isSymlink: existing.isSymlink,
          ),
        );
        if (existing.isDirectory && _tree.containsKey(source)) {
          _tree[newPath] = _tree.remove(source)!;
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
    final list = _tree[destinationDir];
    if (list == null) return baseName;
    final uniqueName = _uniqueName(list, baseName);
    list.add(
      DemoFileEntry(
        path: '$destinationDir/$uniqueName',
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

  String _uniqueName(List<DemoFileEntry> existing, String baseName) {
    final names = existing.map((e) => e.name).toSet();
    if (!names.contains(baseName)) return baseName;
    final dot = baseName.lastIndexOf('.');
    final stem = dot > 0 ? baseName.substring(0, dot) : baseName;
    final ext = dot > 0 ? baseName.substring(dot) : '';
    for (int i = 1; i < 1000; i++) {
      final suffix = i == 1 ? ' (copy)' : ' (copy $i)';
      final candidate = '$stem$suffix$ext';
      if (!names.contains(candidate)) return candidate;
    }
    return '${DateTime.now().millisecondsSinceEpoch}_$baseName';
  }
}
