import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart';

import 'adw_document_backend.dart';
import 'adw_document_item.dart';
import 'adw_document_view_config.dart';

/// State controller for [AdwDocumentView], [AdwDocumentSidebar], and
/// [AdwDocumentSearchBar].
class AdwDocumentViewController extends ChangeNotifier {
  final AdwDocumentBackend backend;
  AdwDocumentViewConfig _config;
  List<AdwDocumentItem> _documents;
  int _currentIndex;
  List<AdwMarkdownHeading> _headings = const [];
  String? _activeHeadingId;
  bool _showSidebar;
  bool _searchOpen = false;
  String _searchQuery = '';
  int _matchCount = 0;
  double _textScale = 1.0;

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
        _showSidebar = initialShowSidebar ?? config.showSidebar {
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
  bool get showSidebar => _showSidebar;
  bool get searchOpen => _searchOpen;
  String get searchQuery => _searchQuery;
  int get matchCount => _matchCount;
  double get textScale => _textScale;

  void updateConfig(AdwDocumentViewConfig config) {
    if (_config == config) return;
    _config = config;
    notifyListeners();
  }

  void setDocuments(List<AdwDocumentItem> documents, {int initialIndex = 0}) {
    _documents = List<AdwDocumentItem>.unmodifiable(documents);
    _currentIndex = _documents.isEmpty
        ? -1
        : initialIndex.clamp(0, _documents.length - 1);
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
      if (select) {
        _currentIndex = existingIndex;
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
    try {
      final doc = await backend.openDocument(
        title: title,
        allowedExtensions: _config.allowedExtensions,
      );
      if (doc != null) {
        addDocument(doc);
      }
      return doc;
    } on AdwUnsupportedDocumentFormatException {
      onToast?.call(_config.labels.markdownOnlyMessage);
      return null;
    } on FormatException {
      onToast?.call(_config.labels.markdownOnlyMessage);
      return null;
    }
  }

  Future<AdwDocumentItem?> openFileFromPath(String path) async {
    try {
      final doc = await backend.readPath(
        path,
        allowedExtensions: _config.allowedExtensions,
      );
      addDocument(doc);
      return doc;
    } on AdwUnsupportedDocumentFormatException {
      onToast?.call(_config.labels.markdownOnlyMessage);
      return null;
    } on FormatException {
      onToast?.call(_config.labels.markdownOnlyMessage);
      return null;
    }
  }

  void setActiveHeading(String? id) {
    if (_activeHeadingId == id) return;
    _activeHeadingId = id;
    notifyListeners();
  }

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
    if (!value && _searchQuery.isNotEmpty) {
      _searchQuery = '';
      _matchCount = 0;
    }
    notifyListeners();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    _recomputeMatchCount();
    notifyListeners();
  }

  void zoomIn() => setTextScale(_textScale + _config.textScaleStep);

  void zoomOut() => setTextScale(_textScale - _config.textScaleStep);

  void resetZoom() => setTextScale(1.0);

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
      return;
    }
    _headings = parseAdwMarkdownHeadings(doc.content);
    _activeHeadingId = _headings.isNotEmpty ? _headings.first.id : null;
  }

  void _recomputeMatchCount() {
    final doc = currentDocument;
    final query = _searchQuery.trim().toLowerCase();
    if (doc == null || query.isEmpty) {
      _matchCount = 0;
      return;
    }
    final content = doc.content.toLowerCase();
    var count = 0;
    var index = 0;
    while (true) {
      final found = content.indexOf(query, index);
      if (found < 0) break;
      count++;
      index = found + query.length;
    }
    _matchCount = count;
  }
}
