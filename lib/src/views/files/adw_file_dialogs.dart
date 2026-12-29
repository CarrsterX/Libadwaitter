import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/widgets.dart';

import 'adw_file_backend.dart';
import 'adw_file_entry.dart';
import 'adw_file_view_config.dart';
import 'adw_file_view_scope.dart';

bool get _isCaseInsensitiveFs =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS);

String _collisionKey(String name) =>
    _isCaseInsensitiveFs ? name.toLowerCase() : name;

bool _hasNameCollision(
  Set<String> existingNames,
  String candidate, {
  String? currentName,
}) {
  if (!_isCaseInsensitiveFs) {
    return existingNames.contains(candidate);
  }
  final key = candidate.toLowerCase();
  final currentKey = currentName?.toLowerCase();
  for (final existing in existingNames) {
    final existingKey = existing.toLowerCase();
    if (existingKey == key && existingKey != currentKey) {
      return true;
    }
  }
  return false;
}

/// Opens the GNOME-style "New Folder" dialog and returns the entered folder name.
Future<String?> showAdwNewFolderDialog(
  BuildContext context, {
  required Set<String> existingNames,
}) {
  final labels =
      (AdwFileViewScope.maybeOf(context)?.config ?? const AdwFileViewConfig())
          .labels;
  return showAdwDialog<String>(
    context: context,
    builder: (_) => _AdwNewFolderDialog(
      existingNames: existingNames,
      labels: labels,
    ),
  );
}

class _AdwNewFolderDialog extends StatefulWidget {
  final Set<String> existingNames;
  final AdwFileViewLabels labels;

  const _AdwNewFolderDialog({
    required this.existingNames,
    required this.labels,
  });

  @override
  State<_AdwNewFolderDialog> createState() => _AdwNewFolderDialogState();
}

