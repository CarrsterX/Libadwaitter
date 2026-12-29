import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart';

import 'adw_document_backend.dart';
import 'adw_document_item.dart';
import 'adw_document_view_config.dart';

/// A single search match within the active document's content.
@immutable
class AdwDocumentSearchMatch {
  final int index;
  final int offset;
  final String snippet;
  final String? headingId;
  final String? headingTitle;

  const AdwDocumentSearchMatch({
    required this.index,
    required this.offset,
    required this.snippet,
    this.headingId,
    this.headingTitle,
  });
}

/// State controller for [AdwDocumentView], [AdwDocumentSidebar], and
/// [AdwDocumentSearchBar].
class AdwDocumentViewController extends ChangeNotifier {
  final AdwDocumentBackend backend;
  AdwDocumentViewConfig _config;
  List<AdwDocumentItem> _documents;
  int _currentIndex;
  List<AdwMarkdownHeading> _headings = const [];
  String? _activeHeadingId;
  AdwDocumentSidebarMode _sidebarMode;
  List<AdwDocumentPage> _pages = const [];
  int _currentPageIndex = 0;
  bool _showSidebar;
  late final AdwZoomController pageZoomController;
  bool _searchOpen = false;
  String _searchQuery = '';
  int _matchCount = 0;
  List<AdwDocumentSearchMatch> _searchMatches = const [];
  double _textScale = 1.0;
  bool _disposed = false;
  int _openGeneration = 0;

  /// Optional callback invoked when a user-facing toast should be shown
  /// (for example, when attempting to open a non-Markdown file).
  void Function(String message)? onToast;

  AdwDocumentViewController({
    AdwDocumentBackend? backend,
    AdwDocumentViewConfig config = const AdwDocumentViewConfig(),
    List<AdwDocumentItem> initialDocuments = const [],
    int initialIndex = 0,
    bool? initialShowSidebar,
  })  : backend = backend ?? createAdwPlatformDocumentBackend(),
        _config = config,
        _documents = List<AdwDocumentItem>.unmodifiable(initialDocuments),
        _currentIndex = initialDocuments.isEmpty
            ? -1
            : initialIndex.clamp(0, initialDocuments.length - 1),
        _sidebarMode = config.initialSidebarMode,
        _showSidebar = initialShowSidebar ?? config.showSidebar {
    pageZoomController = AdwZoomController(
      minZoom: config.minPageZoom,
      maxZoom: config.maxPageZoom,
    );
    _recomputeHeadings();
  }

  AdwDocumentViewConfig get config => _config;
  List<AdwDocumentItem> get documents => _documents;
  int get currentIndex => _currentIndex;
  AdwDocumentItem? get currentDocument =>
      (_currentIndex >= 0 && _currentIndex < _documents.length)
          ? _documents[_currentIndex]
          : null;
  bool get isEmpty => _documents.isEmpty;
  List<AdwMarkdownHeading> get headings => _headings;
  String? get activeHeadingId => _activeHeadingId;
  AdwDocumentSidebarMode get sidebarMode => _sidebarMode;
  List<AdwDocumentPage> get pages => _pages;
  int get currentPageIndex => _currentPageIndex;
  bool get canGoPreviousPage => _currentPageIndex > 0;
  bool get canGoNextPage => _currentPageIndex < _pages.length - 1;
  bool get showSidebar => _showSidebar;
  bool get searchOpen => _searchOpen;
  String get searchQuery => _searchQuery;
  int get matchCount => _matchCount;
  List<AdwDocumentSearchMatch> get searchMatches => _searchMatches;
  double get textScale => _textScale;

  void updateConfig(AdwDocumentViewConfig config, {bool notify = true}) {
    if (_disposed || _config == config) return;
    _config = config;
    pageZoomController.updateLimits(
      minZoom: config.minPageZoom,
      maxZoom: config.maxPageZoom,
    );
    _textScale =
        _textScale.clamp(config.minTextScale, config.maxTextScale).toDouble();
    if (notify) {
      notifyListeners();
    }
  }

  void setDocuments(List<AdwDocumentItem> documents, {int initialIndex = 0}) {
    _documents = List<AdwDocumentItem>.unmodifiable(documents);
    _currentIndex =
        _documents.isEmpty ? -1 : initialIndex.clamp(0, _documents.length - 1);
    _recomputeHeadings();
    _recomputeMatchCount();
    notifyListeners();
  }

