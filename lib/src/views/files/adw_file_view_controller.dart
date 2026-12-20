import 'dart:async';

import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import '../../adw_drag_drop.dart';
import '../../adw_portal.dart';
import '../../adw_storage.dart';
import 'adw_file_backend.dart';
import 'adw_file_entry.dart';
import 'adw_file_view_config.dart';

/// Per-tab navigation, selection, and watcher state for [AdwFileView].
class AdwFileTabState extends ChangeNotifier {
  final List<String> history = <String>[];
  int historyIndex = -1;
  String currentPath = '';
  List<AdwFileEntry> rawEntries = const <AdwFileEntry>[];
  Set<Object> selectedKeys = const <Object>{};
  bool loading = false;
  bool hasLoadedOnce = false;
  String? errorMessage;
  final AdwItemViewController itemViewController = AdwItemViewController();
  bool filterVisible = false;
  String filterQuery = '';
  int loadGeneration = 0;
  StreamSubscription<void>? watchSub;
  Timer? watchDebounce;

  bool get canGoBack => historyIndex > 0;
  bool get canGoForward =>
      historyIndex >= 0 && historyIndex < history.length - 1;

  String folderTitle(AdwFileBackend backend) {
    if (currentPath == backend.homePath) return backend.homeLabel;
    final sep = backend.pathSeparator;
    final trimmed = currentPath.endsWith(sep) && currentPath.length > 1
        ? currentPath.substring(0, currentPath.length - 1)
        : currentPath;
    final idx = trimmed.lastIndexOf(sep);
    if (idx == -1) return trimmed.isEmpty ? backend.homeLabel : trimmed;
    final last = trimmed.substring(idx + 1);
    return last.isEmpty ? trimmed : last;
  }

  void cancelWatch() {
    watchDebounce?.cancel();
    watchDebounce = null;
    watchSub?.cancel();
    watchSub = null;
  }

  void notify() => notifyListeners();

  @override
  void dispose() {
    cancelWatch();
    itemViewController.dispose();
    super.dispose();
  }
}

/// Controller for [AdwFileView] managing tabs, navigation, sorting, zoom,
/// directory watching, drag-and-drop, and file operations.
class AdwFileViewController extends ChangeNotifier {
  AdwFileBackend _backend;
  final AdwStorageProvider _storageProvider;
  final bool _ownsStorageProvider;
  final AdwFileViewConfig config;

  final AdwTabViewController tabController = AdwTabViewController();
  final AdwPathBarController pathBarController = AdwPathBarController();
  final ValueNotifier<bool> overviewOpen = ValueNotifier<bool>(false);
  final ValueNotifier<int> viewPrefsRevision = ValueNotifier<int>(0);

  late AdwItemViewMode _viewMode;
  late AdwItemZoomLevel _zoomLevel;
  late AdwFileSortColumn _sortColumn;
  late bool _sortAscending;
  late bool _showHidden;
  late bool _sidebarVisible;
  bool _overlaySidebarOpen = false;

  List<AdwStorageVolume> _volumes = const <AdwStorageVolume>[];
  bool _loadingVolumes = false;
  bool _trashHasItems = false;
  StreamSubscription<List<AdwStorageVolume>>? _volumesSub;

  Set<String> activeDraggedPaths = const <String>{};
  bool gridDraggingOver = false;
  bool pathBarDraggingOver = false;
  bool _disposed = false;
  bool _initialized = false;

  /// Optional toast callback wired by [AdwFileView].
  void Function(String message)? onToast;

  /// Optional builder for tab page content; wired by [AdwFileView].
  Widget Function(BuildContext context, AdwFileTabState tab)? tabBodyBuilder;

