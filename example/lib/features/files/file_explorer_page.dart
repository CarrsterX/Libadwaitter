import 'dart:math' as math;

import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import 'file_entry.dart';
import 'file_explorer_backend.dart';

enum _SortOption {
  nameAsc,
  nameDesc,
  modifiedDesc,
  modifiedAsc,
  sizeDesc,
  typeAsc;

  int? get listColumnIndex => switch (this) {
        _SortOption.nameAsc || _SortOption.nameDesc => 0,
        _SortOption.sizeDesc => 1,
        _SortOption.modifiedDesc || _SortOption.modifiedAsc => 2,
        _SortOption.typeAsc => null,
      };

  bool get isAscending => switch (this) {
        _SortOption.nameAsc ||
        _SortOption.modifiedAsc ||
        _SortOption.typeAsc =>
          true,
        _SortOption.nameDesc ||
        _SortOption.modifiedDesc ||
        _SortOption.sizeDesc =>
          false,
      };
}

class _FileTabState extends ChangeNotifier {
  final List<String> history = [];
  int historyIndex = -1;
  String currentPath = '';
  List<DemoFileEntry> rawEntries = const [];
  Set<Object> selectedKeys = const {};
  bool loading = false;
  bool hasLoadedOnce = false;
  String? errorMessage;
  final AdwItemViewController itemViewController = AdwItemViewController();
  bool filterVisible = false;
  String filterQuery = '';
  int loadGeneration = 0;

  bool get canGoBack => historyIndex > 0;
  bool get canGoForward =>
      historyIndex >= 0 && historyIndex < history.length - 1;

  String folderTitle(FileExplorerBackend backend) {
    if (currentPath == backend.homePath) return backend.homeLabel;
    final sep = backend.pathSeparator;
    final trimmed = currentPath.endsWith(sep) && currentPath.length > 1
        ? currentPath.substring(0, currentPath.length - 1)
        : currentPath;
    final idx = trimmed.lastIndexOf(sep);
    if (idx == -1) return trimmed.isEmpty ? backend.homeLabel : trimmed;
    final name = trimmed.substring(idx + 1);
    return name.isEmpty ? trimmed : name;
  }

  void notify() => notifyListeners();
}

/// Controller for triggering [FileExplorerPage] tab actions from parent
/// chrome (such as the sidebar menu and window-wide [AdwTabOverview]).
class FileExplorerController {
  _FileExplorerPageState? _state;
  final ValueNotifier<int> viewPrefsRevision = ValueNotifier<int>(0);
  late final AdwTabViewController tabController = AdwTabViewController(
    onEmpty: () {
      final state = _state;
      if (state != null && state.mounted) {
        state._openNewTab(state._backend.homePath);
      }
    },
  );
  final ValueNotifier<bool> overviewOpen = ValueNotifier<bool>(false);

  void openNewTab() => _state?._openNewTab();

  void showAllTabs() => setOverviewOpen(true);

  void setOverviewOpen(bool open) {
    if (overviewOpen.value != open) {
      overviewOpen.value = open;
    }
  }

  void dispose() {
    for (final page in tabController.pages) {
      (page.userData as _FileTabState?)?.dispose();
    }
    tabController.dispose();
    overviewOpen.dispose();
    viewPrefsRevision.dispose();
  }
}

/// Nautilus-style File Explorer page built on [AdwTabOverview], [AdwTabView],
/// [AdwTabBar] (desktop), [AdwTabBottomBar] (mobile), [AdwPathBar], and
/// [AdwItemView].
class FileExplorerPage extends StatefulWidget {
  final FileExplorerController? controller;

  const FileExplorerPage({super.key, this.controller});

  @override
  State<FileExplorerPage> createState() => _FileExplorerPageState();
}

