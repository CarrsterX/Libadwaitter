import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_file_backend.dart';
import 'adw_file_entry.dart';
import 'adw_file_view_config.dart';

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
            widget.entry.isDirectory ? 'Rename Folder' : 'Rename File',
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
                child: const Text('Rename'),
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
  return showAdwDialog<bool>(
    context: context,
    builder: (dialogContext) => AdwDialog(
      contentWidth: 380.0,
      title: 'Delete "${entry.name}"?',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Delete "${entry.name}"?',
              style: AdwTheme.of(dialogContext).typography.title2,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              entry.isDirectory
                  ? 'This folder and all of its contents will be permanently deleted.'
                  : 'This file will be permanently deleted.',
              style: AdwTheme.of(dialogContext).typography.body,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: AdwButton.pill(
                    onPressed: () =>
                        Navigator.of(dialogContext, rootNavigator: true)
                            .pop(false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AdwButton.pill(
                    style: AdwButtonStyle.destructive,
                    onPressed: () =>
                        Navigator.of(dialogContext, rootNavigator: true)
                            .pop(true),
                    child: const Text('Delete'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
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

  await showAdwDialog<void>(
    context: context,
    builder: (_) => AdwDialog(
      contentWidth: 400.0,
      title: '${entry.name} Properties',
      child: AdwToolbarView(
        topBar: const AdwHeaderBar(
          isFlat: true,
          showWindowControls: true,
          showStartWindowControls: false,
          showEndWindowControls: true,
          titleWidget: AdwWindowTitle(title: 'Properties'),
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
                    title: const Text('Type'),
                    subtitle: Text(entry.isDirectory ? 'Folder' : 'File'),
                  ),
                  if (entry.isDirectory)
                    AdwActionRow(
                      title: const Text('Contents'),
                      subtitle: Text(
                        itemCount == null
                            ? 'Unknown'
                            : '$itemCount ${itemCount == 1 ? 'item' : 'items'}',
                      ),
                    )
                  else
                    AdwActionRow(
                      title: const Text('Size'),
                      subtitle: Text(
                        '${formatAdwFileSize(entry.sizeBytes)} (${entry.sizeBytes} bytes)',
                      ),
                    ),
                  AdwActionRow(
                    title: const Text('Parent Folder'),
                    subtitle: Text(parent),
                  ),
                  if (modified != null)
                    AdwActionRow(
                      title: const Text('Modified'),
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