  AdwFileViewController({
    AdwFileBackend? backend,
    AdwStorageProvider? storageProvider,
    this.config = const AdwFileViewConfig(),
    String? initialPath,
  })  : _backend = backend ?? createAdwPlatformFileBackend(),
        _ownsStorageProvider = storageProvider == null,
        _storageProvider = storageProvider ??
            ((backend?.isVirtual ?? false)
                ? AdwMemoryStorageProvider.demo()
                : AdwStorage.createPlatformProvider()) {
    _viewMode = config.initialMode;
    _zoomLevel = config.initialZoomLevel;
    _sortColumn = config.initialSortColumn;
    _sortAscending = config.initialSortAscending;
    _showHidden = config.initialShowHidden;
    _sidebarVisible = config.showSidebar;

    tabController.addListener(_onTabControllerChanged);
    if (initialPath != null) {
      openNewTab(initialPath);
      _initialized = true;
      _startVolumeWatch();
      unawaited(refreshTrashStatus());
    }
  }

  AdwFileBackend get backend => _backend;
  AdwStorageProvider get storageProvider => _storageProvider;
  AdwItemViewMode get viewMode => _viewMode;
  AdwItemZoomLevel get zoomLevel => _zoomLevel;
  AdwFileSortColumn get sortColumn => _sortColumn;
  bool get sortAscending => _sortAscending;
  bool get showHidden => _showHidden;
  bool get sidebarVisible => _sidebarVisible;
  bool get overlaySidebarOpen => _overlaySidebarOpen;
  bool isSidebarOpen({required bool collapsed}) =>
      collapsed ? _overlaySidebarOpen : _sidebarVisible;
  List<AdwStorageVolume> get volumes => _volumes;
  bool get loadingVolumes => _loadingVolumes;
  bool get trashHasItems => _trashHasItems;

  AdwFileTabState? get activeTab =>
      tabController.selectedPage?.userData as AdwFileTabState?;

  bool get isInitialized => _initialized;

  void ensureInitialized([String? initialPath]) {
    if (_initialized) return;
    _initialized = true;
    if (tabController.pages.isEmpty) {
      openNewTab(initialPath);
    }
    _startVolumeWatch();
    unawaited(refreshTrashStatus());
  }

  /// Checks whether the OS trash/recycle bin currently contains any items.
  Future<void> refreshTrashStatus() async {
    if (_disposed || _backend.isVirtual) return;
    try {
      final hasItems = await _backend.hasTrashItems();
      if (!_disposed && hasItems != _trashHasItems) {
        _trashHasItems = hasItems;
        notifyListeners();
      }
    } catch (_) {}
  }

  void _onTabControllerChanged() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void showToast(String message) {
    onToast?.call(message);
  }

  void showAllTabs() => setOverviewOpen(true);

  void setOverviewOpen(bool open) {
    if (overviewOpen.value != open) {
      overviewOpen.value = open;
    }
  }

  void openNewTab([String? initialPath]) {
    final targetPath =
        initialPath ?? activeTab?.currentPath ?? _backend.homePath;
    final tabState = AdwFileTabState();
    for (final existing in tabController.pages) {
      final donor = existing.userData as AdwFileTabState?;
      if (donor != null &&
          donor.currentPath == targetPath &&
          donor.hasLoadedOnce &&
          donor.errorMessage == null) {
        tabState.rawEntries = List<AdwFileEntry>.from(donor.rawEntries);
        tabState.hasLoadedOnce = true;
        break;
      }
    }
    late final AdwTabPage page;
    page = AdwTabPage(
      title: _backend.homeLabel == 'Internal Storage'
          ? config.labels.internalStorageLabel
          : _backend.homeLabel,
      userData: tabState,
      child: ListenableBuilder(
        listenable: Listenable.merge([tabState, viewPrefsRevision]),
        builder: (context, _) {
          if (_disposed) return const SizedBox.shrink();
          return tabBodyBuilder?.call(context, tabState) ??
              const SizedBox.shrink();
        },
      ),
    );
    tabController.addPage(page, select: true);
    navigateTabTo(page, tabState, targetPath, recordHistory: true);
  }