class _FileExplorerPageState extends State<FileExplorerPage>
    with WidgetsBindingObserver {
  static const MethodChannel _storageChannel =
      MethodChannel('com.carrster.libadwaitter/demo_storage');

  late FileExplorerBackend _backend;
  late final AdwTabViewController _tabController;
  late final bool _ownsTabController;
  final AdwPathBarController _pathBarController = AdwPathBarController();
  final GlobalKey _pathMenuButtonKey = GlobalKey();
  late final ValueNotifier<int> _viewPrefsRevision;
  final Set<String> _starredPaths = <String>{};
  final Set<String> _bookmarkedPaths = <String>{};
  final Map<String, int> _dirItemCountCache = <String, int>{};
  final Set<String> _dirCountPending = <String>{};

  bool _overviewOpen = false;
  Object? _dropTargetFolderKey;
  Set<String> _activeDraggedPaths = const {};
  AdwItemViewMode _viewMode = AdwItemViewMode.grid;
  AdwItemZoomLevel _zoomLevel = AdwItemZoomLevel.medium;
  _SortOption _sortOption = _SortOption.nameAsc;
  bool _showHidden = false;
  bool _androidNeedsStoragePermission = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller?._state = this;
    _backend = createPlatformFileBackend();
    _ownsTabController = widget.controller == null;
    _viewPrefsRevision =
        widget.controller?.viewPrefsRevision ?? ValueNotifier<int>(0);
    _tabController = widget.controller?.tabController ??
        AdwTabViewController(
          onEmpty: () {
            if (mounted) {
              _openNewTab(_backend.homePath);
            }
          },
        );
    _tabController.addListener(_handleActiveTabChanged);
    if (_ownsTabController) {
      _openNewTab(_backend.homePath);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _tabController.pages.isEmpty) {
          _openNewTab(_backend.homePath);
        }
      });
    }
    _checkAndroidStoragePermission();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAndroidStoragePermission();
    }
  }

  Future<void> _checkAndroidStoragePermission() async {
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        _backend.isVirtual) {
      return;
    }
    try {
      final hasAccess =
          await _storageChannel.invokeMethod<bool>('hasAllFilesAccess') ?? true;
      if (!mounted) return;
      final wasNeeded = _androidNeedsStoragePermission;
      if (wasNeeded != !hasAccess) {
        setState(() => _androidNeedsStoragePermission = !hasAccess);
      }
      if (wasNeeded && hasAccess) {
        for (final page in _tabController.pages) {
          final tab = page.userData as _FileTabState?;
          if (tab != null) {
            _navigateTabTo(page, tab, tab.currentPath, recordHistory: false);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _requestAndroidStorageAccess() async {
    try {
      await _storageChannel.invokeMethod<void>('requestAllFilesAccess');
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant FileExplorerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller?._state == this) {
        oldWidget.controller?._state = null;
      }
      widget.controller?._state = this;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.controller?._state == this) {
      widget.controller?._state = null;
    }
    _tabController.removeListener(_handleActiveTabChanged);
    if (_ownsTabController) {
      for (final page in _tabController.pages) {
        (page.userData as _FileTabState?)?.dispose();
      }
      _tabController.dispose();
      _viewPrefsRevision.dispose();
    }
    _pathBarController.dispose();
    super.dispose();
  }

  void _notifyViewPrefsChanged() {
    _viewPrefsRevision.value++;
    if (mounted) setState(() {});
  }

  void _toggleStarred(DemoFileEntry entry) {
    if (!_starredPaths.add(entry.path)) {
      _starredPaths.remove(entry.path);
    }
    _notifyViewPrefsChanged();
  }

  void _handleActiveTabChanged() {
    if (!mounted) return;
    final active = _activeTab;
    if (active != null) {
      if (active.filterVisible) {
        _pathBarController.beginSearch(active.filterQuery);
      } else {
        _pathBarController.cancelSearch();
      }
    }
    setState(() {});
  }

  _FileTabState? get _activeTab =>
      _tabController.selectedPage?.userData as _FileTabState?;

  void _openNewTab([String? initialPath]) {
    final tabState = _FileTabState();
    final targetPath = initialPath ?? _backend.homePath;
    for (final existing in _tabController.pages) {
      final donor = existing.userData as _FileTabState?;
      if (donor != null &&
          donor.currentPath == targetPath &&
          donor.hasLoadedOnce &&
          donor.errorMessage == null) {
        tabState.rawEntries = List<DemoFileEntry>.from(donor.rawEntries);
        tabState.hasLoadedOnce = true;
        break;
      }
    }
    late final AdwTabPage page;
    page = AdwTabPage(
      title: _backend.homeLabel,
      icon: const Icon(AdwIcons.folder_symbolic, size: 16),
      userData: tabState,
      child: ListenableBuilder(
        listenable: Listenable.merge([tabState, _viewPrefsRevision]),
        builder: (context, _) {
          final activeState = widget.controller?._state ?? this;
          if (!activeState.mounted) return const SizedBox.shrink();
          return activeState._buildTabBody(context, tabState);
        },
      ),
    );
    _tabController.addPage(page, select: true);
    _navigateTabTo(page, tabState, targetPath, recordHistory: true);
  }

  Future<void> _navigateTabTo(
    AdwTabPage page,
    _FileTabState tab,
    String path, {
    bool recordHistory = true,
  }) async {
    final gen = ++tab.loadGeneration;
    tab.currentPath = path;
    tab.loading = true;
    tab.errorMessage = null;
    tab.selectedKeys = const {};
    tab.itemViewController.resetScroll();

    if (recordHistory) {
      if (tab.historyIndex < tab.history.length - 1) {
        tab.history.removeRange(tab.historyIndex + 1, tab.history.length);
      }
      if (tab.history.isEmpty || tab.history.last != path) {
        tab.history.add(path);
        tab.historyIndex = tab.history.length - 1;
      }
    }

    page.title = tab.folderTitle(_backend);
    tab.notify();
    if (mounted) setState(() {});

    try {
      final entries = await _backend.listDirectory(path);
      if (!mounted || gen != tab.loadGeneration) return;
      tab.rawEntries = entries;
      tab.loading = false;
      tab.hasLoadedOnce = true;
      tab.notify();
      setState(() {});
    } catch (e) {
      if (!mounted || gen != tab.loadGeneration) return;
      tab.rawEntries = const [];
      tab.loading = false;
      tab.hasLoadedOnce = true;
      tab.errorMessage = e.toString();
      tab.notify();
      setState(() {});
    }
  }

  void _goBack() {
    final page = _tabController.selectedPage;
    final tab = _activeTab;
    if (page == null || tab == null || !tab.canGoBack) return;
    tab.historyIndex--;
    _navigateTabTo(page, tab, tab.history[tab.historyIndex],
        recordHistory: false);
  }

  void _goForward() {
    final page = _tabController.selectedPage;
    final tab = _activeTab;
    if (page == null || tab == null || !tab.canGoForward) return;
    tab.historyIndex++;
    _navigateTabTo(page, tab, tab.history[tab.historyIndex],
        recordHistory: false);
  }

  void _goUp() {
    final page = _tabController.selectedPage;
    final tab = _activeTab;
    if (page == null || tab == null) return;
    final parent = _backend.parentPath(tab.currentPath);
    if (parent != null) {
      _navigateTabTo(page, tab, parent);
    }
  }

  void _refresh() {
    final page = _tabController.selectedPage;
    final tab = _activeTab;
    if (page == null || tab == null) return;
    _navigateTabTo(page, tab, tab.currentPath, recordHistory: false);
  }

  void _switchToVirtualFallback() {
    setState(() {
      _backend = createVirtualFileBackend();
    });
    final page = _tabController.selectedPage;
    final tab = _activeTab;
    if (page != null && tab != null) {
      tab.history.clear();
      tab.historyIndex = -1;
      _navigateTabTo(page, tab, _backend.homePath, recordHistory: true);
    }
  }

  Future<void> _handleLocationSubmitted(String rawInput) async {
    final page = _tabController.selectedPage;
    final tab = _activeTab;
    if (page == null || tab == null) return;
    final target = rawInput.trim();
    if (target.isEmpty) return;
    final exists = await _backend.directoryExists(target);
    if (!mounted) return;
    if (!exists) {
      _showToast('Folder not found: $target');
      return;
    }
    await _navigateTabTo(page, tab, target);
  }

  void _handleItemActivated(
    AdwTabPage page,
    _FileTabState tab,
    DemoFileEntry entry,
  ) {
    if (entry.isDirectory) {
      _navigateTabTo(page, tab, entry.path);
      return;
    }
    if (_backend.isVirtual) {
      _showPropertiesDialog(entry);
      return;
    }
    AdwPortal.openUri(Uri.file(entry.path).toString()).then((result) {
      if (mounted && !result.isGranted) {
        _showToast(
          result.errorMessage ?? 'Could not open ${entry.name}',
        );
      }
    });
  }

  List<DemoFileEntry> _sortedEntries(_FileTabState tab) {
    final query = tab.filterQuery.trim().toLowerCase();
    final filtered = tab.rawEntries.where((entry) {
      if (!_showHidden && entry.isHidden) return false;
      if (query.isNotEmpty && !entry.name.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }
      int cmp;
      switch (_sortOption) {
        case _SortOption.nameAsc:
          cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case _SortOption.nameDesc:
          cmp = b.name.toLowerCase().compareTo(a.name.toLowerCase());
        case _SortOption.sizeDesc:
          cmp = b.sizeBytes.compareTo(a.sizeBytes);
          if (cmp == 0) {
            cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          }
        case _SortOption.modifiedDesc:
          final am = a.modified ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bm = b.modified ?? DateTime.fromMillisecondsSinceEpoch(0);
          cmp = bm.compareTo(am);
          if (cmp == 0) {
            cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          }
        case _SortOption.modifiedAsc:
          final am = a.modified ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bm = b.modified ?? DateTime.fromMillisecondsSinceEpoch(0);
          cmp = am.compareTo(bm);
          if (cmp == 0) {
            cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          }
        case _SortOption.typeAsc:
          final extA = _fileExtension(a);
          final extB = _fileExtension(b);
          cmp = extA.compareTo(extB);
          if (cmp == 0) {
            cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          }
      }
      return cmp;
    });

    return filtered;
  }

  static String _fileExtension(DemoFileEntry entry) {
    if (entry.isDirectory) return '';
    final dot = entry.name.lastIndexOf('.');
    if (dot <= 0) return '';
    return entry.name.substring(dot + 1).toLowerCase();
  }

  void _openTabOverview() {
    if (widget.controller != null) {
      widget.controller!.setOverviewOpen(true);
    } else if (mounted && !_overviewOpen) {
      setState(() => _overviewOpen = true);
    }
  }

  void _ensureFolderCountsLoaded(
    _FileTabState tab,
    List<DemoFileEntry> selectedEntries,
  ) {
    for (final entry in selectedEntries) {
      if (!entry.isDirectory) continue;
      final path = entry.path;
      if (_dirItemCountCache.containsKey(path) ||
          _dirCountPending.contains(path)) {
        continue;
      }
      _dirCountPending.add(path);
      _backend.countDirectoryItems(path).then((count) {
        _dirCountPending.remove(path);
        if (!mounted || count == null) return;
        _dirItemCountCache[path] = count;
        tab.notify();
      });
    }
  }

  String _buildSelectionStatusText(List<DemoFileEntry> selectedEntries) {
    if (selectedEntries.length == 1) {
      final entry = selectedEntries.first;
      if (entry.isDirectory) {
        final count = _dirItemCountCache[entry.path];
        if (count != null) {
          return '"${entry.name}" selected (contains $count ${count == 1 ? 'item' : 'items'})';
        }
        return '"${entry.name}" selected';
      }
      return '"${entry.name}" selected (${formatFileSize(entry.sizeBytes)})';
    }

    int folderCount = 0;
    int fileCount = 0;
    int totalFileBytes = 0;
    int totalFolderItems = 0;
    bool allFolderCountsCached = true;

    for (final entry in selectedEntries) {
      if (entry.isDirectory) {
        folderCount++;
        final count = _dirItemCountCache[entry.path];
        if (count == null) {
          allFolderCountsCached = false;
        } else {
          totalFolderItems += count;
        }
      } else {
        fileCount++;
        totalFileBytes += entry.sizeBytes;
      }
    }

    if (fileCount == 0) {
      if (allFolderCountsCached) {
        return '$folderCount folders selected (containing a total of $totalFolderItems ${totalFolderItems == 1 ? 'item' : 'items'})';
      }
      return '$folderCount folders selected';
    }
    if (folderCount == 0) {
      return '$fileCount files selected (${formatFileSize(totalFileBytes)})';
    }
    return '${selectedEntries.length} items selected (${formatFileSize(totalFileBytes)})';
  }

  void _showToast(String message) {
    AdwToastOverlay.maybeOf(context)?.addToast(
      AdwToast(title: Text(message)),
    );
  }

  Future<void> _handleExternalDrop(
    _FileTabState tab,
    List<String> files,
    String? text, {
    String? targetDir,
    String? targetLabel,
  }) async {
    final destDir = targetDir ?? tab.currentPath;
    final destLabel = targetLabel ?? tab.folderTitle(_backend);
    try {
      if (files.isNotEmpty) {
        final count = await _backend.movePaths(files, destDir);
        _refresh();
        _showToast(
          count > 0
              ? 'Moved $count ${count == 1 ? 'item' : 'items'} to $destLabel'
              : 'Already in this folder',
        );
      } else if (text != null && text.trim().isNotEmpty) {
        final created = await _backend.createTextFile(
          destDir,
          'Dropped Text.txt',
          text,
        );
        _refresh();
        _showToast('Saved dropped text as $created');
      }
    } catch (e) {
      _showToast('Move failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          _dropTargetFolderKey = null;
          _activeDraggedPaths = const {};
        });
      }
    }
  }

  void _handleItemDragStart(
    _FileTabState tab,
    DemoFileEntry entry,
    Offset globalPos,
  ) {
    if (!tab.selectedKeys.contains(entry.path)) {
      tab.selectedKeys = {entry.path};
      tab.notify();
    }
    if (_backend.isVirtual) {
      _activeDraggedPaths = {entry.path};
      AdwDragAndDrop.startDrag(text: entry.path, position: globalPos).whenComplete(() {
        if (mounted) {
          _activeDraggedPaths = const {};
        }
      });
      return;
    }
    final dragPaths =
        tab.selectedKeys.whereType<String>().toList(growable: false);
    final files = dragPaths.isNotEmpty ? dragPaths : <String>[entry.path];
    _activeDraggedPaths = files.toSet();
    AdwDragAndDrop.startDrag(
      files: files,
      text: files.length == 1 ? entry.name : null,
      position: globalPos,
    ).whenComplete(() {
      if (mounted) {
        _activeDraggedPaths = const {};
      }
    });
  }

  Future<void> _importFilesWithPicker(_FileTabState tab) async {
    final result = await AdwPortal.openFiles(
      title: 'Import Files',
      multiple: true,
    );
    if (!mounted) return;
    if (result.isGranted && (result.value?.isNotEmpty ?? false)) {
      try {
        final count = await _backend.importExternalPaths(
          result.value!,
          tab.currentPath,
        );
        _refresh();
        _showToast(
          count > 0
              ? 'Copied $count ${count == 1 ? 'item' : 'items'} into ${tab.folderTitle(_backend)}'
              : 'No new items imported',
        );
      } catch (e) {
        _showToast('Import failed: $e');
      }
    } else if (result.isUnsupported) {
      _showToast('Native file picker is not supported on this platform');
    } else if (result.isError) {
      _showToast(result.errorMessage ?? 'File picker failed');
    }
  }

  Future<void> _openFolderWithPicker() async {
    final result = await AdwPortal.openFiles(
      title: 'Open Folder',
      directory: true,
    );
    if (!mounted) return;
    if (result.isGranted && (result.value?.isNotEmpty ?? false)) {
      final page = _tabController.selectedPage;
      final tab = _activeTab;
      if (page != null && tab != null) {
        _navigateTabTo(page, tab, result.value!.first);
      }
    } else if (result.isUnsupported) {
      _showToast('Native folder picker is not supported on this platform');
    } else if (result.isError) {
      _showToast(result.errorMessage ?? 'Folder picker failed');
    }
  }

  Future<void> _saveCopyWithPicker(DemoFileEntry entry) async {
    if (kIsWeb) {
      final bytes = await _backend.readFileBytes(entry.path);
      final res = await AdwPortal.saveFileBytes(
        fileName: entry.name,
        bytes: bytes ?? const [],
      );
      if (!mounted) return;
      if (res.isGranted) {
        _showToast('Downloaded ${entry.name}');
      } else if (res.isError) {
        _showToast(res.errorMessage ?? 'Download failed');
      }
      return;
    }
    final result = await AdwPortal.saveFile(
      title: 'Save Copy As',
      currentName: entry.name,
    );
    if (!mounted) return;
    final targetPath = result.value;
    if (result.isGranted && targetPath != null && targetPath.isNotEmpty) {
      try {
        await _backend.exportFileTo(entry.path, targetPath);
        _showToast('Saved copy to $targetPath');
      } catch (e) {
        _showToast('Could not save copy: $e');
      }
    } else if (result.isUnsupported) {
      _showToast('Save dialog is not supported on this platform');
    } else if (result.isError) {
      _showToast(result.errorMessage ?? 'Save dialog failed');
    }
  }

  Future<void> _shareEntry(DemoFileEntry entry) async {
    final res = await AdwPortal.share(
      title: entry.name,
      filePaths: _backend.isVirtual ? const [] : [entry.path],
      text: _backend.isVirtual ? entry.path : null,
    );
    if (!mounted) return;
    if (res.isUnsupported) {
      _showToast('Sharing is not supported on this platform');
    } else if (res.isDenied || res.isError) {
      _showToast(res.errorMessage ?? 'Could not share ${entry.name}');
    }
  }

  void _toggleFilterBar() {
    final tab = _activeTab;
    if (tab == null) return;
    if (tab.filterVisible || _pathBarController.isSearching) {
      tab.filterVisible = false;
      tab.filterQuery = '';
      _pathBarController.cancelSearch();
    } else {
      tab.filterVisible = true;
      _pathBarController.beginSearch(tab.filterQuery);
    }
    tab.notify();
    setState(() {});
  }

  void _showFolderMenuPopover(BuildContext anchorContext, GlobalKey ownerKey) {
    final box = ownerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchorRect = box.localToGlobal(Offset.zero) & box.size;
    final tab = _activeTab;
    if (tab == null) return;
    final currentPath = tab.currentPath;
    final isBookmarked = _bookmarkedPaths.contains(currentPath);
    final isStarred = _starredPaths.contains(currentPath);

    showAdwPopover(
      context: anchorContext,
      anchorRect: anchorRect,
      owner: ownerKey,
      parentAnchor: AdwPopoverAnchor.bottom,
      childAnchor: AdwPopoverAnchor.top,
      offset: const Offset(0, 4),
      constraints: const BoxConstraints(minWidth: 230, maxWidth: 270),
      builder: (popoverContext, handle) {
        final theme = AdwTheme.of(popoverContext);
        final shortcutStyle = theme.typography.body.copyWith(
          color: theme.colors.secondaryForeground,
          fontSize: 13.0,
        );

        return AdwPopoverSurface(
          arrowSide: AdwPopoverArrowSide.top,
          child: SizedBox(
            width: 245,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdwPopoverMenuItem(
                  label: 'New Folder…',
                  trailing: Text('Shift+Ctrl+N', style: shortcutStyle),
                  onTap: () {
                    handle.dismiss();
                    _promptNewFolder();
                  },
                ),
                AdwPopoverMenuItem(
                  label: 'Import Files…',
                  onTap: () {
                    handle.dismiss();
                    _importFilesWithPicker(tab);
                  },
                ),
                if (!_backend.isVirtual)
                  AdwPopoverMenuItem(
                    label: 'Open Folder…',
                    onTap: () {
                      handle.dismiss();
                      _openFolderWithPicker();
                    },
                  ),
                AdwPopoverMenuItem(
                  label: 'New Document',
                  trailing: Icon(
                    AdwIcons.go_next_symbolic,
                    size: 14,
                    color: theme.colors.secondaryForeground,
                  ),
                  onTap: () {
                    handle.dismiss();
                    _showToast('New Document is not available in this demo');
                  },
                ),
                AdwPopoverMenuItem(
                  label: 'Open With…',
                  onTap: () {
                    handle.dismiss();
                    if (_backend.isVirtual) {
                      _showToast('Open With… is not available in virtual mode');
                    } else {
                      AdwPortal.share(
                        title: tab.folderTitle(_backend),
                        filePaths: [currentPath],
                      );
                    }
                  },
                ),
                const AdwPopoverDivider(),
                AdwPopoverMenuItem(
                  label: 'Reload',
                  trailing: Text('F5', style: shortcutStyle),
                  onTap: () {
                    handle.dismiss();
                    _refresh();
                  },
                ),
                AdwPopoverMenuItem(
                  label: isBookmarked
                      ? 'Remove from Bookmarks'
                      : 'Add to Bookmarks',
                  onTap: () {
                    handle.dismiss();
                    if (!_bookmarkedPaths.add(currentPath)) {
                      _bookmarkedPaths.remove(currentPath);
                      _showToast('Removed from Bookmarks');
                    } else {
                      _showToast('Added to Bookmarks');
                    }
                  },
                ),
                AdwPopoverMenuItem(
                  label: isStarred ? 'Unstar Folder' : 'Star Folder',
                  onTap: () {
                    handle.dismiss();
                    if (!_starredPaths.add(currentPath)) {
                      _starredPaths.remove(currentPath);
                      _showToast('Removed from Starred');
                    } else {
                      _showToast('Added to Starred');
                    }
                    _notifyViewPrefsChanged();
                  },
                ),
                AdwPopoverMenuItem(
                  label: 'Copy Location',
                  onTap: () {
                    handle.dismiss();
                    Clipboard.setData(ClipboardData(text: currentPath));
                    _showToast('Copied location to clipboard');
                  },
                ),
                const AdwPopoverDivider(),
                AdwPopoverMenuItem(
                  label: 'Paste',
                  onTap: () {
                    handle.dismiss();
                    _showToast('Nothing to paste');
                  },
                ),
                AdwPopoverMenuItem(
                  label: 'Select All',
                  onTap: () {
                    handle.dismiss();
                    final entries = _sortedEntries(tab);
                    tab.selectedKeys = {for (final e in entries) e.path};
                    tab.notify();
                  },
                ),
                const AdwPopoverDivider(),
                AdwPopoverMenuItem(
                  label: 'Properties',
                  trailing: Text('Alt+Enter', style: shortcutStyle),
                  onTap: () {
                    handle.dismiss();
                    _showCurrentFolderProperties();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildViewOptionsMenu(
    BuildContext popoverContext,
    AdwPopoverHandle handle,
  ) {
    final theme = AdwTheme.of(popoverContext);
    final shortcutStyle = theme.typography.body.copyWith(
      color: theme.colors.secondaryForeground,
      fontSize: 13.0,
    );

    return StatefulBuilder(
      builder: (context, setMenuState) => AdwPopoverSurface(
        arrowSide: AdwPopoverArrowSide.none,
        child: SizedBox(
          width: 230,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    Text('Icon Size', style: theme.typography.body),
                    const Spacer(),
                    AdwButton.flat(
                      width: 28,
                      height: 28,
                      padding: EdgeInsets.zero,
                      onPressed: _zoomLevel.canZoomOut
                          ? () {
                              _zoomLevel = _zoomLevel.zoomOut();
                              _notifyViewPrefsChanged();
                              setMenuState(() {});
                            }
                          : null,
                      child: const Icon(
                        AdwIcons.zoom_out_symbolic,
                        size: 15,
                      ),
                    ),
                    const SizedBox(width: 2),
                    AdwButton.flat(
                      width: 28,
                      height: 28,
                      padding: EdgeInsets.zero,
                      onPressed: _zoomLevel.canZoomIn
                          ? () {
                              _zoomLevel = _zoomLevel.zoomIn();
                              _notifyViewPrefsChanged();
                              setMenuState(() {});
                            }
                          : null,
                      child: const Icon(
                        AdwIcons.zoom_in_symbolic,
                        size: 15,
                      ),
                    ),
                  ],
                ),
              ),
              const AdwPopoverDivider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                child: Text(
                  'Sort',
                  style: theme.typography.captionHeading.copyWith(
                    color: theme.colors.secondaryForeground,
                  ),
                ),
              ),
              for (final (option, label) in const [
                (_SortOption.nameAsc, 'A-Z'),
                (_SortOption.nameDesc, 'Z-A'),
                (_SortOption.modifiedDesc, 'Last Modified'),
                (_SortOption.modifiedAsc, 'First Modified'),
                (_SortOption.sizeDesc, 'Size'),
                (_SortOption.typeAsc, 'Type'),
              ])
                _PopoverRadioItem(
                  label: label,
                  selected: _sortOption == option,
                  onTap: () {
                    _sortOption = option;
                    _notifyViewPrefsChanged();
                    handle.dismiss();
                  },
                ),
              const AdwPopoverDivider(),
              AdwPopoverMenuItem(
                label: 'Show Hidden Files',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_showHidden) ...[
                      Icon(
                        AdwIcons.object_select_symbolic,
                        size: 15,
                        color: theme.colors.windowForeground,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text('Ctrl+H', style: shortcutStyle),
                  ],
                ),
                onTap: () {
                  _showHidden = !_showHidden;
                  _notifyViewPrefsChanged();
                  handle.dismiss();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _promptNewFolder() async {
    final tab = _activeTab;
    if (tab == null) return;
    final existingNames = {for (final e in tab.rawEntries) e.name};
    final name = await showAdwDialog<String>(
      context: context,
      builder: (_) => _NewFolderDialog(existingNames: existingNames),
    );
    if (name == null || name.isEmpty) return;

    try {
      await _backend.createFolder(tab.currentPath, name);
      _refresh();
    } catch (e) {
      _showToast('Could not create folder: $e');
    }
  }

  Future<void> _promptRename(DemoFileEntry entry) async {
    final tab = _activeTab;
    if (tab == null) return;
    final existingNames = {
      for (final e in tab.rawEntries)
        if (e.path != entry.path) e.name,
    };

    Rect? anchorRect = tab.itemViewController.itemGlobalRect(entry.path);
    if (anchorRect == null) {
      final box = context.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        final center = box.localToGlobal(box.size.center(Offset.zero));
        anchorRect = Rect.fromCenter(center: center, width: 1.0, height: 1.0);
      } else {
        anchorRect = const Rect.fromLTWH(200, 200, 1, 1);
      }
    }

    showAdwPopover(
      context: context,
      anchorRect: anchorRect,
      owner: Object(),
      parentAnchor: AdwPopoverAnchor.bottom,
      childAnchor: AdwPopoverAnchor.top,
      offset: const Offset(0, 4),
      constraints: const BoxConstraints(minWidth: 290.0, maxWidth: 320.0),
      builder: (popoverContext, handle) {
        return AdwPopoverSurface(
          arrowSide: AdwPopoverArrowSide.top,
          child: _RenamePopoverContent(
            entry: entry,
            existingNames: existingNames,
            onRename: (newName) async {
              handle.dismiss();
              try {
                await _backend.renameEntry(entry.path, newName);
                _refresh();
              } catch (e) {
                _showToast('Could not rename ${entry.name}: $e');
              }
            },
          ),
        );
      },
    );
  }

  Future<void> _confirmDelete(DemoFileEntry entry) async {
    final result = await showAdwAlertDialog<String>(
      context: context,
      heading: Text('Delete "${entry.name}"?'),
      body: Text(
        entry.isDirectory
            ? 'This will permanently delete the folder and its contents.'
            : 'This will permanently delete this file.',
      ),
      actions: [
        AdwButton(
          onPressed: () =>
              Navigator.of(context, rootNavigator: true).pop('cancel'),
          child: const Text('Cancel'),
        ),
        AdwButton.destructive(
          onPressed: () =>
              Navigator.of(context, rootNavigator: true).pop('delete'),
          child: const Text('Delete'),
        ),
      ],
    );
    if (result != 'delete') return;

    try {
      await _backend.deleteEntry(entry);
      _refresh();
    } catch (e) {
      _showToast('Could not delete ${entry.name}: $e');
    }
  }

  void _showCurrentFolderProperties() {
    final tab = _activeTab;
    if (tab == null) return;
    final visibleCount = _sortedEntries(tab).length;
    final folderName = tab.folderTitle(_backend);
    _showItemPropertiesModal(
      name: folderName,
      typeLabel: 'Folder',
      icon: iconForEntry(
        DemoFileEntry(
          path: tab.currentPath,
          name: folderName,
          isDirectory: true,
        ),
      ),
      location: tab.currentPath,
      parentLocation: _backend.parentPath(tab.currentPath),
      sizeOrContentsLabel: 'Contents',
      sizeOrContentsValue:
          '$visibleCount ${visibleCount == 1 ? 'item' : 'items'}',
    );
  }

  void _showPropertiesDialog(DemoFileEntry entry) {
    _showItemPropertiesModal(
      name: entry.name,
      typeLabel: entry.isDirectory ? 'Folder' : 'File',
      icon: iconForEntry(entry),
      location: entry.path,
      parentLocation: _backend.parentPath(entry.path),
      sizeOrContentsLabel: entry.isDirectory ? 'Type' : 'Size',
      sizeOrContentsValue:
          entry.isDirectory ? 'Folder' : formatFileSize(entry.sizeBytes),
      modified: entry.modified,
    );
  }

  void _showItemPropertiesModal({
    required String name,
    required String typeLabel,
    required AdwFullColorIconData icon,
    required String location,
    String? parentLocation,
    required String sizeOrContentsLabel,
    required String sizeOrContentsValue,
    DateTime? modified,
  }) {
    showAdwAboutDialog(
      context: context,
      applicationIcon: AdwFullColorIcon(icon, size: 96),
      applicationName: name,
      developerName: sizeOrContentsValue,
      contentHeight: 520,
      sections: [
        AdwAboutSection(
          properties: [
            AdwAboutProperty(
              title: 'Type',
              value: typeLabel,
            ),
            if (parentLocation != null)
              AdwAboutProperty(
                title: 'Parent Folder',
                value: parentLocation,
                copyOnTap: true,
              ),
            AdwAboutProperty(
              title: 'Location',
              value: location,
              copyOnTap: true,
            ),
            if (modified != null)
              AdwAboutProperty(
                title: 'Modified',
                value:
                    '${formatModifiedDate(modified)} (${formatRelativeModified(modified)})',
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildTabBody(BuildContext context, _FileTabState tab) {
    final theme = AdwTheme.of(context);
    final entries = _sortedEntries(tab);
    final isMobilePlatform = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final page = _tabController.pages.cast<AdwTabPage?>().firstWhere(
          (p) => p?.userData == tab,
          orElse: () => null,
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobileLayout = constraints.maxWidth <= 600.0;

        return AdwDropTarget(
          onDragMove: (globalPos) {
            final hitKey =
                tab.itemViewController.itemKeyAtGlobalPosition(globalPos);
            DemoFileEntry? hitFolder;
            if (hitKey is String && !_activeDraggedPaths.contains(hitKey)) {
              for (final e in entries) {
                if (e.path == hitKey && e.isDirectory) {
                  hitFolder = e;
                  break;
                }
              }
            }
            final nextKey = hitFolder?.path;
            if (nextKey != _dropTargetFolderKey) {
              setState(() {
                _dropTargetFolderKey = nextKey;
              });
            }
          },
          onDragStateChanged: (over) {
            if (!over && _dropTargetFolderKey != null) {
              setState(() {
                _dropTargetFolderKey = null;
              });
            }
          },
          onDropAt: (files, text, globalPos) {
            final hitKey = _dropTargetFolderKey ??
                tab.itemViewController.itemKeyAtGlobalPosition(globalPos);
            DemoFileEntry? hitFolder;
            if (hitKey is String && !_activeDraggedPaths.contains(hitKey)) {
              for (final e in entries) {
                if (e.path == hitKey && e.isDirectory) {
                  hitFolder = e;
                  break;
                }
              }
            }
            _handleExternalDrop(
              tab,
              files,
              text,
              targetDir: hitFolder?.path ?? tab.currentPath,
              targetLabel: hitFolder?.name ?? tab.folderTitle(_backend),
            );
          },
          child: Stack(
            children: [
            if (tab.errorMessage != null)
              Center(
                child: AdwStatusPage(
                  icon: Icon(
                    AdwIcons.dialog_warning_symbolic,
                    size: 72,
                    color: theme.colors.statusIconColor,
                  ),
                  title: const Text('Unable to Open Folder'),
                  description: Text(tab.errorMessage!),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AdwButton.pill(
                        style: AdwButtonStyle.suggested,
                        onPressed: _refresh,
                        child: const Text('Retry'),
                      ),
                      const SizedBox(width: 12),
                      AdwButton.pill(
                        onPressed: _switchToVirtualFallback,
                        child: const Text('Browse Virtual Folder'),
                      ),
                    ],
                  ),
                ),
              )
            else
              AdwItemView<DemoFileEntry>(
                controller: tab.itemViewController,
                dropTargetKey: _dropTargetFolderKey,
                items: entries,
                itemKey: (entry) => entry.path,
                titleBuilder: (entry) => entry.name,
                subtitleBuilder: (entry) => entry.isDirectory
                    ? null
                    : formatFileSize(entry.sizeBytes),
                iconBuilder: (context, entry, iconSize) => AdwFullColorIcon(
                  iconForEntry(entry),
                  size: iconSize,
                ),
                mode: _viewMode,
                zoomLevel: _zoomLevel,
                selectedKeys: tab.selectedKeys,
                singleClickActivate: isMobilePlatform,
                onSelectionChanged: (keys) {
                  tab.selectedKeys = keys;
                  final selectedEntries = entries
                      .where((e) => keys.contains(e.path))
                      .toList(growable: false);
                  _ensureFolderCountsLoaded(tab, selectedEntries);
                  tab.notify();
                },
                onItemActivated: (entry) {
                  if (page != null) {
                    _handleItemActivated(page, tab, entry);
                  }
                },
                onItemDragStart: (entry, globalPos) =>
                    _handleItemDragStart(tab, entry, globalPos),
                sortColumnIndex: _sortOption.listColumnIndex,
                sortAscending: _sortOption.isAscending,
                onSortChanged: (colIndex, ascending) {
                  _sortOption = switch (colIndex) {
                    0 => ascending ? _SortOption.nameAsc : _SortOption.nameDesc,
                    1 => _SortOption.sizeDesc,
                    _ => ascending
                        ? _SortOption.modifiedAsc
                        : _SortOption.modifiedDesc,
                  };
                  _notifyViewPrefsChanged();
                },
                columns: [
                  AdwItemViewColumn<DemoFileEntry>(
                    label: 'Size',
                    width: 96,
                    minViewportWidth: 360,
                    cellBuilder: (context, entry) => Text(
                      entry.isDirectory
                          ? '—'
                          : formatFileSize(entry.sizeBytes),
                    ),
                  ),
                  AdwItemViewColumn<DemoFileEntry>(
                    label: 'Modified',
                    width: 132,
                    minViewportWidth: 500,
                    cellBuilder: (context, entry) =>
                        Text(formatRelativeModified(entry.modified)),
                  ),
                  AdwItemViewColumn<DemoFileEntry>(
                    label: '',
                    width: 38,
                    alignment: Alignment.center,
                    sortable: false,
                    minViewportWidth: 0,
                    cellBuilder: (context, entry) {
                      final isStarred = _starredPaths.contains(entry.path);
                      return _AnimatedStarButton(
                        key: ValueKey<String>('star_${entry.path}'),
                        isStarred: isStarred,
                        onTap: () => _toggleStarred(entry),
                      );
                    },
                  ),
                ],
                itemContextMenuBuilder: (context, entry, handle) => [
                  AdwPopoverMenuItem(
                    label: 'Open',
                    onTap: () {
                      handle.dismiss();
                      if (page != null) {
                        _handleItemActivated(page, tab, entry);
                      }
                    },
                  ),
                  if (entry.isDirectory)
                    AdwPopoverMenuItem(
                      label: 'Open in New Tab',
                      onTap: () {
                        handle.dismiss();
                        _openNewTab(entry.path);
                      },
                    ),
                  AdwPopoverMenuItem(
                    label: 'Rename…',
                    onTap: () {
                      handle.dismiss();
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) _promptRename(entry);
                      });
                    },
                  ),
                  AdwPopoverMenuItem(
                    label: 'Copy Path',
                    onTap: () {
                      handle.dismiss();
                      Clipboard.setData(ClipboardData(text: entry.path));
                      _showToast('Copied path to clipboard');
                    },
                  ),
                  if (!entry.isDirectory)
                    AdwPopoverMenuItem(
                      label: 'Save Copy As…',
                      onTap: () {
                        handle.dismiss();
                        _saveCopyWithPicker(entry);
                      },
                    ),
                  AdwPopoverMenuItem(
                    label: 'Share / Open With…',
                    onTap: () {
                      handle.dismiss();
                      _shareEntry(entry);
                    },
                  ),
                  AdwPopoverMenuItem(
                    label: 'Properties',
                    onTap: () {
                      handle.dismiss();
                      _showPropertiesDialog(entry);
                    },
                  ),
                  const AdwPopoverDivider(),
                  AdwPopoverMenuItem(
                    label: 'Delete…',
                    onTap: () {
                      handle.dismiss();
                      _confirmDelete(entry);
                    },
                  ),
                ],
                backgroundContextMenuBuilder: (context, handle) => [
                  AdwPopoverMenuItem(
                    label: 'New Folder…',
                    onTap: () {
                      handle.dismiss();
                      _promptNewFolder();
                    },
                  ),
                  AdwPopoverMenuItem(
                    label: 'Import Files…',
                    onTap: () {
                      handle.dismiss();
                      _importFilesWithPicker(tab);
                    },
                  ),
                  AdwPopoverMenuItem(
                    label: 'Refresh',
                    onTap: () {
                      handle.dismiss();
                      _refresh();
                    },
                  ),
                  AdwPopoverMenuItem(
                    label: 'Select All',
                    onTap: () {
                      handle.dismiss();
                      tab.selectedKeys = {for (final e in entries) e.path};
                      tab.notify();
                    },
                  ),
                  const AdwPopoverDivider(),
                  AdwPopoverMenuItem(
                    label: _showHidden
                        ? 'Hide Hidden Files'
                        : 'Show Hidden Files',
                    onTap: () {
                      handle.dismiss();
                      _showHidden = !_showHidden;
                      _notifyViewPrefsChanged();
                    },
                  ),
                ],
                emptyState: (tab.loading || !tab.hasLoadedOnce)
                    ? const SizedBox.shrink()
                    : Center(
                        child: AdwStatusPage(
                          icon: Icon(
                            AdwIcons.folder_open_symbolic,
                            size: 72,
                            color: theme.colors.statusIconColor,
                          ),
                          title: Text(
                            tab.filterQuery.isNotEmpty
                                ? 'No Matching Items'
                                : 'Folder Is Empty',
                          ),
                          description: Text(
                            tab.filterQuery.isNotEmpty
                                ? 'Try a different filter query.'
                                : 'Right-click or use the menu to create a new folder.',
                          ),
                        ),
                      ),
              ),
            if (tab.errorMessage == null && tab.selectedKeys.isNotEmpty)
              () {
                final selectedEntries = entries
                    .where((e) => tab.selectedKeys.contains(e.path))
                    .toList(growable: false);
                if (selectedEntries.isEmpty) {
                  return const SizedBox.shrink();
                }
                if (selectedEntries.any(
                  (e) =>
                      e.isDirectory &&
                      !_dirItemCountCache.containsKey(e.path) &&
                      !_dirCountPending.contains(e.path),
                )) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      _ensureFolderCountsLoaded(tab, selectedEntries);
                    }
                  });
                }
                return Positioned(
                  right: 8,
                  bottom: isMobileLayout
                      ? 8.0
                      : 8.0 + adwBottomSystemInset(context),
                  child: IgnorePointer(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: math.max(120.0, constraints.maxWidth - 24.0),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colors.popoverBackground,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: theme.colors.borderColor,
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AdwColors.colorMixTransparent(
                                AdwColors.dark5,
                                theme.colors.isDark ? 0.28 : 0.10,
                              ),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          _buildSelectionStatusText(selectedEntries),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.typography.body.copyWith(
                            color: theme.colors.windowForeground,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }(),
          ],
        ),
        );
      },
    );
  }

  bool _canInterceptBack(bool overviewOpen, _FileTabState? activeTab) =>
      overviewOpen ||
      _pathBarController.isSearching ||
      _pathBarController.isEditing ||
      (activeTab?.canGoBack ?? false);

  void _handleSystemBack(bool overviewOpen, _FileTabState? activeTab) {
    if (overviewOpen) {
      if (widget.controller != null) {
        widget.controller!.setOverviewOpen(false);
      } else {
        setState(() => _overviewOpen = false);
      }
      return;
    }
    if (_pathBarController.isSearching) {
      _pathBarController.cancelSearch();
      return;
    }
    if (_pathBarController.isEditing) {
      _pathBarController.cancelEditing();
      return;
    }
    if (activeTab?.canGoBack ?? false) {
      _goBack();
    }
  }

  @override
  Widget build(BuildContext context) {
    final splitScope = AdwNavigationSplitViewScope.maybeOf(context);
    final isCollapsed = splitScope?.isCollapsed ?? false;
    final isMobilePlatform = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final activeTab = _activeTab;
    final currentPath = activeTab?.currentPath ?? _backend.homePath;

    final Widget shortcutsChild = CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyL, control: true): () =>
            _pathBarController.beginEditing(currentPath),
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _toggleFilterBar,
        const SingleActivator(LogicalKeyboardKey.keyH, control: true): () {
          _showHidden = !_showHidden;
          _notifyViewPrefsChanged();
        },
        const SingleActivator(
          LogicalKeyboardKey.keyN,
          control: true,
          shift: true,
        ): _promptNewFolder,
        const SingleActivator(LogicalKeyboardKey.enter, alt: true):
            _showCurrentFolderProperties,
        const SingleActivator(LogicalKeyboardKey.f2): () {
          final tab = _activeTab;
          if (tab == null || tab.selectedKeys.length != 1) return;
          final targetKey = tab.selectedKeys.first;
          final entry = tab.rawEntries.cast<DemoFileEntry?>().firstWhere(
                (e) => e?.path == targetKey,
                orElse: () => null,
              );
          if (entry != null) {
            _promptRename(entry);
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): _goBack,
        const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true):
            _goForward,
        const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): _goUp,
        const SingleActivator(LogicalKeyboardKey.f5): _refresh,
        const SingleActivator(LogicalKeyboardKey.keyR, control: true): _refresh,
        const SingleActivator(
          LogicalKeyboardKey.keyO,
          control: true,
          shift: true,
        ): _openTabOverview,
        const SingleActivator(LogicalKeyboardKey.equal, control: true): () {
          _zoomLevel = _zoomLevel.zoomIn();
          _notifyViewPrefsChanged();
        },
        const SingleActivator(LogicalKeyboardKey.minus, control: true): () {
          _zoomLevel = _zoomLevel.zoomOut();
          _notifyViewPrefsChanged();
        },
        const SingleActivator(LogicalKeyboardKey.digit0, control: true): () {
          _zoomLevel = AdwItemZoomLevel.medium;
          _notifyViewPrefsChanged();
        },
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isMobileLayout = constraints.maxWidth <= 600.0;

          final pathBar = AdwPathBar(
            controller: _pathBarController,
            location: currentPath,
            progress: (activeTab?.loading ?? false) ? 0.65 : null,
            selectAllOnFocus: true,
            editOnCurrentSegmentTap: true,
            searchPlaceholder: 'Search current folder…',
            segments: _backend.buildBreadcrumbs(
              currentPath,
              (path, isHome) => Icon(
                isHome
                    ? (isMobilePlatform
                        ? AdwIcons.phone_symbolic
                        : AdwIcons.user_home_symbolic)
                    : AdwIcons.drive_harddisk_symbolic,
                size: 15,
              ),
            ),
            suffix: GestureDetector(
              key: _pathMenuButtonKey,
              behavior: HitTestBehavior.opaque,
              onTap: () => _showFolderMenuPopover(context, _pathMenuButtonKey),
              child: const MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Icon(AdwIcons.view_more_symbolic, size: 15),
              ),
            ),
            onSegmentPressed: (segment) {
              final page = _tabController.selectedPage;
              final tab = _activeTab;
              if (page != null && tab != null) {
                _navigateTabTo(page, tab, segment.value);
              }
            },
            onLocationSubmitted: _handleLocationSubmitted,
            onSearchChanged: (value) {
              final tab = _activeTab;
              if (tab == null) return;
              tab.filterQuery = value;
              tab.notify();
            },
            onSearchClosed: () {
              final tab = _activeTab;
              if (tab == null) return;
              tab.filterVisible = false;
              tab.filterQuery = '';
              tab.notify();
              if (mounted) setState(() {});
            },
          );

          final viewSplitButton = AdwSplitButton(
            isFlat: true,
            icon: Icon(
              _viewMode == AdwItemViewMode.grid
                  ? AdwIcons.view_list_symbolic
                  : AdwIcons.view_grid_symbolic,
              size: 16,
            ),
            onPressed: () {
              _viewMode = _viewMode == AdwItemViewMode.grid
                  ? AdwItemViewMode.list
                  : AdwItemViewMode.grid;
              _notifyViewPrefsChanged();
            },
            menuBuilder: _buildViewOptionsMenu,
          );

          final topBar = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AdwHeaderBar(
                isFlat: true,
                showWindowControls: true,
                showStartWindowControls: isCollapsed,
                showEndWindowControls: true,
                start: isMobileLayout
                    ? (isCollapsed && splitScope != null
                        ? AdwButton.flat(
                            width: 34,
                            height: 34,
                            padding: EdgeInsets.zero,
                            onPressed: splitScope.showSidebarPage,
                            child: const Icon(
                              AdwIcons.sidebar_show_symbolic,
                              size: 16,
                            ),
                          )
                        : null)
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AdwButton.flat(
                            width: 34,
                            height: 34,
                            padding: EdgeInsets.zero,
                            onPressed: (activeTab?.canGoBack ?? false)
                                ? _goBack
                                : null,
                            child: const Icon(
                              AdwIcons.go_previous_symbolic,
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 2),
                          AdwButton.flat(
                            width: 34,
                            height: 34,
                            padding: EdgeInsets.zero,
                            onPressed: (activeTab?.canGoForward ?? false)
                                ? _goForward
                                : null,
                            child: const Icon(
                              AdwIcons.go_next_symbolic,
                              size: 16,
                            ),
                          ),
                        ],
                      ),
                titleWidget: pathBar,
                end: isMobileLayout
                    ? AdwButton(
                        style: (activeTab?.filterVisible ?? false)
                            ? AdwButtonStyle.standard
                            : AdwButtonStyle.flat,
                        width: 34,
                        height: 34,
                        padding: EdgeInsets.zero,
                        onPressed: _toggleFilterBar,
                        child: const _SearchFolderIcon(size: 19),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AdwButton(
                            style: (activeTab?.filterVisible ?? false)
                                ? AdwButtonStyle.standard
                                : AdwButtonStyle.flat,
                            width: 34,
                            height: 34,
                            padding: EdgeInsets.zero,
                            onPressed: _toggleFilterBar,
                            child: const _SearchFolderIcon(size: 19),
                          ),
                          const SizedBox(width: 4),
                          viewSplitButton,
                        ],
                      ),
              ),
              if (!isMobileLayout)
                AdwTabBar(
                  controller: _tabController,
                  autohide: true,
                  isInline: true,
                ),
              if (_androidNeedsStoragePermission)
                AdwBanner(
                  title: const Text(
                    'Grant file access to display all files on Android',
                  ),
                  buttonLabel: 'Allow',
                  onButtonPressed: _requestAndroidStorageAccess,
                  revealed: true,
                ),
              if (_backend.isVirtual)
                AdwBanner(
                  title: Text(
                    kIsWeb
                        ? 'Web demo mode — browsing a virtual in-memory filesystem'
                        : 'Virtual demo mode — browsing an in-memory filesystem',
                  ),
                  revealed: true,
                ),
            ],
          );

          final toolbarView = AdwToolbarView(
            bottomSafeArea: !isMobileLayout,
            topBar: topBar,
            bottomBar: isMobileLayout
                ? AdwTabBottomBar(
                    controller: _tabController,
                    onOverviewPressed: _openTabOverview,
                    startActions: [
                      AdwButton.flat(
                        width: 34,
                        height: 34,
                        padding: EdgeInsets.zero,
                        onPressed: (activeTab?.canGoBack ?? false)
                            ? _goBack
                            : null,
                        child: const Icon(
                          AdwIcons.go_previous_symbolic,
                          size: 16,
                        ),
                      ),
                      AdwButton.flat(
                        width: 34,
                        height: 34,
                        padding: EdgeInsets.zero,
                        onPressed: (activeTab?.canGoForward ?? false)
                            ? _goForward
                            : null,
                        child: const Icon(
                          AdwIcons.go_next_symbolic,
                          size: 16,
                        ),
                      ),
                    ],
                    endActions: [
                      viewSplitButton,
                    ],
                  )
                : null,
            content: AdwTabView(
              controller: _tabController,
              onNewTabShortcut: () => _openNewTab(),
            ),
          );

          if (widget.controller != null) {
            return toolbarView;
          }

          return AdwTabOverview(
            controller: _tabController,
            open: _overviewOpen,
            onOpenChanged: (open) => setState(() => _overviewOpen = open),
            enableNewTab: true,
            onCreateTab: () => _openNewTab(),
            showThumbnailIcons: false,
            showStartWindowControls: isCollapsed,
            showEndWindowControls: true,
            child: toolbarView,
          );
        },
      ),
    );

    return ListenableBuilder(
      listenable: Listenable.merge([
        _pathBarController,
        if (widget.controller != null) widget.controller!.overviewOpen,
      ]),
      builder: (context, child) {
        final isOverviewOpen =
            widget.controller?.overviewOpen.value ?? _overviewOpen;
        final canIntercept = _canInterceptBack(isOverviewOpen, activeTab);
        return PopScope(
          canPop: !canIntercept,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            _handleSystemBack(isOverviewOpen, activeTab);
          },
          child: child!,
        );
      },
      child: shortcutsChild,
    );
  }
}