  void addDocument(AdwDocumentItem document, {bool select = true}) {
    final existingIndex = _documents.indexWhere((d) => d.id == document.id);
    if (existingIndex >= 0) {
      final updated = List<AdwDocumentItem>.from(_documents);
      updated[existingIndex] = document;
      _documents = List<AdwDocumentItem>.unmodifiable(updated);
      if (select || existingIndex == _currentIndex) {
        if (select) {
          _currentIndex = existingIndex;
        }
        _recomputeHeadings();
        _recomputeMatchCount();
      }
      notifyListeners();
      return;
    }
    _documents = List<AdwDocumentItem>.unmodifiable([..._documents, document]);
    if (select || _currentIndex < 0) {
      _currentIndex = _documents.length - 1;
      _recomputeHeadings();
      _recomputeMatchCount();
    }
    notifyListeners();
  }

  void selectDocument(int index) {
    if (index < 0 || index >= _documents.length || index == _currentIndex) {
      return;
    }
    _currentIndex = index;
    _recomputeHeadings();
    _recomputeMatchCount();
    notifyListeners();
  }

  void openMarkdown({
    required String id,
    required String title,
    required String content,
    String? subtitle,
  }) {
    addDocument(
      AdwDocumentItem(
        id: id,
        title: title,
        subtitle: subtitle,
        content: content,
      ),
    );
  }

  Future<AdwDocumentItem?> openDocumentWithBackend({String? title}) async {
    if (_disposed) return null;
    final gen = ++_openGeneration;
    try {
      final doc = await backend.openDocument(
        title: title,
        allowedExtensions: _config.allowedExtensions,
      );
      if (_disposed || gen != _openGeneration) return null;
      if (doc != null) {
        addDocument(doc);
      }
      return doc;
    } on AdwUnsupportedDocumentFormatException {
      if (!_disposed) {
        onToast?.call(_config.labels.markdownOnlyMessage);
      }
      return null;
    } on FormatException {
      if (!_disposed) {
        onToast?.call(_config.labels.markdownOnlyMessage);
      }
      return null;
    } catch (e) {
      if (!_disposed) {
        onToast?.call('Failed to open document: $e');
      }
      return null;
    }
  }

  Future<AdwDocumentItem?> openFileFromPath(String path) async {
    if (_disposed) return null;
    final gen = ++_openGeneration;
    try {
      final doc = await backend.readPath(
        path,
        allowedExtensions: _config.allowedExtensions,
      );
      if (_disposed || gen != _openGeneration) return null;
      addDocument(doc);
      return doc;
    } on AdwUnsupportedDocumentFormatException {
      if (!_disposed) {
        onToast?.call(_config.labels.markdownOnlyMessage);
      }
      return null;
    } on FormatException {
      if (!_disposed) {
        onToast?.call(_config.labels.markdownOnlyMessage);
      }
      return null;
    } catch (e) {
      if (!_disposed) {
        onToast?.call('Failed to open document: $e');
      }
      return null;
    }
  }

  int? _pageIndexForHeading(String headingId) {
    final direct = _pages.indexWhere((p) => p.headingId == headingId);
    if (direct >= 0) return direct;
    final headingPos = _headings.indexWhere((h) => h.id == headingId);
    if (headingPos < 0) return null;
    for (var j = headingPos; j >= 0; j--) {
      final parentId = _headings[j].id;
      final idx = _pages.indexWhere((p) => p.headingId == parentId);
      if (idx >= 0) return idx;
    }
    return null;
  }

  void setActiveHeading(String? id) {
    final pageIdx = id != null ? _pageIndexForHeading(id) : null;
    final headingChanged = _activeHeadingId != id;
    final pageChanged = pageIdx != null && _currentPageIndex != pageIdx;
    if (!headingChanged && !pageChanged) return;
    _activeHeadingId = id;
    if (pageIdx != null) {
      _currentPageIndex = pageIdx;
    }
    notifyListeners();
  }