  Future<void> navigateTabTo(
    AdwTabPage page,
    AdwFileTabState tab,
    String path, {
    bool recordHistory = true,
  }) async {
    final gen = ++tab.loadGeneration;
    final isSamePath = tab.currentPath == path && tab.hasLoadedOnce;
    tab.currentPath = path;
    tab.loading = !isSamePath || tab.errorMessage != null;
    tab.errorMessage = null;
    if (!isSamePath) {
      tab.selectedKeys = const <Object>{};
      tab.itemViewController.resetScroll();
    }

    if (recordHistory) {
      if (tab.historyIndex < tab.history.length - 1) {
        tab.history.removeRange(tab.historyIndex + 1, tab.history.length);
      }
      if (tab.history.isEmpty || tab.history.last != path) {
        tab.history.add(path);
        tab.historyIndex = tab.history.length - 1;
      }
    }

    final rawTitle = tab.folderTitle(_backend);
    page.title = rawTitle == 'Internal Storage'
        ? config.labels.internalStorageLabel
        : rawTitle;
    tab.notify();
    notifyListeners();
    if (config.enableDirectoryWatcher) {
      _attachDirectoryWatcher(tab, path);
    }

    try {
      final entries = await _backend.listDirectory(path);
      if (_disposed || gen != tab.loadGeneration) return;
      tab.rawEntries = entries;
      if (isSamePath) {
        final validPaths = entries.map((e) => e.path).toSet();
        tab.selectedKeys =
            tab.selectedKeys.where((k) => validPaths.contains(k)).toSet();
      }
      tab.loading = false;
      tab.hasLoadedOnce = true;
      tab.errorMessage = null;
      tab.notify();
      notifyListeners();
    } catch (e) {
      if (_disposed || gen != tab.loadGeneration) return;
      tab.loading = false;
      tab.errorMessage = e.toString();
      tab.notify();
      notifyListeners();
    }
  }

  void _attachDirectoryWatcher(AdwFileTabState tab, String path) {
    tab.cancelWatch();
    try {
      tab.watchSub = _backend.watchDirectory(path).listen(
        (_) {
          tab.watchDebounce?.cancel();
          tab.watchDebounce = Timer(const Duration(milliseconds: 200), () {
            if (_disposed || tab.currentPath != path) return;
            _reloadTabSilently(tab);
          });
        },
        onError: (_) {},
      );
    } catch (_) {
      tab.watchSub = null;
    }
  }

  Future<void> _reloadTabSilently(AdwFileTabState tab) async {
    final path = tab.currentPath;
    if (path.isEmpty) return;
    final gen = tab.loadGeneration;
    try {
      final entries = await _backend.listDirectory(path);
      if (_disposed || gen != tab.loadGeneration || tab.currentPath != path) {
        return;
      }
      final validPaths = entries.map((e) => e.path).toSet();
      tab.rawEntries = entries;
      tab.selectedKeys =
          tab.selectedKeys.where((k) => validPaths.contains(k)).toSet();
      tab.notify();
    } catch (_) {}
  }

  void goBack() {
    final page = tabController.selectedPage;
    final tab = activeTab;
    if (page == null || tab == null || !tab.canGoBack) return;
    tab.historyIndex--;
    navigateTabTo(page, tab, tab.history[tab.historyIndex],
        recordHistory: false);
  }

  void goForward() {
    final page = tabController.selectedPage;
    final tab = activeTab;
    if (page == null || tab == null || !tab.canGoForward) return;
    tab.historyIndex++;
    navigateTabTo(page, tab, tab.history[tab.historyIndex],
        recordHistory: false);
  }

  void goUp() {
    final page = tabController.selectedPage;
    final tab = activeTab;
    if (page == null || tab == null) return;
    final parent = _backend.parentPath(tab.currentPath);
    if (parent != null) {
      navigateTabTo(page, tab, parent);
    }
  }

