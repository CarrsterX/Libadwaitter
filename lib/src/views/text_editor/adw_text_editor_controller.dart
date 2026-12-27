import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_text_editor_backend.dart';
import 'adw_text_editor_config.dart';

/// Per-document state for a single tab inside [AdwTextEditorController].
class AdwTextDocumentTab extends ChangeNotifier {
  final String id;
  String title;
  String? filePath;
  String? subtitle;
  String savedContent;

  final AdwSourceEditingController textController;
  final UndoHistoryController undoController;
  final FocusNode focusNode;
  final ScrollController scrollController;

  AdwTextCursorPosition cursorPosition;
  bool findBarVisible = false;
  bool replaceVisible = false;
  String searchQuery = '';
  String replaceQuery = '';
  bool caseSensitive = false;
  List<AdwTextMatch> searchMatches = const [];
  int activeMatchIndex = -1;

  bool _disposed = false;
  bool _recomputingMatches = false;
  String _lastObservedText;

  AdwTextDocumentTab({
    required this.id,
    required this.title,
    this.filePath,
    this.subtitle,
    String initialContent = '',
    TextSpan Function(BuildContext, String, TextStyle)? syntaxHighlighter,
  })  : savedContent = initialContent,
        _lastObservedText = initialContent,
        textController = AdwSourceEditingController(
          text: initialContent,
          syntaxHighlighter: syntaxHighlighter,
        ),
        undoController = UndoHistoryController(),
        focusNode = FocusNode(),
        scrollController = ScrollController(),
        cursorPosition = const AdwTextCursorPosition(line: 1, column: 1) {
    textController.addListener(_onTextChanged);
  }

  bool get isModified => textController.text != savedContent;

  String get displayTitle => isModified ? '• $title' : title;

  String get displaySubtitle =>
      subtitle ?? (filePath == null ? 'Draft' : filePath!);

  void _onTextChanged() {
    if (_disposed || _recomputingMatches) return;
    final currentText = textController.text;
    if (findBarVisible && currentText != _lastObservedText) {
      _lastObservedText = currentText;
      _recomputeMatches(keepActiveIndex: true);
    } else {
      _lastObservedText = currentText;
    }
    notifyListeners();
  }

  void updateCursorPosition(AdwTextCursorPosition position) {
    if (cursorPosition == position) return;
    cursorPosition = position;
    notifyListeners();
  }

  void openFind({bool withReplace = false}) {
    findBarVisible = true;
    replaceVisible = withReplace;
    final selection = textController.selection;
    if (selection.isValid && !selection.isCollapsed) {
      final selected =
          textController.text.substring(selection.start, selection.end);
      if (!selected.contains('\n')) {
        searchQuery = selected;
      }
    }
    _recomputeMatches(keepActiveIndex: false);
    notifyListeners();
  }

  void closeFind() {
    if (!findBarVisible) return;
    findBarVisible = false;
    replaceVisible = false;
    searchMatches = const [];
    activeMatchIndex = -1;
    _recomputingMatches = true;
    try {
      textController.setSearchMatches(const [], activeIndex: -1);
    } finally {
      _recomputingMatches = false;
    }
    notifyListeners();
    focusNode.requestFocus();
  }

  void toggleReplaceVisible() {
    replaceVisible = !replaceVisible;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    if (searchQuery == query) return;
    searchQuery = query;
    _recomputeMatches(keepActiveIndex: false);
    notifyListeners();
  }

  void setReplaceQuery(String query) {
    if (replaceQuery == query) return;
    replaceQuery = query;
    notifyListeners();
  }

  void setCaseSensitive(bool value) {
    if (caseSensitive == value) return;
    caseSensitive = value;
    _recomputeMatches(keepActiveIndex: false);
    notifyListeners();
  }

  void _recomputeMatches({required bool keepActiveIndex}) {
    if (searchQuery.isEmpty) {
      searchMatches = const [];
      activeMatchIndex = -1;
      _recomputingMatches = true;
      try {
        textController.setSearchMatches(const [], activeIndex: -1);
      } finally {
        _recomputingMatches = false;
      }
      return;
    }

    final text = textController.text;
    final pattern = RegExp(
      RegExp.escape(searchQuery),
      caseSensitive: caseSensitive,
    );
    final matches = <AdwTextMatch>[
      for (final m in pattern.allMatches(text))
        AdwTextMatch(start: m.start, end: m.end),
    ];

    searchMatches = List<AdwTextMatch>.unmodifiable(matches);
    if (matches.isEmpty) {
      activeMatchIndex = -1;
    } else if (keepActiveIndex &&
        activeMatchIndex >= 0 &&
        activeMatchIndex < matches.length) {
      // Keep current index
    } else {
      activeMatchIndex = 0;
    }

    _recomputingMatches = true;
    try {
      textController.setSearchMatches(
        searchMatches,
        activeIndex: activeMatchIndex,
      );
    } finally {
      _recomputingMatches = false;
    }
  }

