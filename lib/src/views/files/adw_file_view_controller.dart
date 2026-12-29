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
  bool _disposed = false;

  bool get isDisposed => _disposed;

  bool get canGoBack => historyIndex > 0;
  bool get canGoForward =>
      historyIndex >= 0 && historyIndex < history.length - 1;

  String folderTitle(AdwFileBackend backend) {
    if (currentPath == 'trash:///') return 'Trash';
    if (currentPath == backend.homePath) return backend.homeLabel;
    final sep = backend.pathSeparator;
    final isWinDriveRoot =
        sep == '\\' && RegExp(r'^[A-Za-z]:\\$').hasMatch(currentPath);
    if (isWinDriveRoot) return currentPath;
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

  void notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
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
  final Set<AdwFileTabState> _trackedTabs = <AdwFileTabState>{};
  final Set<AdwFileTabState> _pendingDisposeTabs = <AdwFileTabState>{};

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
  final Map<String, String> _placeLabelOverrides = <String, String>{};
  final Set<String> _removedPlacePaths = <String>{};
  StreamSubscription<List<AdwStorageVolume>>? _volumesSub;

  Set<String> activeDraggedPaths = const <String>{};
  Set<String> cutItemPaths = const <String>{};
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

  /// Returns the effective sidebar label for [place], honoring any user rename.
  String resolvePlaceLabel(AdwFilePlace place, String defaultLabel) =>
      _placeLabelOverrides[place.path] ?? defaultLabel;

  /// Whether a removable sidebar bookmark at [path] has been removed.
  bool isPlaceRemoved(String path) => _removedPlacePaths.contains(path);

  /// Updates the display label shown for a sidebar place without altering the
  /// underlying folder on disk.
  void renamePlaceLabel(String path, String newLabel) {
    final trimmed = newLabel.trim();
    if (_disposed || trimmed.isEmpty) return;
    if (_placeLabelOverrides[path] == trimmed) return;
    _placeLabelOverrides[path] = trimmed;
    notifyListeners();
  }

  /// Removes a bookmark place from the sidebar.
  void removePlace(String path) {
    if (_disposed || !_removedPlacePaths.add(path)) return;
    _placeLabelOverrides.remove(path);
    notifyListeners();
  }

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
    if (_disposed) return;
    final activeTabs = <AdwFileTabState>{
      for (final page in tabController.pages)
        if (page.userData is AdwFileTabState) page.userData as AdwFileTabState,
    };
    final removed = _trackedTabs.difference(activeTabs);
    if (removed.isNotEmpty) {
      for (final tab in removed) {
        _trackedTabs.remove(tab);
        tab.cancelWatch();
        _pendingDisposeTabs.add(tab);
      }
      try {
        final binding = WidgetsBinding.instance;
        binding.addPostFrameCallback((_) {
          for (final tab in removed) {
            _pendingDisposeTabs.remove(tab);
            tab.dispose();
          }
        });
        binding.ensureVisualUpdate();
      } on Error {
        for (final tab in removed) {
          _pendingDisposeTabs.remove(tab);
          tab.dispose();
        }
      }
    }
    notifyListeners();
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
    _trackedTabs.add(tabState);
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
      tab.rawEntries = const <AdwFileEntry>[];
      tab.hasLoadedOnce = false;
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
        : rawTitle == 'Trash'
            ? config.labels.trashLabel
            : rawTitle;
    tab.notify();
    notifyListeners();
    if (config.enableDirectoryWatcher) {
      _attachDirectoryWatcher(tab, path);
    }

    try {
      final entries = await _backend.listDirectory(path);
      if (_disposed || tab.isDisposed || gen != tab.loadGeneration) return;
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
      if (_disposed || tab.isDisposed || gen != tab.loadGeneration) return;
      tab.rawEntries = const <AdwFileEntry>[];
      tab.selectedKeys = const <Object>{};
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
      showToast(
        config.labels.toastFolderNotFoundBuilder?.call(trimmed) ??
            'Folder not found: $trimmed',
      );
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

  static bool isTrashPath(String path) => path == 'trash:///';

  String _joinPath(String dir, String name) {
    final sep = _backend.pathSeparator;
    if (dir == '/') return '/$name';
    if (dir.endsWith(sep)) return '$dir$name';
    return '$dir$sep$name';
  }

  Future<void> createNewDocument() async {
    if (_disposed) return;
    final tab = activeTab;
    if (tab == null || isTrashPath(tab.currentPath)) return;
    try {
      await _backend.createTextFile(
        tab.currentPath,
        config.untitledDocumentName,
        '',
      );
      if (_disposed) return;
      refresh();
    } catch (e) {
      if (_disposed) return;
      showToast(
        config.labels.toastCreateDocumentFailedBuilder?.call('$e') ??
            'Could not create document: $e',
      );
    }
  }

  Future<void> createFolder(String name) async {
    if (_disposed) return;
    final tab = activeTab;
    if (tab == null || isTrashPath(tab.currentPath)) return;
    try {
      await _backend.createFolder(tab.currentPath, name);
      if (_disposed) return;
      refresh();
    } catch (e) {
      if (_disposed) return;
      showToast(
        config.labels.toastCreateFolderFailedBuilder?.call('$e') ??
            'Could not create folder: $e',
      );
    }
  }

  Future<void> renameEntry(AdwFileEntry entry, String newName) async {
    if (_disposed) return;
    try {
      await _backend.renameEntry(entry.path, newName);
      if (_disposed) return;
      if (cutItemPaths.contains(entry.path)) {
        cutItemPaths = cutItemPaths.difference({entry.path});
        viewPrefsRevision.value++;
      }
      refresh();
    } catch (e) {
      if (_disposed) return;
      showToast(
        config.labels.toastRenameFailedBuilder?.call('$e') ??
            'Rename failed: $e',
      );
    }
  }

  /// Renames multiple [entries] safely using a two-phase temporary step when
  /// target names collide with other source names in the same batch.
  Future<void> renameEntries(
    List<({AdwFileEntry entry, String newName})> renames,
  ) async {
    if (_disposed) return;
    final pending = renames
        .where((r) => r.newName.isNotEmpty && r.newName != r.entry.name)
        .toList(growable: false);
    if (pending.isEmpty) return;

    final sourceNames = {for (final r in pending) r.entry.name};
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final staged = <({
      String currentPath,
      String originalName,
      String newName,
      bool isTemp,
    })>[];

    int renamed = 0;
    Object? lastError;

    // Phase 1: move any entry whose final name overlaps another entry being
    // renamed to a temporary name so swaps and shifts (e.g. 1->2, 2->3) work.
    for (int i = 0; i < pending.length; i++) {
      final item = pending[i];
      if (sourceNames.contains(item.newName)) {
        final tempName = '.__adw_rename_tmp_${stamp}_$i';
        try {
          await _backend.renameEntry(item.entry.path, tempName);
          final parent = _backend.parentPath(item.entry.path);
          final tempPath =
              parent == null ? tempName : _joinPath(parent, tempName);
          staged.add((
            currentPath: tempPath,
            originalName: item.entry.name,
            newName: item.newName,
            isTemp: true,
          ));
        } catch (e) {
          lastError = e;
        }
      } else {
        staged.add((
          currentPath: item.entry.path,
          originalName: item.entry.name,
          newName: item.newName,
          isTemp: false,
        ));
      }
    }

    // Phase 2: apply final names, rolling back temp files on failure so no
    // hidden temporary files are left stranded.
    for (final item in staged) {
      try {
        await _backend.renameEntry(item.currentPath, item.newName);
        renamed++;
      } catch (e) {
        lastError = e;
        if (item.isTemp) {
          try {
            await _backend.renameEntry(item.currentPath, item.originalName);
          } catch (_) {}
        }
      }
    }

    if (_disposed) return;
    if (renamed > 0) {
      final affected = {for (final r in pending) r.entry.path};
      if (cutItemPaths.any(affected.contains)) {
        cutItemPaths = cutItemPaths.difference(affected);
        viewPrefsRevision.value++;
      }
      refresh();
    }
    final labels = config.labels;
    if (lastError != null && renamed == 0) {
      showToast(
        labels.toastRenameFailedBuilder?.call('$lastError') ??
            'Rename failed: $lastError',
      );
    } else if (lastError != null) {
      showToast(
        labels.toastRenamedPartialBuilder?.call(renamed, pending.length) ??
            'Renamed $renamed of ${pending.length} items',
      );
    } else if (pending.length == 1) {
      showToast(
        labels.toastRenamedSingleBuilder?.call(pending.first.newName) ??
            'Renamed to "${pending.first.newName}"',
      );
    } else {
      showToast(
        labels.toastRenamedMultipleBuilder?.call(renamed) ??
            'Renamed $renamed items',
      );
    }
  }

  Future<void> deleteEntry(AdwFileEntry entry) => deleteEntries([entry]);

  /// Permanently deletes all [entries] with a single refresh and summary toast.
  Future<void> deleteEntries(List<AdwFileEntry> entries) async {
    if (_disposed || entries.isEmpty) return;
    int deleted = 0;
    final deletedPaths = <String>{};
    Object? lastError;
    for (final entry in entries) {
      try {
        await _backend.deleteEntry(entry);
        deleted++;
        deletedPaths.add(entry.path);
      } catch (e) {
        lastError = e;
      }
    }
    if (_disposed) return;
    if (deleted > 0) {
      if (cutItemPaths.any(deletedPaths.contains)) {
        cutItemPaths = cutItemPaths.difference(deletedPaths);
        viewPrefsRevision.value++;
      }
      refresh();
      unawaited(refreshTrashStatus());
    }
    final labels = config.labels;
    if (lastError != null && deleted == 0) {
      showToast(
        labels.toastDeleteFailedBuilder?.call('$lastError') ??
            'Delete failed: $lastError',
      );
    } else if (lastError != null) {
      showToast(
        labels.toastDeletedPartialBuilder?.call(deleted, entries.length) ??
            'Deleted $deleted of ${entries.length} items',
      );
    } else if (entries.length == 1) {
      showToast(
        labels.toastDeletedSingleBuilder?.call(entries.first.name) ??
            'Deleted "${entries.first.name}"',
      );
    } else {
      showToast(
        labels.toastDeletedMultipleBuilder?.call(deleted) ??
            'Deleted $deleted items',
      );
    }
  }

  /// Attempts to move [entry] to the OS trash/recycle bin.
  ///
  /// Returns `true` if moved to trash, or `false` if the platform/path does not
  /// support trash and permanent deletion should be confirmed explicitly.
  Future<bool> moveToTrash(AdwFileEntry entry) async {
    final failed = await moveEntriesToTrash([entry]);
    return failed.isEmpty;
  }

  /// Attempts to move all [entries] to the OS trash/recycle bin.
  ///
  /// Returns the subset of entries that could not be moved to trash so the
  /// caller can prompt for permanent deletion.
  Future<List<AdwFileEntry>> moveEntriesToTrash(
    List<AdwFileEntry> entries,
  ) async {
    if (_disposed || entries.isEmpty) return const <AdwFileEntry>[];
    final failed = <AdwFileEntry>[];
    final trashedPaths = <String>{};
    int trashed = 0;
    for (final entry in entries) {
      try {
        if (await _backend.moveToTrash(entry)) {
          trashed++;
          trashedPaths.add(entry.path);
        } else {
          failed.add(entry);
        }
      } catch (_) {
        failed.add(entry);
      }
    }
    if (_disposed) return failed;
    if (trashed > 0) {
      if (cutItemPaths.any(trashedPaths.contains)) {
        cutItemPaths = cutItemPaths.difference(trashedPaths);
        viewPrefsRevision.value++;
      }
      refresh();
      unawaited(refreshTrashStatus());
      final labels = config.labels;
      showToast(
        entries.length == 1
            ? (labels.toastMovedToTrashSingleBuilder
                    ?.call(entries.first.name) ??
                'Moved "${entries.first.name}" to Trash')
            : (labels.toastMovedToTrashMultipleBuilder?.call(trashed) ??
                'Moved $trashed items to Trash'),
      );
    }
    return failed;
  }

  /// Restores [entry] from the OS trash/recycle bin to its original location.
  Future<bool> restoreFromTrash(AdwFileEntry entry) async {
    final restored = await restoreEntriesFromTrash([entry]);
    return restored == 1;
  }

  /// Restores all [entries] from the OS trash/recycle bin with a single refresh.
  Future<int> restoreEntriesFromTrash(List<AdwFileEntry> entries) async {
    if (_disposed || entries.isEmpty) return 0;
    int restored = 0;
    Object? lastError;
    for (final entry in entries) {
      try {
        if (await _backend.restoreFromTrash(entry)) {
          restored++;
        }
      } catch (e) {
        lastError = e;
      }
    }
    if (_disposed) return restored;
    if (restored > 0) {
      refresh();
      unawaited(refreshTrashStatus());
    }
    final labels = config.labels;
    if (restored == entries.length) {
      showToast(
        entries.length == 1
            ? (labels.toastRestoredSingleBuilder?.call(entries.first.name) ??
                'Restored "${entries.first.name}"')
            : (labels.toastRestoredMultipleBuilder?.call(restored) ??
                'Restored $restored items'),
      );
    } else if (restored > 0) {
      showToast(
        labels.toastRestoredPartialBuilder?.call(restored, entries.length) ??
            'Restored $restored of ${entries.length} items',
      );
    } else if (lastError != null) {
      showToast(
        labels.toastRestoreFailedBuilder
                ?.call(entries.first.name, '$lastError') ??
            'Failed to restore "${entries.first.name}": $lastError',
      );
    } else {
      showToast(
        entries.length == 1
            ? (labels.toastUnableToRestoreSingleBuilder
                    ?.call(entries.first.name) ??
                'Unable to restore "${entries.first.name}"')
            : labels.toastUnableToRestoreMultiple,
      );
    }
    return restored;
  }

  /// Permanently deletes all items inside the OS trash/recycle bin.
  Future<bool> emptyTrash() async {
    if (_disposed) return false;
    try {
      final emptied = await _backend.emptyTrash();
      if (_disposed) return emptied;
      if (emptied) {
        _trashHasItems = false;
        refresh();
        notifyListeners();
        showToast(config.labels.toastTrashEmptied);
      }
      return emptied;
    } catch (e) {
      if (_disposed) return false;
      showToast(
        config.labels.toastEmptyTrashFailedBuilder?.call('$e') ??
            'Failed to empty Trash: $e',
      );
      return false;
    }
  }

  Future<void> importFilesWithPicker() async {
    if (_disposed) return;
    final tab = activeTab;
    if (tab == null || isTrashPath(tab.currentPath)) return;
    final destDir = tab.currentPath;
    final result = await AdwPortal.openFiles(
      title: 'Import Files',
      multiple: true,
    );
    if (_disposed) return;
    if (result.isGranted && (result.value?.isNotEmpty ?? false)) {
      try {
        final count = await _backend.importExternalPaths(
          result.value!,
          destDir,
        );
        if (_disposed) return;
        refresh();
        showToast(
          config.labels.toastImportedBuilder?.call(count) ??
              'Imported $count ${count == 1 ? 'item' : 'items'}',
        );
      } catch (e) {
        if (_disposed) return;
        showToast(
          config.labels.toastImportFailedBuilder?.call('$e') ??
              'Import failed: $e',
        );
      }
    }
  }

  Future<void> openFolderWithPicker() async {
    if (_disposed) return;
    final result = await AdwPortal.openFiles(
      title: 'Open Folder',
      directory: true,
    );
    if (_disposed) return;
    if (result.isGranted && (result.value?.isNotEmpty ?? false)) {
      final page = tabController.selectedPage;
      final tab = activeTab;
      if (page != null && tab != null) {
        await navigateTabTo(page, tab, result.value!.first);
      }
    }
  }

  Future<void> exportFileWithPicker(AdwFileEntry entry) async {
    if (_disposed) return;
    final result = await AdwPortal.saveFile(
      title: 'Export ${entry.name}',
      currentName: entry.name,
    );
    if (_disposed) return;
    if (result.isGranted && result.value != null) {
      try {
        await _backend.exportFileTo(entry.path, result.value!);
        if (_disposed) return;
        showToast(
          config.labels.toastExportedBuilder?.call(entry.name) ??
              'Exported "${entry.name}"',
        );
      } catch (e) {
        if (_disposed) return;
        showToast(
          config.labels.toastExportFailedBuilder?.call('$e') ??
              'Export failed: $e',
        );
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
      final dragPaths =
          tab.selectedKeys.whereType<String>().toList(growable: false);
      final files = dragPaths.isNotEmpty ? dragPaths : <String>[entry.path];
      activeDraggedPaths = files.toSet();
      AdwDragAndDrop.startDrag(
        text: files.length == 1 ? entry.path : files.join('\n'),
        position: globalPos,
      ).then((started) {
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
    if (cutItemPaths.isNotEmpty) {
      cutItemPaths = const <String>{};
      viewPrefsRevision.value++;
      notifyListeners();
    }
    await AdwDragAndDrop.setClipboardFiles(paths, isCut: false);
  }

  Future<void> cutPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    cutItemPaths = paths.toSet();
    viewPrefsRevision.value++;
    notifyListeners();
    await AdwDragAndDrop.setClipboardFiles(paths, isCut: true);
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
    if (_disposed) return;
    final tab = activeTab;
    if (tab == null || isTrashPath(tab.currentPath)) return;
    final destDir = tab.currentPath;
    final payload = await AdwDragAndDrop.getClipboardFiles();
    if (_disposed || !payload.isNotEmpty) return;
    try {
      if (payload.isCut) {
        final count = await _backend.movePaths(payload.files, destDir);
        if (_disposed) return;
        if (count > 0) {
          AdwDragAndDrop.clearFallbackClipboard();
          cutItemPaths = const <String>{};
          tab.selectedKeys = const <Object>{};
          viewPrefsRevision.value++;
          refresh();
          notifyListeners();
        }
      } else {
        final count =
            await _backend.importExternalPaths(payload.files, destDir);
        if (_disposed) return;
        if (count > 0) {
          refresh();
        }
      }
    } catch (e) {
      if (_disposed) return;
      showToast(
        config.labels.toastPasteFailedBuilder?.call('$e') ?? 'Paste failed: $e',
      );
    }
  }

  Future<void> handleDrop(
    AdwFileTabState tab,
    List<String> files,
    String? text, {
    String? targetDir,
    String? targetLabel,
  }) async {
    if (_disposed) return;
    final destDir = targetDir ?? tab.currentPath;
    final destLabel = targetLabel ?? tab.folderTitle(_backend);
    try {
      if (isTrashPath(destDir)) {
        if (files.isNotEmpty) {
          final sep = _backend.pathSeparator;
          final entries = files.map((p) {
            final clean = p.endsWith(sep) && p.length > 1
                ? p.substring(0, p.length - 1)
                : p;
            final idx = clean.lastIndexOf(sep);
            final name = idx >= 0 ? clean.substring(idx + 1) : clean;
            return AdwFileEntry(
              path: p,
              name: name.isEmpty ? p : name,
              isDirectory: false,
            );
          }).toList(growable: false);
          await moveEntriesToTrash(entries);
        }
        return;
      }
      if (files.isNotEmpty) {
        final count = await _backend.movePaths(files, destDir);
        if (_disposed) return;
        if (count > 0) {
          if (!tab.isDisposed) {
            tab.selectedKeys = const <Object>{};
          }
          refresh();
        }
        showToast(
          count > 0
              ? (config.labels.toastMovedItemsBuilder?.call(count, destLabel) ??
                  'Moved $count ${count == 1 ? 'item' : 'items'} to $destLabel')
              : config.labels.toastAlreadyInFolder,
        );
      } else if (text != null && text.trim().isNotEmpty) {
        final created = await _backend.createTextFile(
          destDir,
          'Dropped Text.txt',
          text,
        );
        if (_disposed) return;
        refresh();
        showToast(
          config.labels.toastSavedDroppedTextBuilder?.call(created) ??
              'Saved dropped text as $created',
        );
      }
    } catch (e) {
      if (_disposed) return;
      showToast(
        config.labels.toastMoveFailedBuilder?.call('$e') ?? 'Move failed: $e',
      );
    } finally {
      if (!_disposed) {
        if (!tab.isDisposed) {
          tab.itemViewController.dropTargetKey = null;
        }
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
    if (_disposed) return false;
    final isWslVolume = volume.devicePath?.startsWith('wsl:') ?? false;
    String? targetMount = volume.mountPoint;
    if (!volume.isMounted && !isWslVolume) {
      final res = await _storageProvider.mountVolume(volume);
      if (_disposed) return false;
      if (!res.success) {
        showToast(
          res.message ??
              config.labels.toastMountFailedBuilder?.call(volume.name) ??
              'Could not mount ${volume.name}',
        );
        return false;
      }
      targetMount = res.mountPoint;
      await refreshVolumes();
      if (_disposed) return false;
      targetMount ??=
          _volumes.where((v) => v.id == volume.id).firstOrNull?.mountPoint;
    }
    if (targetMount == null || targetMount.isEmpty) {
      showToast(
        config.labels.toastNoMountPointBuilder?.call(volume.name) ??
            '${volume.name} has no mount point',
      );
      return false;
    }
    final page = tabController.selectedPage;
    final tab = activeTab;
    if (page != null && tab != null) {
      await navigateTabTo(page, tab, targetMount);
    } else {
      openNewTab(targetMount);
    }
    if (_disposed) return true;
    if (isWslVolume && !volume.isMounted) {
      unawaited(refreshVolumes());
    }
    return true;
  }

  Future<void> _leaveVolumeMountPoint(String? mountPoint) async {
    if (_disposed || mountPoint == null || mountPoint.isEmpty) return;
    final sep = _backend.pathSeparator;
    final isWin = sep == '\\';
    var normMount = mountPoint;
    while (normMount.length > 1 && normMount.endsWith(sep)) {
      if (isWin && normMount.length == 3 && normMount[1] == ':') break;
      normMount = normMount.substring(0, normMount.length - 1);
    }
    final cmpMount = isWin ? normMount.toLowerCase() : normMount;
    final cmpPrefix = cmpMount.endsWith(sep) ? cmpMount : '$cmpMount$sep';

    for (final page in List<AdwTabPage>.from(tabController.pages)) {
      if (_disposed) return;
      final tab = page.userData;
      if (tab is AdwFileTabState && !tab.isDisposed) {
        final cmpCurrent =
            isWin ? tab.currentPath.toLowerCase() : tab.currentPath;
        if (cmpCurrent == cmpMount || cmpCurrent.startsWith(cmpPrefix)) {
          await navigateTabTo(page, tab, _backend.homePath);
        }
      }
    }
  }

  Future<bool> unmountVolume(AdwStorageVolume volume) async {
    if (_disposed) return false;
    await _leaveVolumeMountPoint(volume.mountPoint);
    if (_disposed) return false;
    final res = await _storageProvider.unmountVolume(volume);
    if (_disposed) return false;
    if (!res.success) {
      showToast(
        res.message ??
            config.labels.toastUnmountFailedBuilder?.call(volume.name) ??
            'Could not unmount ${volume.name}',
      );
      return false;
    }
    await refreshVolumes();
    if (_disposed) return true;
    showToast(
      res.message ??
          config.labels.toastUnmountedBuilder?.call(volume.name) ??
          'Unmounted ${volume.name}',
    );
    return true;
  }

  Future<bool> ejectVolume(AdwStorageVolume volume) async {
    if (_disposed) return false;
    await _leaveVolumeMountPoint(volume.mountPoint);
    if (_disposed) return false;
    final res = await _storageProvider.ejectVolume(volume);
    if (_disposed) return false;
    if (!res.success) {
      showToast(
        res.message ??
            config.labels.toastEjectFailedBuilder?.call(volume.name) ??
            'Could not eject ${volume.name}',
      );
      return false;
    }
    await refreshVolumes();
    if (_disposed) return true;
    showToast(
      res.message ??
          config.labels.toastEjectedBuilder?.call(volume.name) ??
          'Ejected ${volume.name}',
    );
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
      final tab = page.userData as AdwFileTabState?;
      if (tab != null) {
        _trackedTabs.remove(tab);
        tab.dispose();
      }
    }
    for (final tab in _trackedTabs.toList()) {
      tab.dispose();
    }
    _trackedTabs.clear();
    for (final tab in _pendingDisposeTabs.toList()) {
      tab.dispose();
    }
    _pendingDisposeTabs.clear();
    tabController.dispose();
    pathBarController.dispose();
    overviewOpen.dispose();
    viewPrefsRevision.dispose();
    super.dispose();
  }
}