  void refresh() {
    final page = tabController.selectedPage;
    final tab = activeTab;
    if (page == null || tab == null) return;
    navigateTabTo(page, tab, tab.currentPath, recordHistory: false);
  }

  void switchToVirtualFallback() {
    _backend = createAdwMemoryFileBackend();
    final page = tabController.selectedPage;
    final tab = activeTab;
    if (page != null && tab != null) {
      navigateTabTo(page, tab, _backend.homePath);
    }
  }

  Future<void> handleLocationSubmitted(String rawInput) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return;
    final page = tabController.selectedPage;
    final tab = activeTab;
    if (page == null || tab == null) return;
    final exists = await _backend.directoryExists(trimmed);
    if (_disposed) return;
    if (exists) {
      await navigateTabTo(page, tab, trimmed);
    } else {
      showToast('Folder not found: $trimmed');
    }
  }

  void setViewMode(AdwItemViewMode mode) {
    if (_viewMode == mode) return;
    _viewMode = mode;
    viewPrefsRevision.value++;
    notifyListeners();
  }

  void toggleViewMode() {
    setViewMode(
      _viewMode == AdwItemViewMode.grid
          ? AdwItemViewMode.list
          : AdwItemViewMode.grid,
    );
  }

  void setZoomLevel(AdwItemZoomLevel level) {
    if (_zoomLevel == level) return;
    _zoomLevel = level;
    viewPrefsRevision.value++;
    notifyListeners();
  }

  void zoomIn() => setZoomLevel(_zoomLevel.zoomIn());
  void zoomOut() => setZoomLevel(_zoomLevel.zoomOut());
  void resetZoom() => setZoomLevel(AdwItemZoomLevel.medium);

  void setSort(AdwFileSortColumn column, {bool? ascending}) {
    if (ascending != null) {
      _sortColumn = column;
      _sortAscending = ascending;
    } else if (_sortColumn == column) {
      _sortAscending = !_sortAscending;
    } else {
      _sortColumn = column;
      _sortAscending = true;
    }
    viewPrefsRevision.value++;
    notifyListeners();
  }

  void toggleShowHidden() {
    _showHidden = !_showHidden;
    viewPrefsRevision.value++;
    notifyListeners();
  }

  void toggleFilterBar() {
    final tab = activeTab;
    if (tab == null) return;
    tab.filterVisible = !tab.filterVisible;
    if (tab.filterVisible) {
      pathBarController.beginSearch(tab.filterQuery);
    } else {
      pathBarController.cancelSearch();
      tab.filterQuery = '';
      tab.notify();
    }
    notifyListeners();
  }

  List<AdwFileEntry> sortedEntries(AdwFileTabState tab) {
    final query = tab.filterQuery.trim().toLowerCase();
    final filtered = tab.rawEntries.where((e) {
      if (!_showHidden && e.isHidden) return false;
      if (query.isNotEmpty && !e.name.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }
      int cmp;
      switch (_sortColumn) {
        case AdwFileSortColumn.name:
          cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case AdwFileSortColumn.size:
          cmp = a.sizeBytes.compareTo(b.sizeBytes);
        case AdwFileSortColumn.modified:
          final ma = a.modified ?? DateTime.fromMillisecondsSinceEpoch(0);
          final mb = b.modified ?? DateTime.fromMillisecondsSinceEpoch(0);
          cmp = ma.compareTo(mb);
        case AdwFileSortColumn.type:
          final extA =
              a.name.contains('.') ? a.name.split('.').last.toLowerCase() : '';
          final extB =
              b.name.contains('.') ? b.name.split('.').last.toLowerCase() : '';
          cmp = extA.compareTo(extB);
          if (cmp == 0) {
            cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          }
      }
      return _sortAscending ? cmp : -cmp;
    });
    return filtered;
  }

  Future<void> createNewDocument() async {
    final tab = activeTab;
    if (tab == null) return;
    try {
      await _backend.createTextFile(
        tab.currentPath,
        config.untitledDocumentName,
        '',
      );
      refresh();
    } catch (e) {
      showToast('Could not create document: $e');
    }
  }

  Future<void> createFolder(String name) async {
    final tab = activeTab;
    if (tab == null) return;
    try {
      await _backend.createFolder(tab.currentPath, name);
      refresh();
    } catch (e) {
      showToast('Could not create folder: $e');
    }
  }

  Future<void> renameEntry(AdwFileEntry entry, String newName) async {
    try {
      await _backend.renameEntry(entry.path, newName);
      refresh();
    } catch (e) {
      showToast('Rename failed: $e');
    }
  }

  Future<void> deleteEntry(AdwFileEntry entry) async {
    try {
      await _backend.deleteEntry(entry);
      refresh();
      unawaited(refreshTrashStatus());
      showToast('Deleted "${entry.name}"');
    } catch (e) {
      showToast('Delete failed: $e');
    }
  }

  /// Attempts to move [entry] to the OS trash/recycle bin.
  ///
  /// Returns `true` if moved to trash, or `false` if the platform/path does not
  /// support trash and permanent deletion should be confirmed explicitly.
  Future<bool> moveToTrash(AdwFileEntry entry) async {
    try {
      final trashed = await _backend.moveToTrash(entry);
      if (trashed) {
        refresh();
        unawaited(refreshTrashStatus());
        showToast('Moved "${entry.name}" to Trash');
      }
      return trashed;
    } catch (_) {
      return false;
    }
  }

  /// Restores [entry] from the OS trash/recycle bin to its original location.
  Future<bool> restoreFromTrash(AdwFileEntry entry) async {
    try {
      final restored = await _backend.restoreFromTrash(entry);
      if (restored) {
        refresh();
        unawaited(refreshTrashStatus());
        showToast('Restored "${entry.name}"');
      } else {
        showToast('Unable to restore "${entry.name}"');
      }
      return restored;
    } catch (e) {
      showToast('Failed to restore "${entry.name}": $e');
      return false;
    }
  }

  /// Permanently deletes all items inside the OS trash/recycle bin.
  Future<bool> emptyTrash() async {
    try {
      final emptied = await _backend.emptyTrash();
      if (emptied) {
        _trashHasItems = false;
        refresh();
        notifyListeners();
        showToast('Trash emptied');
      }
      return emptied;
    } catch (e) {
      showToast('Failed to empty Trash: $e');
      return false;
    }
  }

  Future<void> importFilesWithPicker() async {
    final tab = activeTab;
    if (tab == null) return;
    final result = await AdwPortal.openFiles(
      title: 'Import Files',
      multiple: true,
    );
    if (_disposed) return;
    if (result.isGranted && (result.value?.isNotEmpty ?? false)) {
      try {
        final count = await _backend.importExternalPaths(
          result.value!,
          tab.currentPath,
        );
        refresh();
        showToast('Imported $count ${count == 1 ? 'item' : 'items'}');
      } catch (e) {
        showToast('Import failed: $e');
      }
    }
  }

  Future<void> openFolderWithPicker() async {
    final result = await AdwPortal.openFiles(
      title: 'Open Folder',
      directory: true,
    );
    if (_disposed) return;
    if (result.isGranted && (result.value?.isNotEmpty ?? false)) {
      final page = tabController.selectedPage;
      final tab = activeTab;
      if (page != null && tab != null) {
        navigateTabTo(page, tab, result.value!.first);
      }
    }
  }

  Future<void> exportFileWithPicker(AdwFileEntry entry) async {
    final result = await AdwPortal.saveFile(
      title: 'Export ${entry.name}',
      currentName: entry.name,
    );
    if (_disposed) return;
    if (result.isGranted && result.value != null) {
      try {
        await _backend.exportFileTo(entry.path, result.value!);
        showToast('Exported "${entry.name}"');
      } catch (e) {
        showToast('Export failed: $e');
      }
    }
  }

  void startItemDrag(
    AdwFileTabState tab,
    AdwFileEntry entry,
    Offset globalPos,
  ) {
    if (!tab.selectedKeys.contains(entry.path)) {
      tab.selectedKeys = <Object>{entry.path};
      tab.notify();
    }
    if (_backend.isVirtual) {
      activeDraggedPaths = <String>{entry.path};
      AdwDragAndDrop.startDrag(text: entry.path, position: globalPos)
          .then((started) {
        if (!started && !_disposed) {
          activeDraggedPaths = const <String>{};
        }
      });
      return;
    }
    final dragPaths =
        tab.selectedKeys.whereType<String>().toList(growable: false);
    final files = dragPaths.isNotEmpty ? dragPaths : <String>[entry.path];
    activeDraggedPaths = files.toSet();
    AdwDragAndDrop.startDrag(
      files: files,
      text: files.length == 1 ? entry.name : null,
      position: globalPos,
    ).then((started) {
      if (!started && !_disposed) {
        activeDraggedPaths = const <String>{};
      }
    });
  }

  Future<void> copyPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    await AdwDragAndDrop.setClipboardFiles(paths, isCut: false);
    showToast(
      paths.length == 1 ? 'Copied 1 item' : 'Copied ${paths.length} items',
    );
  }

  Future<void> cutPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    await AdwDragAndDrop.setClipboardFiles(paths, isCut: true);
    showToast(
      paths.length == 1 ? 'Cut 1 item' : 'Cut ${paths.length} items',
    );
  }

  Future<void> copySelected() async {
    final tab = activeTab;
    if (tab == null) return;
    final paths = tab.selectedKeys.whereType<String>().toList(growable: false);
    await copyPaths(paths);
  }

  Future<void> cutSelected() async {
    final tab = activeTab;
    if (tab == null) return;
    final paths = tab.selectedKeys.whereType<String>().toList(growable: false);
    await cutPaths(paths);
  }

  Future<void> pasteIntoCurrentFolder() async {
    final tab = activeTab;
    if (tab == null) return;
    final payload = await AdwDragAndDrop.getClipboardFiles();
    if (!payload.isNotEmpty) return;
    final destDir = tab.currentPath;
    final destLabel = tab.folderTitle(_backend);
    try {
      final int count;
      if (payload.isCut) {
        count = await _backend.movePaths(payload.files, destDir);
        if (count > 0) {
          AdwDragAndDrop.clearFallbackClipboard();
          tab.selectedKeys = const <Object>{};
          refresh();
        }
        showToast(
          count > 0
              ? 'Moved $count ${count == 1 ? 'item' : 'items'} to $destLabel'
              : 'Already in this folder',
        );
      } else {
        count = await _backend.importExternalPaths(payload.files, destDir);
        if (count > 0) {
          refresh();
        }
        showToast(
          count > 0
              ? 'Copied $count ${count == 1 ? 'item' : 'items'} to $destLabel'
              : 'Nothing to paste',
        );
      }
    } catch (e) {
      showToast('Paste failed: $e');
    }
  }

  Future<void> handleDrop(
    AdwFileTabState tab,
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
        if (count > 0) {
          tab.selectedKeys = const <Object>{};
          refresh();
        }
        showToast(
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
        refresh();
        showToast('Saved dropped text as $created');
      }
    } catch (e) {
      showToast('Move failed: $e');
    } finally {
      if (!_disposed) {
        tab.itemViewController.dropTargetKey = null;
        pathBarController.dropTargetSegmentValue = null;
        activeDraggedPaths = const <String>{};
      }
    }
  }

  void _startVolumeWatch() {
    if (!config.enableStorageVolumes || _volumesSub != null) return;
    _volumesSub = _storageProvider.watchVolumes().listen((next) {
      if (_disposed) return;
      _volumes = next;
      _loadingVolumes = false;
      notifyListeners();
    });
  }

  void toggleSidebar({bool collapsed = false}) {
    setSidebarVisible(
      !isSidebarOpen(collapsed: collapsed),
      collapsed: collapsed,
    );
  }

  void setSidebarVisible(bool visible, {bool collapsed = false}) {
    if (collapsed) {
      if (_overlaySidebarOpen == visible) return;
      _overlaySidebarOpen = visible;
    } else {
      if (_sidebarVisible == visible) return;
      _sidebarVisible = visible;
    }
    notifyListeners();
  }

  Future<void> refreshVolumes() async {
    if (!config.enableStorageVolumes || _disposed) return;
    _loadingVolumes = true;
    notifyListeners();
    try {
      final next = await _storageProvider.listVolumes();
      if (!_disposed) {
        _volumes = next;
      }
    } finally {
      if (!_disposed) {
        _loadingVolumes = false;
        notifyListeners();
      }
    }
    unawaited(refreshTrashStatus());
  }

  Future<bool> mountAndOpenVolume(AdwStorageVolume volume) async {
    final isWslVolume = volume.devicePath?.startsWith('wsl:') ?? false;
    String? targetMount = volume.mountPoint;
    if (!volume.isMounted && !isWslVolume) {
      final res = await _storageProvider.mountVolume(volume);
      if (!res.success) {
        showToast(res.message ?? 'Could not mount ${volume.name}');
        return false;
      }
      targetMount = res.mountPoint;
      await refreshVolumes();
      targetMount ??=
          _volumes.where((v) => v.id == volume.id).firstOrNull?.mountPoint;
    }
    if (targetMount == null || targetMount.isEmpty) {
      showToast('${volume.name} has no mount point');
      return false;
    }
    final page = tabController.selectedPage;
    final tab = activeTab;
    if (page != null && tab != null) {
      await navigateTabTo(page, tab, targetMount);
    } else {
      openNewTab(targetMount);
    }
    if (isWslVolume && !volume.isMounted) {
      unawaited(refreshVolumes());
    }
    return true;
  }

  Future<void> _leaveVolumeMountPoint(String? mountPoint) async {
    if (mountPoint == null || mountPoint.isEmpty) return;
    for (final page in tabController.pages) {
      final tab = page.userData;
      if (tab is AdwFileTabState &&
          (tab.currentPath == mountPoint ||
              tab.currentPath.startsWith('$mountPoint/'))) {
        await navigateTabTo(page, tab, _backend.homePath);
      }
    }
  }

  Future<bool> unmountVolume(AdwStorageVolume volume) async {
    await _leaveVolumeMountPoint(volume.mountPoint);
    final res = await _storageProvider.unmountVolume(volume);
    if (!res.success) {
      showToast(res.message ?? 'Could not unmount ${volume.name}');
      return false;
    }
    await refreshVolumes();
    showToast(res.message ?? 'Unmounted ${volume.name}');
    return true;
  }

  Future<bool> ejectVolume(AdwStorageVolume volume) async {
    await _leaveVolumeMountPoint(volume.mountPoint);
    final res = await _storageProvider.ejectVolume(volume);
    if (!res.success) {
      showToast(res.message ?? 'Could not eject ${volume.name}');
      return false;
    }
    await refreshVolumes();
    showToast(res.message ?? 'Ejected ${volume.name}');
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    _volumesSub?.cancel();
    _volumesSub = null;
    if (_ownsStorageProvider && _storageProvider is AdwMemoryStorageProvider) {
      (_storageProvider as AdwMemoryStorageProvider).dispose();
    }
    tabController.removeListener(_onTabControllerChanged);
    for (final page in tabController.pages) {
      (page.userData as AdwFileTabState?)?.dispose();
    }
    tabController.dispose();
    pathBarController.dispose();
    overviewOpen.dispose();
    viewPrefsRevision.dispose();
    super.dispose();
  }
}
