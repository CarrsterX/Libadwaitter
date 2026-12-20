import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_file_backend.dart';
import 'adw_file_entry.dart';
import 'adw_file_view_config.dart';
import 'adw_file_view_scope.dart';

/// Opens the GNOME-style "New Folder" dialog and returns the entered folder name.
Future<String?> showAdwNewFolderDialog(
  BuildContext context, {
  required Set<String> existingNames,
}) {
  return showAdwDialog<String>(
    context: context,
    builder: (_) => _AdwNewFolderDialog(existingNames: existingNames),
  );
}

class _AdwNewFolderDialog extends StatefulWidget {
  final Set<String> existingNames;

  const _AdwNewFolderDialog({required this.existingNames});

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
      title: (AdwFileViewScope.maybeOf(context)?.config ??
              const AdwFileViewConfig())
          .labels
          .newFolderTitle,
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
              title: (AdwFileViewScope.maybeOf(context)?.config ??
                      const AdwFileViewConfig())
                  .labels
                  .newFolderTitle,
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
                      title: Text(
                        (AdwFileViewScope.maybeOf(context)?.config ??
                                const AdwFileViewConfig())
                            .labels
                            .folderNameLabel,
                      ),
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
                    child: Text(
                      (AdwFileViewScope.maybeOf(context)?.config ??
                              const AdwFileViewConfig())
                          .labels
                          .createLabel,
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

/// Opens an inline rename popover anchored beneath [anchorRect].
void showAdwRenamePopover(
  BuildContext context, {
  required AdwFileEntry entry,
  required Set<String> existingNames,
  required Rect anchorRect,
  required ValueChanged<String> onRename,
}) {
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
  final ValueChanged<String> onRename;

  const _AdwRenamePopoverContent({
    required this.entry,
    required this.existingNames,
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

  String? get _validationError {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty || trimmed == widget.entry.name) return null;
    if (trimmed.contains('/') || trimmed.contains('\\')) {
      return 'Name cannot contain slashes';
    }
    if (widget.existingNames.contains(trimmed)) {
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

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            (AdwFileViewScope.maybeOf(context)?.config ??
                    const AdwFileViewConfig())
                .labels
                .renameTitle,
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
                onPressed: _canSubmit ? _submit : null,
                child: Text(
                  (AdwFileViewScope.maybeOf(context)?.config ??
                          const AdwFileViewConfig())
                      .labels
                      .renameTitle,
                ),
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
        ],
      ),
    );
  }
}

/// Opens a destructive confirmation dialog for deleting [entry].
Future<bool?> showAdwDeleteConfirmationDialog(
  BuildContext context, {
  required AdwFileEntry entry,
}) {
  return showAdwAlertDialog<bool>(
    context: context,
    heading: Text('Delete "${entry.name}"?'),
    body: Text(
      entry.isDirectory
          ? 'This folder and all of its contents will be permanently deleted.'
          : 'This file will be permanently deleted.',
    ),
    actions: [
      AdwButton(
        onPressed: () => Navigator.of(context, rootNavigator: true).pop(false),
        child: Text(
          (AdwFileViewScope.maybeOf(context)?.config ??
                  const AdwFileViewConfig())
              .labels
              .cancelLabel,
        ),
      ),
      AdwButton.destructive(
        onPressed: () => Navigator.of(context, rootNavigator: true).pop(true),
        child: Text(
          (AdwFileViewScope.maybeOf(context)?.config ??
                  const AdwFileViewConfig())
              .labels
              .deleteLabel,
        ),
      ),
    ],
  );
}

/// Opens a destructive confirmation dialog for emptying the Trash.
Future<bool?> showAdwEmptyTrashConfirmationDialog(BuildContext context) {
  final labels = (AdwFileViewScope.maybeOf(context)?.config ??
          const AdwFileViewConfig())
      .labels;
  return showAdwAlertDialog<bool>(
    context: context,
    heading: Text(labels.emptyTrashDialogTitle),
    body: Text(labels.emptyTrashDialogBody),
    actions: [
      AdwButton(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10.5),
        borderRadius: BorderRadius.circular(12),
        onPressed: () =>
            Navigator.of(context, rootNavigator: true).pop(false),
        child: Text(labels.cancelLabel),
      ),
      AdwButton.destructive(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10.5),
        borderRadius: BorderRadius.circular(12),
        onPressed: () =>
            Navigator.of(context, rootNavigator: true).pop(true),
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
                    subtitle: Text(entry.isDirectory ? 'Folder' : 'File'),
                  ),
                  if (entry.isDirectory)
                    AdwActionRow(
                      title: Text(labels.contentsLabel),
                      subtitle: Text(
                        itemCount == null
                            ? 'Unknown'
                            : '$itemCount ${itemCount == 1 ? 'item' : 'items'}',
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
