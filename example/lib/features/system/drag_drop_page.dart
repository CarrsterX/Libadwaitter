import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

import 'drag_out_file_stub.dart' if (dart.library.io) 'drag_out_file_io.dart';

class DragDropPage extends StatefulWidget {
  const DragDropPage({super.key});

  @override
  State<DragDropPage> createState() => _DragDropPageState();
}

class _DragDropPageState extends State<DragDropPage> {
  final List<({String title, String subtitle})> _droppedItems = [];
  final List<String> _droppedFiles = [];
  final GlobalKey _emojiButtonKey = GlobalKey();
  String _selectedEmoji = '🐧';
  String? _exampleAssetPath;
  String _exampleAssetText = 'Hello World!';
  bool _isDropTargetFocused = false;

  @override
  void initState() {
    super.initState();
    _prepareExampleAssetFile();
  }

  Future<void> _prepareExampleAssetFile() async {
    try {
      final text = await rootBundle.loadString('assets/example.txt');
      _exampleAssetText = text.trim().isNotEmpty ? text : 'Hello World!';
      final path = await materializeExampleAssetFile(_exampleAssetText);
      if (mounted && path != null) {
        setState(() => _exampleAssetPath = path);
      }
    } catch (_) {
      // Fallback to plain text if asset cannot be materialized
    }
  }

  void _handleDrop(List<String> files, String? text) {
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    setState(() {
      for (final path in files) {
        final name = path.split(RegExp(r'[/\\]')).last;
        _droppedItems.insert(0, (title: name, subtitle: '[$ts] File: $path'));
        _droppedFiles.insert(0, path);
      }
      if (text != null && text.isNotEmpty) {
        _droppedItems.insert(0, (title: text, subtitle: '[$ts] Dropped text'));
      }
      while (_droppedItems.length > 15) {
        _droppedItems.removeLast();
      }
      while (_droppedFiles.length > 10) {
        _droppedFiles.removeLast();
      }
    });
  }

  Future<void> _shareText(BuildContext toastContext) async {
    final res = await AdwPortal.share(
      title: 'Share from Adwaitter Demo',
      subject: 'Libadwaitter',
      text:
          'Shared from Adwaitter Demo — https://github.com/CarrsterX/Libadwaitter',
    );
    if (!mounted || !toastContext.mounted) return;
    final l10n = AppLocalizations.of(toastContext)!;
    AdwToastOverlay.maybeOf(toastContext)?.addToast(
      AdwToast(
        title: Text(
          res.isGranted
              ? l10n.dndShareOpened
              : l10n.dndShareStatus(res.status.name),
        ),
      ),
    );
  }