class _AdwNewFolderDialogState extends State<_AdwNewFolderDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? _validationError(AdwFileViewLabels labels) {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed == '.' ||
        trimmed == '..' ||
        trimmed.contains('/') ||
        trimmed.contains('\\')) {
      return labels.folderNameSlashesError;
    }
    if (_hasNameCollision(widget.existingNames, trimmed)) {
      return labels.itemExistsError;
    }
    return null;
  }

  bool _canSubmit(AdwFileViewLabels labels) {
    final trimmed = _controller.text.trim();
    return trimmed.isNotEmpty && _validationError(labels) == null;
  }

  void _submit(AdwFileViewLabels labels) {
    if (!_canSubmit(labels)) return;
    Navigator.of(context, rootNavigator: true).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final labels = widget.labels;
    final error = _validationError(labels);

    return AdwDialog(
      contentWidth: 420.0,
      title: labels.newFolderTitle,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdwHeaderBar(
            isFlat: true,
            showWindowControls: true,
            showStartWindowControls: false,
            showEndWindowControls: true,
            titleWidget: AdwWindowTitle(
              title: labels.newFolderTitle,
            ),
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
                      title: Text(labels.folderNameLabel),
                      controller: _controller,
                      showEditIcon: true,
                      hasWarning: error != null,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _submit(labels),
                    ),
                  ],
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    error,
                    style: theme.typography.caption.copyWith(
                      color: theme.colors.standaloneWarningColor,
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                Center(
                  child: AdwButton.pill(
                    style: AdwButtonStyle.suggested,
                    onPressed:
                        _canSubmit(labels) ? () => _submit(labels) : null,
                    child: Text(labels.createLabel),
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

/// Opens an inline rename popover anchored beneath [anchorRect].
void showAdwRenamePopover(
  BuildContext context, {
  required AdwFileEntry entry,
  required Set<String> existingNames,
  required Rect anchorRect,
  required ValueChanged<String> onRename,
}) {
  final labels =
      (AdwFileViewScope.maybeOf(context)?.config ?? const AdwFileViewConfig())
          .labels;
  showAdwPopover(
    context: context,
    anchorRect: anchorRect,
    parentAnchor: AdwPopoverAnchor.bottom,
    childAnchor: AdwPopoverAnchor.top,
    offset: const Offset(0, 6),
    constraints: const BoxConstraints(minWidth: 260, maxWidth: 320),
    builder: (popoverContext, handle) => AdwPopoverSurface(
      arrowSide: AdwPopoverArrowSide.top,
      child: _AdwRenamePopoverContent(
        entry: entry,
        existingNames: existingNames,
        labels: labels,
        onRename: (newName) {
          handle.dismiss();
          onRename(newName);
        },
      ),
    ),
  );
}

class _AdwRenamePopoverContent extends StatefulWidget {
  final AdwFileEntry entry;
  final Set<String> existingNames;
  final AdwFileViewLabels labels;
  final ValueChanged<String> onRename;

  const _AdwRenamePopoverContent({
    required this.entry,
    required this.existingNames,
    required this.labels,
    required this.onRename,
  });

  @override
  State<_AdwRenamePopoverContent> createState() =>
      _AdwRenamePopoverContentState();
}

class _AdwRenamePopoverContentState extends State<_AdwRenamePopoverContent> {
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
        if (dot > 0) extent = dot;
      }
      _controller.selection =
          TextSelection(baseOffset: 0, extentOffset: extent);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String? _validationError(AdwFileViewLabels labels) {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty || trimmed == widget.entry.name) return null;
    if (trimmed == '.' ||
        trimmed == '..' ||
        trimmed.contains('/') ||
        trimmed.contains('\\')) {
      return labels.nameSlashesError;
    }
    if (_hasNameCollision(
      widget.existingNames,
      trimmed,
      currentName: widget.entry.name,
    )) {
      return labels.itemExistsError;
    }
    return null;
  }

  bool _canSubmit(AdwFileViewLabels labels) {
    final trimmed = _controller.text.trim();
    return trimmed.isNotEmpty &&
        trimmed != widget.entry.name &&
        _validationError(labels) == null;
  }

  void _submit(AdwFileViewLabels labels) {
    if (!_canSubmit(labels)) return;
    widget.onRename(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final labels = widget.labels;
    final error = _validationError(labels);

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            labels.renameTitle,
            style: theme.typography.heading,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AdwEntry(
                  controller: _controller,
                  focusNode: _focusNode,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _submit(labels),
                ),
              ),
              const SizedBox(width: 8),
              AdwButton(
                style: AdwButtonStyle.suggested,
                onPressed: _canSubmit(labels) ? () => _submit(labels) : null,
                child: Text(labels.renameTitle),
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(
              error,
              style: theme.typography.caption.copyWith(
                color: theme.colors.standaloneWarningColor,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Opens a GNOME Files-style inline rename popover for a sidebar place,
/// anchored to the right edge of the row with a left-pointing arrow.
void showAdwSidebarRenamePopover(
  BuildContext context, {
  required String currentLabel,
  required Rect anchorRect,
  required ValueChanged<String> onRename,
}) {
  final labels =
      (AdwFileViewScope.maybeOf(context)?.config ?? const AdwFileViewConfig())
          .labels;
  showAdwPopover(
    context: context,
    anchorRect: anchorRect,
    parentAnchor: AdwPopoverAnchor.right,
    childAnchor: AdwPopoverAnchor.left,
    offset: const Offset(4, 0),
    constraints: const BoxConstraints(minWidth: 260, maxWidth: 320),
    builder: (popoverContext, handle) => AdwPopoverSurface(
      arrowSide: AdwPopoverArrowSide.left,
      child: _AdwSidebarRenamePopoverContent(
        currentLabel: currentLabel,
        labels: labels,
        onRename: (newLabel) {
          handle.dismiss();
          onRename(newLabel);
        },
      ),
    ),
  );
}

class _AdwSidebarRenamePopoverContent extends StatefulWidget {
  final String currentLabel;
  final AdwFileViewLabels labels;
  final ValueChanged<String> onRename;

  const _AdwSidebarRenamePopoverContent({
    required this.currentLabel,
    required this.labels,
    required this.onRename,
  });

  @override
  State<_AdwSidebarRenamePopoverContent> createState() =>
      _AdwSidebarRenamePopoverContentState();
}

class _AdwSidebarRenamePopoverContentState
    extends State<_AdwSidebarRenamePopoverContent> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentLabel);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.requestFocus();
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  bool _canSubmit() {
    final trimmed = _controller.text.trim();
    return trimmed.isNotEmpty && trimmed != widget.currentLabel;
  }

  void _submit() {
    if (!_canSubmit()) return;
    widget.onRename(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final labels = widget.labels;

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            labels.nameLabel,
            style: theme.typography.heading,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AdwEntry(
                  controller: _controller,
                  focusNode: _focusNode,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _submit(),
                ),
              ),
              const SizedBox(width: 8),
              AdwButton(
                style: AdwButtonStyle.suggested,
                onPressed: _canSubmit() ? _submit : null,
                child: Text(labels.renameTitle),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Opens a destructive confirmation dialog for deleting [entry] or [entries].
Future<bool?> showAdwDeleteConfirmationDialog(
  BuildContext context, {
  required AdwFileEntry entry,
  List<AdwFileEntry>? entries,
}) {
  final labels =
      (AdwFileViewScope.maybeOf(context)?.config ?? const AdwFileViewConfig())
          .labels;
  final targets =
      (entries != null && entries.isNotEmpty) ? entries : <AdwFileEntry>[entry];
  final isMultiple = targets.length > 1;
  return showAdwAlertDialog<bool>(
    context: context,
    heading: Text(
      isMultiple
          ? (labels.deleteDialogTitleMultipleBuilder?.call(targets.length) ??
              'Delete ${targets.length} items?')
          : (labels.deleteDialogTitleSingleBuilder?.call(targets.first.name) ??
              'Delete "${targets.first.name}"?'),
    ),
    body: Text(
      isMultiple
          ? (labels.deleteDialogBodyMultipleBuilder?.call(targets.length) ??
              'These ${targets.length} items will be permanently deleted.')
          : (targets.first.isDirectory
              ? labels.deleteDialogBodyFolder
              : labels.deleteDialogBodyFile),
    ),
    actions: [
      AdwButton(
        onPressed: () => Navigator.of(context, rootNavigator: true).pop(false),
        child: Text(labels.cancelLabel),
      ),
      AdwButton.destructive(
        onPressed: () => Navigator.of(context, rootNavigator: true).pop(true),
        child: Text(labels.deleteLabel),
      ),
    ],
  );
}

/// Opens a destructive confirmation dialog for emptying the Trash.
Future<bool?> showAdwEmptyTrashConfirmationDialog(BuildContext context) {
  final labels =
      (AdwFileViewScope.maybeOf(context)?.config ?? const AdwFileViewConfig())
          .labels;
  return showAdwAlertDialog<bool>(
    context: context,
    heading: Text(labels.emptyTrashDialogTitle),
    body: Text(labels.emptyTrashDialogBody),
    actions: [
      AdwButton(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10.5),
        borderRadius: BorderRadius.circular(12),
        onPressed: () => Navigator.of(context, rootNavigator: true).pop(false),
        child: Text(labels.cancelLabel),
      ),
      AdwButton.destructive(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10.5),
        borderRadius: BorderRadius.circular(12),
        onPressed: () => Navigator.of(context, rootNavigator: true).pop(true),
        child: Text(labels.emptyTrashLabel),
      ),
    ],
  );
}

/// Opens a GNOME-style file/folder properties dialog for [entry].
Future<void> showAdwFilePropertiesDialog(
  BuildContext context, {
  required AdwFileEntry entry,
  required AdwFileBackend backend,
  required AdwFileViewIcons icons,
}) async {
  int? itemCount;
  if (entry.isDirectory) {
    itemCount = await backend.countDirectoryItems(entry.path);
  }
  if (!context.mounted) return;

  final parent = backend.parentPath(entry.path) ?? '—';
  final modified = entry.modified;

  final labels =
      (AdwFileViewScope.maybeOf(context)?.config ?? const AdwFileViewConfig())
          .labels;
  await showAdwDialog<void>(
    context: context,
    builder: (_) => AdwDialog(
      contentWidth: 400.0,
      title: '${entry.name} ${labels.propertiesLabel}',
      child: AdwToolbarView(
        topBar: AdwHeaderBar(
          isFlat: true,
          showWindowControls: true,
          showStartWindowControls: false,
          showEndWindowControls: true,
          titleWidget: AdwWindowTitle(title: labels.propertiesLabel),
        ),
        content: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: icons.resolveEntryIcon(context, entry, 72),
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  entry.name,
                  style: AdwTheme.of(context).typography.title2,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 20),
              AdwPreferencesGroup(
                children: [
                  AdwActionRow(
                    title: Text(labels.typeLabel),
                    subtitle: Text(
                      entry.isDirectory
                          ? labels.propertiesTypeFolder
                          : labels.propertiesTypeFile,
                    ),
                  ),
                  if (entry.isDirectory)
                    AdwActionRow(
                      title: Text(labels.contentsLabel),
                      subtitle: Text(
                        itemCount == null
                            ? labels.propertiesUnknown
                            : (labels.propertiesItemCountBuilder
                                    ?.call(itemCount) ??
                                '$itemCount ${itemCount == 1 ? 'item' : 'items'}'),
                      ),
                    )
                  else
                    AdwActionRow(
                      title: Text(labels.sizeLabel),
                      subtitle: Text(
                        '${formatAdwFileSize(entry.sizeBytes)} (${entry.sizeBytes} bytes)',
                      ),
                    ),
                  AdwActionRow(
                    title: Text(labels.parentFolderLabel),
                    subtitle: Text(parent),
                  ),
                  if (modified != null)
                    AdwActionRow(
                      title: Text(labels.modifiedLabel),
                      subtitle: Text(
                        '${formatAdwModifiedDate(modified)} '
                        '(${formatAdwRelativeModified(modified)})',
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

enum _AdwBatchRenameMode { template, replace }

/// Opens the GNOME Files-style batch rename modal for multiple [entries].
Future<void> showAdwBatchRenameDialog(
  BuildContext context, {
  required List<AdwFileEntry> entries,
  required List<AdwFileEntry> allEntries,
  required AdwFileViewIcons icons,
  required AdwFileViewLabels labels,
  required ValueChanged<List<({AdwFileEntry entry, String newName})>> onConfirm,
}) {
  return showAdwDialog<void>(
    context: context,
    builder: (_) => _AdwBatchRenameDialog(
      entries: entries,
      allEntries: allEntries,
      icons: icons,
      labels: labels,
      onConfirm: onConfirm,
    ),
  );
}

class _AdwBatchRenameDialog extends StatefulWidget {
  final List<AdwFileEntry> entries;
  final List<AdwFileEntry> allEntries;
  final AdwFileViewIcons icons;
  final AdwFileViewLabels labels;
  final ValueChanged<List<({AdwFileEntry entry, String newName})>> onConfirm;

  const _AdwBatchRenameDialog({
    required this.entries,
    required this.allEntries,
    required this.icons,
    required this.labels,
    required this.onConfirm,
  });

  @override
  State<_AdwBatchRenameDialog> createState() => _AdwBatchRenameDialogState();
}

class _AdwBatchRenameDialogState extends State<_AdwBatchRenameDialog> {
  final GlobalKey _addButtonKey = GlobalKey();
  late final TextEditingController _templateController;
  final TextEditingController _findController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  final ScrollController _previewScrollController = ScrollController();
  _AdwBatchRenameMode _mode = _AdwBatchRenameMode.template;
  int _activeConflictPos = 0;

  late final Set<String> _otherExistingNames;
  late final String _originalNameToken;
  static const String _num1Token = '[1, 2, 3, 4]';
  static const String _num2Token = '[01, 02, 03, 04]';
  static const String _num3Token = '[001, 002, 003, 004]';
  static const String _dateToken = '[YYYY-MM-DD]';

  @override
  void initState() {
    super.initState();
    _originalNameToken = '[${widget.labels.batchRenameOriginalNameToken}]';
    _templateController = TextEditingController(text: _originalNameToken);
    final batchPaths = {for (final e in widget.entries) e.path};
    _otherExistingNames = {
      for (final e in widget.allEntries)
        if (!batchPaths.contains(e.path)) e.name,
    };
  }

  @override
  void dispose() {
    _templateController.dispose();
    _findController.dispose();
    _replaceController.dispose();
    _previewScrollController.dispose();
    super.dispose();
  }

  void _stepConflict(int delta, List<int> conflictIndices) {
    if (conflictIndices.isEmpty) return;
    final nextPos = (_activeConflictPos + delta) % conflictIndices.length;
    setState(() {
      _activeConflictPos = nextPos < 0 ? conflictIndices.length - 1 : nextPos;
    });
    final targetRow = conflictIndices[_activeConflictPos];
    if (_previewScrollController.hasClients) {
      final pos = _previewScrollController.position;
      const double approxRowHeight = 31.0;
      final targetOffset = (targetRow * approxRowHeight)
          .clamp(pos.minScrollExtent, pos.maxScrollExtent);
      _previewScrollController.animateTo(
        targetOffset,
        duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
        curve: AdwCurves.standard,
      );
    }
  }

  Widget _buildHighlightedName(
    String text,
    String query,
    TextStyle baseStyle, {
    required bool highlightMatches,
  }) {
    if (!highlightMatches || query.isEmpty || !text.contains(query)) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: baseStyle,
      );
    }
    final spans = <InlineSpan>[];
    int start = 0;
    while (start < text.length) {
      final idx = text.indexOf(query, start);
      if (idx == -1) {
        spans.add(TextSpan(text: text.substring(start)));
        break;
      }
      if (idx > start) {
        spans.add(TextSpan(text: text.substring(start, idx)));
      }
      spans.add(
        TextSpan(
          text: text.substring(idx, idx + query.length),
          style: baseStyle.copyWith(
            backgroundColor: AdwColors.orange5,
            color: AdwColors.light1,
          ),
        ),
      );
      start = idx + query.length;
    }
    return Text.rich(
      TextSpan(style: baseStyle, children: spans),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  String _formatDate(DateTime? dt) {
    final d = dt ?? DateTime.now();
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  String _computeNewName(AdwFileEntry entry, int index) {
    if (_mode == _AdwBatchRenameMode.template) {
      var result = _templateController.text;
      result = result.replaceAll(_originalNameToken, entry.name);
      result = result.replaceAll(_num1Token, '${index + 1}');
      result = result.replaceAll(
        _num2Token,
        (index + 1).toString().padLeft(2, '0'),
      );
      result = result.replaceAll(
        _num3Token,
        (index + 1).toString().padLeft(3, '0'),
      );
      result = result.replaceAll(_dateToken, _formatDate(entry.modified));
      return result.trim();
    }
    final find = _findController.text;
    if (find.isEmpty) return entry.name;
    return entry.name.replaceAll(find, _replaceController.text).trim();
  }

  void _insertToken(String token) {
    final sel = _templateController.selection;
    final text = _templateController.text;
    final start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final end = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
    final updated = text.replaceRange(start, end, token);
    _templateController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + token.length),
    );
    setState(() {});
  }

  void _showAddTokenMenu() {
    final box = _addButtonKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchorRect = box.localToGlobal(Offset.zero) & box.size;
    final labels = widget.labels;
    showAdwPopover(
      context: context,
      anchorRect: anchorRect,
      owner: _addButtonKey,
      parentAnchor: AdwPopoverAnchor.bottomRight,
      childAnchor: AdwPopoverAnchor.topRight,
      offset: const Offset(0, 6),
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 280),
      builder: (popoverContext, handle) {
        final theme = AdwTheme.of(popoverContext);
        return AdwPopoverSurface(
          arrowSide: AdwPopoverArrowSide.top,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AdwPopoverMenuItem(
                label: labels.batchRenameOriginalNameLabel,
                onTap: () {
                  handle.dismiss();
                  _insertToken(_originalNameToken);
                },
              ),
              AdwPopoverMenuItem(
                label: labels.batchRenameDateLabel,
                onTap: () {
                  handle.dismiss();
                  _insertToken(_dateToken);
                },
              ),
              const AdwPopoverDivider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
                child: Text(
                  labels.batchRenameAutoNumbersLabel,
                  style: theme.typography.caption.copyWith(
                    color: theme.colors.secondaryForeground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              for (final token in const [_num1Token, _num2Token, _num3Token])
                AdwPopoverMenuItem(
                  label: token.substring(1, token.length - 1),
                  onTap: () {
                    handle.dismiss();
                    _insertToken(token);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  String _resolveTitle() {
    final count = widget.entries.length;
    final folderCount = widget.entries.where((e) => e.isDirectory).length;
    final builder = widget.labels.batchRenameTitleBuilder;
    if (builder != null) {
      return builder(count, folderCount);
    }
    if (folderCount == count) {
      return 'Rename $count Folders';
    }
    if (folderCount == 0) {
      return 'Rename $count Files';
    }
    return 'Rename $count Files and Folders';
  }

  Widget _buildModeOption(
    BuildContext context, {
    required _AdwBatchRenameMode mode,
    required String label,
  }) {
    final theme = AdwTheme.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _mode = mode),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AdwRadio<_AdwBatchRenameMode>(
              value: mode,
              groupValue: _mode,
              onChanged: (value) {
                if (value != null) setState(() => _mode = value);
              },
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: theme.typography.body.copyWith(
                color: theme.colors.foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final labels = widget.labels;
    final title = _resolveTitle();

    final previews = <({AdwFileEntry entry, String newName})>[
      for (int i = 0; i < widget.entries.length; i++)
        (
          entry: widget.entries[i],
          newName: _computeNewName(widget.entries[i], i),
        ),
    ];

    final nameCounts = <String, int>{};
    for (final p in previews) {
      final key = _collisionKey(p.newName);
      nameCounts[key] = (nameCounts[key] ?? 0) + 1;
    }

    final rowErrors = <String?>[];
    final conflictIndices = <int>[];
    bool anyChanged = false;
    for (int i = 0; i < previews.length; i++) {
      final p = previews[i];
      if (p.newName != p.entry.name) anyChanged = true;
      String? rowError;
      if (p.newName.isEmpty) {
        rowError = labels.batchRenameErrorEmptyLabel;
      } else if (p.newName == '.' ||
          p.newName == '..' ||
          p.newName.contains('/') ||
          p.newName.contains('\\')) {
        rowError = labels.batchRenameErrorSlashesLabel;
      } else if ((nameCounts[_collisionKey(p.newName)] ?? 0) > 1) {
        rowError = labels.batchRenameErrorDuplicateBuilder != null
            ? labels.batchRenameErrorDuplicateBuilder!(p.newName)
            : labels.batchRenameErrorDuplicateLabel
                .replaceAll('{name}', p.newName);
      } else if (_hasNameCollision(_otherExistingNames, p.newName)) {
        rowError = labels.batchRenameErrorExistsBuilder != null
            ? labels.batchRenameErrorExistsBuilder!(p.newName)
            : labels.batchRenameErrorExistsLabel
                .replaceAll('{name}', p.newName);
      }
      if (rowError != null) {
        conflictIndices.add(i);
      }
      rowErrors.add(rowError);
    }

    final int clampedConflictPos = conflictIndices.isEmpty
        ? 0
        : _activeConflictPos.clamp(0, conflictIndices.length - 1);
    final String? activeError = conflictIndices.isEmpty
        ? null
        : rowErrors[conflictIndices[clampedConflictPos]];

    final canSubmit = anyChanged && conflictIndices.isEmpty;
    final separatorColor = theme.colors.windowForeground.withValues(
      alpha: theme.colors.isDark ? 0.12 : 0.10,
    );
    final conflictBg = theme.colors.warningColor;
    const conflictFg = AdwColors.dark5;
    final conflictBorderColor = AdwColors.dark5.withValues(alpha: 0.22);
    final findQuery = _findController.text;
    final highlightMatches =
        _mode == _AdwBatchRenameMode.replace && findQuery.isNotEmpty;

    return AdwDialog(
      contentWidth: 560.0,
      contentHeight: 460.0,
      title: title,
      child: Column(
        mainAxisSize: MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdwHeaderBar(
            isFlat: true,
            showWindowControls: false,
            showStartWindowControls: false,
            showEndWindowControls: false,
            start: AdwButton(
              onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
              child: Text(labels.cancelLabel),
            ),
            titleWidget: AdwWindowTitle(title: title),
            end: AdwButton.suggested(
              onPressed: canSubmit
                  ? () {
                      Navigator.of(context, rootNavigator: true).pop();
                      widget.onConfirm(previews);
                    }
                  : null,
              child: Text(labels.batchRenameConfirmLabel),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 10, 32, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Wrap(
                    spacing: 20,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      _buildModeOption(
                        context,
                        mode: _AdwBatchRenameMode.template,
                        label: labels.batchRenameTemplateModeLabel,
                      ),
                      _buildModeOption(
                        context,
                        mode: _AdwBatchRenameMode.replace,
                        label: labels.batchRenameReplaceModeLabel,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                if (_mode == _AdwBatchRenameMode.template)
                  AdwLinkedBox(
                    mainAxisSize: MainAxisSize.max,
                    dividerColor: separatorColor,
                    children: [
                      Expanded(
                        child: AdwEntry(
                          controller: _templateController,
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(AdwMetrics.buttonRadius),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: theme.colors.windowForeground
                              .withValues(alpha: 0.10),
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(AdwMetrics.buttonRadius),
                          ),
                        ),
                        child: AdwButton.flat(
                          key: _addButtonKey,
                          height: 34.0,
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(AdwMetrics.buttonRadius),
                          ),
                          onPressed: _showAddTokenMenu,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              widget.icons.resolvePlus(context, size: 14),
                              const SizedBox(width: 6),
                              Text(labels.batchRenameAddLabel),
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  Table(
                    columnWidths: const {
                      0: IntrinsicColumnWidth(),
                      1: FixedColumnWidth(12),
                      2: FlexColumnWidth(),
                    },
                    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                    children: [
                      TableRow(
                        children: [
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: Text(
                              labels.batchRenameExistingTextLabel,
                              style: theme.typography.body.copyWith(
                                color: theme.colors.secondaryForeground,
                              ),
                            ),
                          ),
                          const SizedBox.shrink(),
                          AdwEntry(
                            controller: _findController,
                            onChanged: (_) => setState(() {}),
                          ),
                        ],
                      ),
                      const TableRow(
                        children: [
                          SizedBox(height: 10),
                          SizedBox(height: 10),
                          SizedBox(height: 10),
                        ],
                      ),
                      TableRow(
                        children: [
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: Text(
                              labels.batchRenameReplaceWithLabel,
                              style: theme.typography.body.copyWith(
                                color: theme.colors.secondaryForeground,
                              ),
                            ),
                          ),
                          const SizedBox.shrink(),
                          AdwEntry(
                            controller: _replaceController,
                            onChanged: (_) => setState(() {}),
                          ),
                        ],
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Container(height: 1, color: separatorColor),
          Expanded(
            child: ListView.builder(
              controller: _previewScrollController,
              padding: const EdgeInsets.only(bottom: 12),
              itemCount: previews.length,
              itemBuilder: (context, index) {
                final item = previews[index];
                final isError = rowErrors[index] != null;
                final isChanged = item.newName != item.entry.name;
                final textColor =
                    isError ? conflictFg : theme.colors.foreground;
                final nameStyle = theme.typography.body.copyWith(
                  color: textColor,
                );
                return DecoratedBox(
                  decoration: BoxDecoration(
                    color: isError ? conflictBg : null,
                    border: Border(
                      bottom: BorderSide(
                        color: isError ? conflictBorderColor : separatorColor,
                        width: 1,
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildHighlightedName(
                            item.entry.name,
                            findQuery,
                            nameStyle,
                            highlightMatches: highlightMatches && !isError,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            '→',
                            style: theme.typography.body.copyWith(
                              color: textColor,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            item.newName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: nameStyle.copyWith(
                              fontWeight: isChanged && !isError
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (activeError != null)
            Container(
              decoration: BoxDecoration(
                color: theme.colors.windowForeground.withValues(
                  alpha: theme.colors.isDark ? 0.05 : 0.04,
                ),
                border: Border(
                  top: BorderSide(color: separatorColor, width: 1),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      activeError,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.typography.body.copyWith(
                        color: theme.colors.foreground,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AdwButton.flat(
                    width: 30,
                    height: 30,
                    padding: EdgeInsets.zero,
                    onPressed: conflictIndices.length > 1
                        ? () => _stepConflict(1, conflictIndices)
                        : null,
                    child: CustomPaint(
                      size: const Size(14, 14),
                      painter: AdwChevronPainter(
                        direction: AdwGlyphDirection.down,
                        color: conflictIndices.length > 1
                            ? theme.colors.foreground
                            : theme.colors.secondaryForeground
                                .withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                  AdwButton.flat(
                    width: 30,
                    height: 30,
                    padding: EdgeInsets.zero,
                    onPressed: conflictIndices.length > 1
                        ? () => _stepConflict(-1, conflictIndices)
                        : null,
                    child: CustomPaint(
                      size: const Size(14, 14),
                      painter: AdwChevronPainter(
                        direction: AdwGlyphDirection.up,
                        color: conflictIndices.length > 1
                            ? theme.colors.foreground
                            : theme.colors.secondaryForeground
                                .withValues(alpha: 0.45),
                      ),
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