class _PopoverRadioItem extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PopoverRadioItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_PopoverRadioItem> createState() => _PopoverRadioItemState();
}

class _PopoverRadioItemState extends State<_PopoverRadioItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final fg = theme.colors.windowForeground;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered
                ? theme.colors.popoverItemHoverColor
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Container(
                width: 16,
                height: 16,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.selected
                        ? fg
                        : theme.colors.secondaryForeground
                            .withValues(alpha: 0.65),
                    width: 1.5,
                  ),
                ),
                child: widget.selected
                    ? Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: fg,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.typography.body,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchFolderIcon extends StatelessWidget {
  final double size;

  const _SearchFolderIcon({this.size = 19});

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ??
        AdwTheme.of(context).colors.windowForeground;
    return CustomPaint(
      size: Size.square(size),
      painter: _SearchFolderIconPainter(color: color),
    );
  }
}

class _SearchFolderIconPainter extends CustomPainter {
  final Color color;

  const _SearchFolderIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 16.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Folder outline open at bottom-right for the search lens.
    final folder = Path()
      ..moveTo(7.1 * s, 12.8 * s)
      ..lineTo(3.0 * s, 12.8 * s)
      ..quadraticBezierTo(2.0 * s, 12.8 * s, 2.0 * s, 11.8 * s)
      ..lineTo(2.0 * s, 3.8 * s)
      ..quadraticBezierTo(2.0 * s, 2.8 * s, 3.0 * s, 2.8 * s)
      ..lineTo(6.2 * s, 2.8 * s)
      ..lineTo(7.7 * s, 4.4 * s)
      ..lineTo(12.8 * s, 4.4 * s)
      ..quadraticBezierTo(13.8 * s, 4.4 * s, 13.8 * s, 5.4 * s)
      ..lineTo(13.8 * s, 7.6 * s);
    canvas.drawPath(folder, paint);