  void findNext() {
    if (searchMatches.isEmpty) return;
    activeMatchIndex = (activeMatchIndex + 1) % searchMatches.length;
    _selectActiveMatch();
    notifyListeners();
  }

  void findPrevious() {
    if (searchMatches.isEmpty) return;
    activeMatchIndex =
        (activeMatchIndex - 1 + searchMatches.length) % searchMatches.length;
    _selectActiveMatch();
    notifyListeners();
  }

  void _selectActiveMatch() {
    if (activeMatchIndex < 0 || activeMatchIndex >= searchMatches.length) {
      return;
    }
    final match = searchMatches[activeMatchIndex];
    _recomputingMatches = true;
    try {
      textController.setSearchMatches(
        searchMatches,
        activeIndex: activeMatchIndex,
      );
    } finally {
      _recomputingMatches = false;
    }
    textController.selection = TextSelection(
      baseOffset: match.start,
      extentOffset: match.end,
    );
  }

  void replaceCurrent() {
    if (searchMatches.isEmpty) return;
    if (activeMatchIndex < 0 || activeMatchIndex >= searchMatches.length) {
      activeMatchIndex = 0;
    }
    final match = searchMatches[activeMatchIndex];
    final text = textController.text;
    final nextText = text.replaceRange(match.start, match.end, replaceQuery);
    final caret = match.start + replaceQuery.length;
    _recomputingMatches = true;
    try {
      textController.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: caret),
      );
      _lastObservedText = nextText;
    } finally {
      _recomputingMatches = false;
    }
    _recomputeMatches(keepActiveIndex: true);
    notifyListeners();
  }

  void replaceAll() {
    if (searchMatches.isEmpty || searchQuery.isEmpty) return;
    final text = textController.text;
    final buffer = StringBuffer();
    int cursor = 0;
    for (final match in searchMatches) {
      if (match.start < cursor) continue;
      buffer.write(text.substring(cursor, match.start));
      buffer.write(replaceQuery);
      cursor = match.end;
    }
    buffer.write(text.substring(cursor));
    final nextText = buffer.toString();
    _recomputingMatches = true;
    try {
      textController.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(
          offset: nextText.length,
        ),
      );
      _lastObservedText = nextText;
    } finally {
      _recomputingMatches = false;
    }
    _recomputeMatches(keepActiveIndex: false);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    textController.removeListener(_onTextChanged);
    textController.dispose();
    undoController.dispose();
    focusNode.dispose();
    scrollController.dispose();
    super.dispose();
  }
}

/// Controller managing documents, tabs, zoom, and view options for [AdwTextEditorView].
class AdwTextEditorController extends ChangeNotifier {
  final AdwTextEditorBackend backend;
  final AdwTextEditorConfig config;
  final AdwTabViewController tabController = AdwTabViewController();
  final List<AdwTextDocumentTab> _tabs = <AdwTextDocumentTab>[];
  final Map<AdwTextDocumentTab, VoidCallback> _tabListeners =
      <AdwTextDocumentTab, VoidCallback>{};
  final ValueNotifier<int> zoomPercent;
  final ValueNotifier<bool> overviewOpen = ValueNotifier<bool>(false);

  bool showLineNumbers;
  bool highlightCurrentLine;
  bool wordWrap;
  bool showRightMargin;
  bool _disposed = false;

  void Function(String message)? onToast;
  Widget Function(BuildContext context, AdwTextDocumentTab tab)? tabBodyBuilder;

  int _nextTabId = 1;
  int _nextUntitledNumber = 1;

  AdwTextEditorController({
    AdwTextEditorBackend? backend,
    this.config = const AdwTextEditorConfig(),
  })  : backend = backend ?? createDefaultTextEditorBackend(),
        zoomPercent = ValueNotifier<int>(
          100.clamp(config.minZoomPercent, config.maxZoomPercent),
        ),
        showLineNumbers = config.showLineNumbers,
        highlightCurrentLine = config.highlightCurrentLine,
        wordWrap = config.wordWrap,
        showRightMargin = config.showRightMargin {
    tabController.addListener(_onTabSelectionChanged);
  }