  void syncFromScroll({String? headingId, int? pageIndex}) {
    final resolvedPageIndex = pageIndex ??
        (headingId != null ? _pageIndexForHeading(headingId) : null);
    final resolvedHeadingId = headingId ??
        (resolvedPageIndex != null &&
                resolvedPageIndex >= 0 &&
                resolvedPageIndex < _pages.length
            ? _pages[resolvedPageIndex].headingId
            : null);

    var changed = false;
    if (resolvedHeadingId != null && _activeHeadingId != resolvedHeadingId) {
      _activeHeadingId = resolvedHeadingId;
      changed = true;
    }
    if (resolvedPageIndex != null &&
        resolvedPageIndex >= 0 &&
        resolvedPageIndex < _pages.length &&
        _currentPageIndex != resolvedPageIndex) {
      _currentPageIndex = resolvedPageIndex;
      changed = true;
    }
    if (changed) {
      notifyListeners();
    }
  }

  void setSidebarMode(AdwDocumentSidebarMode mode) {
    if (_sidebarMode == mode) return;
    _sidebarMode = mode;
    notifyListeners();
  }

  void selectPage(int index) {
    if (index < 0 || index >= _pages.length) return;
    _currentPageIndex = index;
    final headingId = _pages[index].headingId;
    if (headingId != null) {
      _activeHeadingId = headingId;
    }
    notifyListeners();
  }

  void previousPage() => selectPage(_currentPageIndex - 1);

  void nextPage() => selectPage(_currentPageIndex + 1);

  void toggleSidebar() => setShowSidebar(!_showSidebar);

  void setShowSidebar(bool value) {
    if (_showSidebar == value) return;
    _showSidebar = value;
    notifyListeners();
  }

  void toggleSearch() => setSearchOpen(!_searchOpen);

  void setSearchOpen(bool value) {
    if (_searchOpen == value) return;
    _searchOpen = value;
    if (value) {
      _showSidebar = true;
    }
    if (!value && _searchQuery.isNotEmpty) {
      _searchQuery = '';
      _matchCount = 0;
      _searchMatches = const [];
    }
    notifyListeners();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    _recomputeMatchCount();
    notifyListeners();
  }

  void zoomIn() {
    setTextScale(_textScale + _config.textScaleStep);
    pageZoomController.zoomIn();
  }

  void zoomOut() {
    setTextScale(_textScale - _config.textScaleStep);
    pageZoomController.zoomOut();
  }

  void resetZoom() {
    setTextScale(1.0);
    pageZoomController.resetZoom();
  }

  void setTextScale(double value) {
    final clamped =
        value.clamp(_config.minTextScale, _config.maxTextScale).toDouble();
    if ((clamped - _textScale).abs() < 0.001) return;
    _textScale = clamped;
    notifyListeners();
  }

  void _recomputeHeadings() {
    final doc = currentDocument;
    if (doc == null) {
      _headings = const [];
      _activeHeadingId = null;
      _pages = const [];
      _currentPageIndex = 0;
      return;
    }
    _headings = doc.outline.isNotEmpty
        ? List<AdwMarkdownHeading>.unmodifiable(doc.outline)
        : parseAdwMarkdownHeadings(doc.content);
    _activeHeadingId = _headings.isNotEmpty ? _headings.first.id : null;
    if (doc.pages.isNotEmpty) {
      _pages = List<AdwDocumentPage>.unmodifiable(doc.pages);
    } else {
      final major = _headings.where((h) => h.level <= 2).toList();
      final source = major.isNotEmpty ? major : _headings;
      if (source.isNotEmpty) {
        _pages = List<AdwDocumentPage>.unmodifiable([
          for (var i = 0; i < source.length; i++)
            AdwDocumentPage(
              pageNumber: i + 1,
              label: source[i].title,
              headingId: source[i].id,
            ),
        ]);
      } else {
        _pages = List<AdwDocumentPage>.unmodifiable([
          AdwDocumentPage(pageNumber: 1, label: doc.title),
        ]);
      }
    }
    _currentPageIndex = 0;
  }