    // Magnifying glass in bottom-right notch.
    canvas.drawCircle(Offset(10.7 * s, 10.5 * s), 2.35 * s, paint);
    canvas.drawLine(
      Offset(12.4 * s, 12.2 * s),
      Offset(14.3 * s, 14.1 * s),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _SearchFolderIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _NewFolderDialog extends StatefulWidget {
  final Set<String> existingNames;

  const _NewFolderDialog({required this.existingNames});

  @override
  State<_NewFolderDialog> createState() => _NewFolderDialogState();
}

class _NewFolderDialogState extends State<_NewFolderDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? get _validationError {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains('/') || trimmed.contains('\\')) {
      return 'Folder names cannot contain slashes';
    }
    if (widget.existingNames.contains(trimmed)) {
      return 'A folder or file with this name already exists';
    }
    return null;
  }

  bool get _canSubmit {
    final trimmed = _controller.text.trim();
    return trimmed.isNotEmpty && _validationError == null;
  }

  void _submit() {
    if (!_canSubmit) return;
    Navigator.of(context, rootNavigator: true).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final error = _validationError;

    return AdwDialog(
      contentWidth: 420.0,
      title: 'New Folder',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AdwHeaderBar(
            isFlat: true,
            showWindowControls: true,
            showStartWindowControls: false,
            showEndWindowControls: true,
            titleWidget: AdwWindowTitle(title: 'New Folder'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdwPreferencesGroup(
                  children: [
                    AdwEntryRow(
                      title: const Text('Folder Name'),
                      controller: _controller,
                      showEditIcon: true,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _submit(),
                    ),
                  ],
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    error,
                    style: theme.typography.caption.copyWith(
                      color: theme.colors.destructiveColor,
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                Center(
                  child: AdwButton.pill(
                    style: AdwButtonStyle.suggested,
                    onPressed: _canSubmit ? _submit : null,
                    child: const Text('Create'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RenamePopoverContent extends StatefulWidget {
  final DemoFileEntry entry;
  final Set<String> existingNames;
  final ValueChanged<String> onRename;

  const _RenamePopoverContent({
    required this.entry,
    required this.existingNames,
    required this.onRename,
  });

  @override
  State<_RenamePopoverContent> createState() => _RenamePopoverContentState();
}

class _RenamePopoverContentState extends State<_RenamePopoverContent> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.entry.name);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.requestFocus();
      final name = _controller.text;
      int extent = name.length;
      if (!widget.entry.isDirectory) {
        final dot = name.lastIndexOf('.');
        if (dot > 0) {
          extent = dot;
        }
      }
      _controller.selection = TextSelection(baseOffset: 0, extentOffset: extent);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String? get _validationError {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains('/') || trimmed.contains('\\')) {
      return 'Names cannot contain slashes';
    }
    if (trimmed != widget.entry.name &&
        widget.existingNames.contains(trimmed)) {
      return 'An item with this name already exists';
    }
    return null;
  }

  bool get _canSubmit {
    final trimmed = _controller.text.trim();
    return trimmed.isNotEmpty &&
        trimmed != widget.entry.name &&
        _validationError == null;
  }

  void _submit() {
    if (!_canSubmit) return;
    widget.onRename(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final error = _validationError;

    return SizedBox(
      width: 300.0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.entry.isDirectory ? 'Rename Folder' : 'Rename File',
              textAlign: TextAlign.center,
              style: theme.typography.title4,
            ),
            const SizedBox(height: 12),
            AdwEntry(
              controller: _controller,
              focusNode: _focusNode,
              height: 36.0,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
            ),
            if (error != null) ...[
              const SizedBox(height: 6),
              Text(
                error,
                style: theme.typography.caption.copyWith(
                  color: theme.colors.destructiveColor,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: AdwButton.suggested(
                onPressed: _canSubmit ? _submit : null,
                child: const Text('Rename'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnimatedStarButton extends StatefulWidget {
  final bool isStarred;
  final VoidCallback onTap;

  const _AnimatedStarButton({
    super.key,
    required this.isStarred,
    required this.onTap,
  });

  @override
  State<_AnimatedStarButton> createState() => _AnimatedStarButtonState();
}

class _AnimatedStarButtonState extends State<_AnimatedStarButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final Color color = widget.isStarred
        ? theme.colors.windowForeground
        : (_hovered
            ? theme.colors.secondaryForeground
            : theme.colors.subtleIconForeground);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.all(6.0),
          child: AnimatedRotation(
            turns: widget.isStarred ? 0.2 : 0.0,
            duration: AdwCurves.resolve(
              context,
              const Duration(milliseconds: 200),
            ),
            curve: AdwCurves.standard,
            child: Icon(
              widget.isStarred
                  ? AdwIcons.starred_symbolic
                  : AdwIcons.non_starred_symbolic,
              size: 16,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}