  List<AdwTextDocumentTab> get tabs =>
      List<AdwTextDocumentTab>.unmodifiable(_tabs);

  AdwTextDocumentTab? get activeTab {
    final selected = tabController.selectedPage;
    if (selected == null) {
      return _tabs.isNotEmpty ? _tabs.first : null;
    }
    for (final tab in _tabs) {
      if (tab.id == selected.userData) return tab;
    }
    return _tabs.isNotEmpty ? _tabs.first : null;
  }

  void _onTabSelectionChanged() {
    if (!_disposed) notifyListeners();
  }

  void _onTabModified(AdwTextDocumentTab tab) {
    if (_disposed || tab._disposed) return;
    final page =
        tabController.pages.where((p) => p.userData == tab.id).firstOrNull;
    if (page != null) {
      page.title = tab.displayTitle;
    }
    notifyListeners();
  }

  String _nextUntitledTitle() {
    final existing = {for (final t in _tabs) t.title};
    while (true) {
      final candidate = '${config.untitledDocumentPrefix} $_nextUntitledNumber';
      _nextUntitledNumber++;
      if (!existing.contains(candidate)) {
        return candidate;
      }
    }
  }

  AdwTextDocumentTab newDocument({
    String? title,
    String initialContent = '',
    String? filePath,
    String? subtitle,
  }) {
    final effectiveTitle =
        (title != null && title.isNotEmpty) ? title : _nextUntitledTitle();
    final id = 'doc_${_nextTabId++}';
    final tab = AdwTextDocumentTab(
      id: id,
      title: effectiveTitle,
      filePath: filePath,
      subtitle: subtitle,
      initialContent: initialContent,
      syntaxHighlighter: config.syntaxHighlighter,
    );
    void listener() => _onTabModified(tab);
    _tabListeners[tab] = listener;
    tab.addListener(listener);
    _tabs.add(tab);

    final page = AdwTabPage(
      userData: id,
      title: tab.displayTitle,
      pinned: false,
      child: Builder(
        builder: (context) =>
            tabBodyBuilder?.call(context, tab) ?? const SizedBox.shrink(),
      ),
    );
    tabController.addPage(page, select: true);
    notifyListeners();
    return tab;
  }

  Future<AdwTextDocumentTab?> openWithPortal() async {
    if (_disposed) return null;
    try {
      final data = await backend.openDocument(title: 'Open File');
      if (_disposed || data == null) return null;
      return _openDocumentData(data);
    } catch (e) {
      if (!_disposed) {
        onToast?.call('Failed to open file: $e');
      }
      return null;
    }
  }

  Future<AdwTextDocumentTab?> openFileFromPath(String path) async {
    if (_disposed) return null;
    try {
      final data = await backend.readPath(path);
      if (_disposed) return null;
      return _openDocumentData(data);
    } catch (e) {
      if (!_disposed) {
        onToast?.call('Failed to read file: $e');
      }
      return null;
    }
  }

  AdwTextDocumentTab _openDocumentData(AdwTextDocumentData data) {
    if (data.path != null) {
      for (final existing in _tabs) {
        if (existing.filePath == data.path) {
          final page = tabController.pages
              .where((p) => p.userData == existing.id)
              .firstOrNull;
          if (page != null) {
            tabController.selectPage(page);
          }
          return existing;
        }
      }
    }

    return newDocument(
      title: data.title,
      initialContent: data.content,
      filePath: data.path,
      subtitle: data.subtitle,
    );
  }

  Future<bool> saveTab(AdwTextDocumentTab tab) async {
    if (_disposed || tab._disposed) return false;
    final contentSnapshot = tab.textController.text;
    final suggestedName = _suggestedFileName(tab.title);
    try {
      final savedPath = await backend.saveDocument(
        content: contentSnapshot,
        existingPath: tab.filePath,
        suggestedName: suggestedName,
      );
      if (_disposed || tab._disposed || savedPath == null) return false;
      _applySavedPath(
        tab,
        savedPath,
        savedContent: contentSnapshot,
        fallbackTitle: suggestedName,
      );
      onToast?.call('Saved ${tab.title}');
      return true;
    } catch (e) {
      if (!_disposed) {
        onToast?.call('Failed to save file: $e');
      }
      return false;
    }
  }