  Future<void> _pickEmoji(BuildContext toastContext) async {
    double? x;
    double? y;
    final box =
        _emojiButtonKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final pos =
          box.localToGlobal(Offset(box.size.width / 2, box.size.height));
      x = pos.dx;
      y = pos.dy;
    }
    final res = await AdwPortal.pickEmoji(x: x, y: y);
    if (!mounted) return;
    if (res.isGranted && res.value != null && res.value!.isNotEmpty) {
      setState(() => _selectedEmoji = res.value!);
    } else if (toastContext.mounted && res.isUnsupported) {
      final l10n = AppLocalizations.of(toastContext)!;
      AdwToastOverlay.maybeOf(toastContext)?.addToast(
        AdwToast(
          title: Text(l10n.dndEmojiUnsupported),
        ),
      );
    }
  }

  Future<void> _shareDroppedFiles(BuildContext toastContext) async {
    if (_droppedFiles.isEmpty) return;
    final res = await AdwPortal.share(
      title: 'Share Dropped Files',
      filePaths: _droppedFiles,
    );
    if (!mounted || !toastContext.mounted) return;
    final l10n = AppLocalizations.of(toastContext)!;
    AdwToastOverlay.maybeOf(toastContext)?.addToast(
      AdwToast(
        title: Text(
          res.isGranted
              ? l10n.dndShareFilesOpened
              : l10n.dndShareStatus(res.status.name),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);

    return Builder(
      builder: (toastContext) => AdwPreferencesPage(
        children: [
          AdwStatusPage(
            icon: const AdwIcon(AdwIcons.folder_download_symbolic, size: 128),
            title: Text(AppLocalizations.of(context)!.pageDragDrop),
            description: Text(AppLocalizations.of(context)!.dragDropDesc),
          ),
          const SizedBox(height: 16),
          AdwPreferencesGroup(
            title: Text(AppLocalizations.of(context)!.dndShareSheet),
            children: [
              AdwActionRow(
                title: Text(AppLocalizations.of(context)!.dndShareSampleText),
                subtitle:
                    Text(AppLocalizations.of(context)!.dndShareSampleDesc),
                trailing: AdwButton.suggested(
                  onPressed: () => _shareText(toastContext),
                  child: Text(AppLocalizations.of(context)!.dndShare),
                ),
              ),
              if (!kIsWeb &&
                  (defaultTargetPlatform == TargetPlatform.linux ||
                      defaultTargetPlatform == TargetPlatform.windows ||
                      defaultTargetPlatform == TargetPlatform.android))
                AdwActionRow(
                  title:
                      Text(AppLocalizations.of(context)!.dndShareDroppedFiles),
                  subtitle: Text(
                    _droppedFiles.isEmpty
                        ? AppLocalizations.of(context)!.dndShareDroppedEmpty
                        : '${_droppedFiles.length} file(s) ready to share',
                  ),
                  trailing: AdwButton(
                    onPressed: _droppedFiles.isNotEmpty
                        ? () => _shareDroppedFiles(toastContext)
                        : null,
                    child: Text(AppLocalizations.of(context)!.dndShareFiles),
                  ),
                ),
              if (!kIsWeb &&
                  (defaultTargetPlatform == TargetPlatform.linux ||
                      defaultTargetPlatform == TargetPlatform.windows))
                AdwActionRow(
                  title: Text(AppLocalizations.of(context)!.dndEmojiChooser),
                  subtitle: Text('Selected: $_selectedEmoji'),
                  trailing: AdwButton(
                    key: _emojiButtonKey,
                    onPressed: () => _pickEmoji(toastContext),
                    child: Text('Pick $_selectedEmoji'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (!kIsWeb &&
              (defaultTargetPlatform == TargetPlatform.linux ||
                  defaultTargetPlatform == TargetPlatform.windows ||
                  defaultTargetPlatform == TargetPlatform.android)) ...[
            AdwPreferencesGroup(
              title: Text(AppLocalizations.of(context)!.dndDragOut),
              description: Text(AppLocalizations.of(context)!.dndDragOutDesc),
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                  child: Center(
                    child: AdwDragSource(
                      filesProvider: () => _exampleAssetPath != null
                          ? <String>[_exampleAssetPath!]
                          : const <String>[],
                      text: _exampleAssetText,
                      child: _NautilusFileTile(
                        fileName: 'example.txt',
                        subtitle: '13 bytes',
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          AdwDropTarget(
            onDrop: _handleDrop,
            builder: (context, isDraggingOver, child) {
              return Semantics(
                container: true,
                label: 'Drop files or text here',
                child: FocusableActionDetector(
                  onShowFocusHighlight: (focused) {
                    if (_isDropTargetFocused != focused) {
                      setState(() => _isDropTargetFocused = focused);
                    }
                  },
                  child: AnimatedContainer(
                    duration:
                        AdwCurves.resolve(context, AdwCurves.shortDuration),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 36),
                    decoration: BoxDecoration(
                      color: isDraggingOver
                          ? theme.colors.accentColor.withValues(alpha: 0.14)
                          : theme.colors.cardBackground,
                      borderRadius:
                          BorderRadius.circular(AdwMetrics.cardRadius),
                      border: Border.all(
                        color: isDraggingOver
                            ? theme.colors.accentColor
                            : (_isDropTargetFocused
                                ? theme.colors.focusBorderColor
                                : (theme.colors.isHighContrast
                                    ? theme.colors.borderColor
                                    : theme.colors.windowForeground
                                        .withValues(alpha: 0.14))),
                        width: (isDraggingOver || _isDropTargetFocused)
                            ? 2.0
                            : 1.0,
                      ),
                    ),
                    child: child,
                  ),
                ),
              );
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AdwIcon(
                  AdwIcons.folder_download_symbolic,
                  size: 36,
                  color: theme.colors.accentColor,
                ),
                const SizedBox(height: 12),
                Text(
                  'Drop files or text here',
                  style: theme.typography.title4,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  'Supports multi-file drops and plain text / URLs',
                  style: theme.typography.body.copyWith(
                    color:
                        theme.colors.windowForeground.withValues(alpha: 0.65),
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          AdwPreferencesGroup(
            title: const Text('Dropped Items'),
            headerSuffix: _droppedItems.isNotEmpty
                ? AdwButton.flat(
                    onPressed: () => setState(_droppedItems.clear),
                    child: const Text('Clear'),
                  )
                : null,
            children: _droppedItems.isEmpty
                ? [
                    AdwActionRow(
                      title: Text(
                        'Nothing dropped yet',
                        style: theme.typography.body.copyWith(
                          color: theme.colors.windowForeground
                              .withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                  ]
                : _droppedItems
                    .map(
                      (item) => AdwActionRow(
                        title: Text(item.title),
                        subtitle: Text(item.subtitle),
                      ),
                    )
                    .toList(growable: false),
          ),
        ],
      ),
    );
  }
}

class _NautilusFileTile extends StatefulWidget {
  final String fileName;
  final String subtitle;

  const _NautilusFileTile({
    required this.fileName,
    required this.subtitle,
  });

  @override
  State<_NautilusFileTile> createState() => _NautilusFileTileState();
}

class _NautilusFileTileState extends State<_NautilusFileTile> {
  bool _isHovered = false;
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);

    return Semantics(
      button: true,
      label: widget.fileName,
      child: FocusableActionDetector(
        onShowHoverHighlight: (hovered) {
          if (_isHovered != hovered) setState(() => _isHovered = hovered);
        },
        onShowFocusHighlight: (focused) {
          if (_isFocused != focused) setState(() => _isFocused = focused);
        },
        child: AnimatedContainer(
          duration: AdwCurves.resolve(context, AdwCurves.shortDuration),
          width: 128,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            color: (_isHovered || _isFocused)
                ? theme.colors.hoverColor
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(10),
            border: _isFocused
                ? Border.all(color: theme.colors.focusBorderColor, width: 2.0)
                : (theme.colors.isHighContrast && _isHovered)
                    ? Border.all(color: theme.colors.borderColor, width: 1.0)
                    : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AdwFullColorIcon(
                AdwFullColorIcons.text_x_generic,
                size: 96,
              ),
              const SizedBox(height: 8),
              Text(
                widget.fileName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.typography.body.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.typography.caption.copyWith(
                  color: theme.colors.secondaryForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