  void _recomputeMatchCount() {
    final doc = currentDocument;
    final trimmedQuery = _searchQuery.trim();
    if (doc == null || trimmedQuery.isEmpty) {
      _matchCount = 0;
      _searchMatches = const [];
      return;
    }

    final rawContent = doc.content;

    // Map heading offsets in the raw markdown outside fenced code blocks so
    // each match jumps to its real section heading.
    final headingOffsets = <({int offset, AdwMarkdownHeading heading})>[];
    if (_headings.isNotEmpty) {
      final fenceRegex = RegExp(r'^\s{0,3}(`{3,}|~{3,})');
      final headingRegex = RegExp(r'^#{1,6}\s+(.+?)\s*#*$');
      var headingIdx = 0;
      String? activeFenceChar;
      int activeFenceLen = 0;
      var lineOffset = 0;
      for (final line in rawContent.split('\n')) {
        final trimmed = line.trimRight();
        final fenceMatch = fenceRegex.firstMatch(trimmed);
        if (fenceMatch != null) {
          final marker = fenceMatch.group(1)!;
          final ch = marker[0];
          if (activeFenceChar == null) {
            activeFenceChar = ch;
            activeFenceLen = marker.length;
          } else if (activeFenceChar == ch && marker.length >= activeFenceLen) {
            activeFenceChar = null;
            activeFenceLen = 0;
          }
        } else if (activeFenceChar == null &&
            headingIdx < _headings.length &&
            headingRegex.hasMatch(trimmed)) {
          headingOffsets.add((
            offset: lineOffset,
            heading: _headings[headingIdx],
          ));
          headingIdx++;
        }
        lineOffset += line.length + 1;
      }
    }

    final queryPattern = RegExp(
      RegExp.escape(trimmedQuery),
      caseSensitive: false,
    );
    final matches = <AdwDocumentSearchMatch>[];
    var count = 0;
    var activeHeadingPtr = -1;
    for (final m in queryPattern.allMatches(rawContent)) {
      final found = m.start;
      final matchEnd = m.end;

      while (activeHeadingPtr + 1 < headingOffsets.length &&
          headingOffsets[activeHeadingPtr + 1].offset <= found) {
        activeHeadingPtr++;
      }
      final currentHeading = activeHeadingPtr >= 0
          ? headingOffsets[activeHeadingPtr].heading
          : null;

      final lineStart =
          found > 0 ? rawContent.lastIndexOf('\n', found - 1) : -1;
      final blockStart = lineStart >= 0 ? lineStart + 1 : 0;
      final lineEnd = rawContent.indexOf('\n', matchEnd);
      final blockEnd = lineEnd >= 0 ? lineEnd : rawContent.length;

      final cleanedLine = _stripMarkdownFormatting(
        rawContent.substring(blockStart, blockEnd),
      );
      final cleanedMatch = queryPattern.firstMatch(cleanedLine);

      String snippet;
      if (cleanedLine.length <= 96 || cleanedMatch == null) {
        snippet = cleanedLine;
      } else {
        final sStart = (cleanedMatch.start - 36).clamp(0, cleanedLine.length);
        final sEnd = (cleanedMatch.end + 48).clamp(0, cleanedLine.length);
        final prefix = sStart > 0 ? '…' : '';
        final suffix = sEnd < cleanedLine.length ? '…' : '';
        snippet = '$prefix${cleanedLine.substring(sStart, sEnd).trim()}$suffix';
      }

      matches.add(
        AdwDocumentSearchMatch(
          index: count,
          offset: found,
          snippet: snippet,
          headingId: currentHeading?.id,
          headingTitle: currentHeading?.title,
        ),
      );
      count++;
    }
    _matchCount = count;
    _searchMatches = List<AdwDocumentSearchMatch>.unmodifiable(matches);
  }

  static String _stripMarkdownFormatting(String input) {
    var text = input;
    // Images: ![alt](url) -> alt
    text = text.replaceAllMapped(
      RegExp(r'!\[([^\]]*)\]\([^)]*\)'),
      (m) => m.group(1) ?? '',
    );
    // Links: [label](url) -> label
    text = text.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\([^)]*\)'),
      (m) => m.group(1) ?? '',
    );
    // Reference links: [label][ref] -> label
    text = text.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\[[^\]]*\]'),
      (m) => m.group(1) ?? '',
    );
    // Inline code backticks / fenced code markers
    text = text.replaceAll('```', '');
    text = text.replaceAll('`', '');
    // Line prefixes: headings, blockquotes, list bullets, ordered lists
    text = text.replaceAll(
        RegExp(r'^\s{0,3}(?:#{1,6}\s+|>\s?|[-*+]\s+|\d+\.\s+)',
            multiLine: true),
        '');
    // Emphasis and strikethrough markers
    text = text.replaceAll(RegExp(r'(\*\*\*|___|\*\*|__|~~|\*|_)'), '');
    // Collapse whitespace
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  @override
  void dispose() {
    _disposed = true;
    _openGeneration++;
    pageZoomController.dispose();
    super.dispose();
  }
}