  Future<bool> saveActiveDocument() async {
    final tab = activeTab;
    if (tab == null) return false;
    return saveTab(tab);
  }

  Future<bool> saveActiveDocumentAs() async {
    if (_disposed) return false;
    final tab = activeTab;
    if (tab == null || tab._disposed) return false;
    final contentSnapshot = tab.textController.text;
    final suggestedName = _suggestedFileName(tab.title);
    try {
      final savedPath = await backend.saveDocumentAs(
        content: contentSnapshot,
        suggestedName: suggestedName,
      );
      if (_disposed || tab._disposed || savedPath == null) return false;
      _applySavedPath(
        tab,
        savedPath,
        savedContent: contentSnapshot,
        fallbackTitle: suggestedName,
      );
      onToast?.call('Saved ${tab.title}');
      return true;
    } catch (e) {
      if (!_disposed) {
        onToast?.call('Failed to save file: $e');
      }
      return false;
    }
  }

  void _applySavedPath(
    AdwTextDocumentTab tab,
    String savedPath, {
    required String savedContent,
    String? fallbackTitle,
  }) {
    final previousPath = tab.filePath;
    tab.filePath = savedPath;
    if (savedPath.startsWith('content://')) {
      if (previousPath != savedPath) {
        if (fallbackTitle != null && fallbackTitle.isNotEmpty) {
          tab.title = fallbackTitle;
        }
        tab.subtitle = 'Device Storage';
      }
    } else {
      final sepIndex = savedPath.lastIndexOf('/');
      final winIndex = savedPath.lastIndexOf('\\');
      final idx = sepIndex > winIndex ? sepIndex : winIndex;
      tab.title = idx >= 0 ? savedPath.substring(idx + 1) : savedPath;
      tab.subtitle = idx > 0 ? savedPath.substring(0, idx) : tab.subtitle;
    }
    tab.savedContent = savedContent;
    _onTabModified(tab);
  }

  String _suggestedFileName(String title) {
    if (title.contains('.')) return title;
    return '$title.txt';
  }

  void closeTabImmediate(AdwTextDocumentTab tab) {
    if (_disposed) return;
    final idx = _tabs.indexOf(tab);
    if (idx == -1) return;
    _tabs.removeAt(idx);
    final listener = _tabListeners.remove(tab);
    if (listener != null) {
      tab.removeListener(listener);
    }
    final page =
        tabController.pages.where((p) => p.userData == tab.id).firstOrNull;
    if (page != null) {
      tabController.closePage(page, force: true);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      tab.dispose();
    });

    if (_disposed) return;
    if (_tabs.isEmpty && tabController.onEmpty == null) {
      newDocument();
    } else {
      notifyListeners();
    }
  }

  void zoomIn() {
    final next = (zoomPercent.value + 10)
        .clamp(config.minZoomPercent, config.maxZoomPercent);
    if (next != zoomPercent.value) {
      zoomPercent.value = next;
      notifyListeners();
    }
  }

  void zoomOut() {
    final next = (zoomPercent.value - 10)
        .clamp(config.minZoomPercent, config.maxZoomPercent);
    if (next != zoomPercent.value) {
      zoomPercent.value = next;
      notifyListeners();
    }
  }

  void resetZoom() {
    final target = 100.clamp(config.minZoomPercent, config.maxZoomPercent);
    if (zoomPercent.value != target) {
      zoomPercent.value = target;
      notifyListeners();
    }
  }

  void toggleLineNumbers() {
    showLineNumbers = !showLineNumbers;
    notifyListeners();
  }

  void toggleWordWrap() {
    wordWrap = !wordWrap;
    notifyListeners();
  }

  void toggleHighlightCurrentLine() {
    highlightCurrentLine = !highlightCurrentLine;
    notifyListeners();
  }

  void toggleRightMargin() {
    showRightMargin = !showRightMargin;
    notifyListeners();
  }

  void showAllTabs() => overviewOpen.value = true;

  void setOverviewOpen(bool open) => overviewOpen.value = open;

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    tabController.removeListener(_onTabSelectionChanged);
    for (final entry in _tabListeners.entries) {
      entry.key.removeListener(entry.value);
    }
    _tabListeners.clear();
    for (final tab in _tabs) {
      tab.dispose();
    }
    _tabs.clear();
    tabController.dispose();
    zoomPercent.dispose();
    overviewOpen.dispose();
    super.dispose();
  }
}
