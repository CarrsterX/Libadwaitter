import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';
import 'avatar_file_stub.dart' if (dart.library.io) 'avatar_file_io.dart';

class AvatarPage extends StatefulWidget {
  const AvatarPage({super.key});

  @override
  State<AvatarPage> createState() => _AvatarPageState();
}

class _AvatarPageState extends State<AvatarPage> {
  final GlobalKey _avatarKey = GlobalKey();
  late final TextEditingController _textController;
  bool _showInitials = true;
  double _size = 128;
  String? _customImagePath;
  String? _customImageWebUrl;
  String? _customImageWebName;
  bool _isExporting = false;

  late final List<String> _contacts;

  static const _firstNames = [
    'Adam',
    'Adrian',
    'Anna',
    'Charlotte',
    'Frédérique',
    'Ilaria',
    'Jakub',
    'Jennyfer',
    'Julia',
    'Justin',
    'Mario',
    'Miriam',
    'Mohamed',
    'Nourimane',
    'Owen',
    'Peter',
    'Petra',
    'Rachid',
    'Rebecca',
    'Sarah',
    'Thibault',
    'Wolfgang',
  ];

  static const _lastNames = [
    'Bailey',
    'Bernard',
    'Bonnet',
    'Davis',
    'Durand',
    'Egger',
    'Fournier',
    'García',
    'González',
    'Han',
    'Kowalski',
    'Lefèvre',
    'López',
    'Martin',
    'Meyer',
    'Müller',
    'Novak',
    'Patel',
    'Rossi',
    'Schmidt',
    'Urasawa',
    'Weber',
  ];

  @override
  void initState() {
    super.initState();
    final rng = math.Random();
    _contacts = List.generate(30, (_) {
      final first = _firstNames[rng.nextInt(_firstNames.length)];
      final last = _lastNames[rng.nextInt(_lastNames.length)];
      return '$first $last';
    });
    _textController = TextEditingController(
      text: '${_firstNames[rng.nextInt(_firstNames.length)]} '
          '${_lastNames[rng.nextInt(_lastNames.length)]}',
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatarFile() async {
    final l10n = AppLocalizations.of(context)!;
    final result = await AdwPortal.openFiles(
      title: l10n.avatarSelectTitle,
      multiple: false,
    );
    final path =
        (result.isGranted && result.value != null && result.value!.isNotEmpty)
            ? result.value!.first
            : null;
    if (!mounted || path == null || path.isEmpty) return;

    final displayName = AdwPortal.displayFileName(path);
    final lower = displayName.toLowerCase();
    const imageExts = ['.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp'];
    if (!imageExts.any(lower.endsWith)) {
      final currentL10n = AppLocalizations.of(context)!;
      AdwToastOverlay.of(context).addToast(
        AdwToast(title: Text(currentL10n.avatarInvalidImage)),
      );
      return;
    }

    if (kIsWeb) {
      setState(() {
        _customImagePath = null;
        _customImageWebUrl = path;
        _customImageWebName = displayName;
      });
      return;
    }

    setState(() {
      _customImageWebUrl = null;
      _customImageWebName = null;
      _customImagePath = path;
    });
  }

  Future<void> _exportAvatarToFile() async {
    if (_isExporting) return;
    final boundary =
        _avatarKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    final l10n = AppLocalizations.of(context)!;

    setState(() => _isExporting = true);
    try {
      final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      final ByteData? byteData;
      try {
        byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      if (!mounted) return;
      if (byteData == null) {
        AdwToastOverlay.of(context).addToast(
          AdwToast(
              title: Text(AppLocalizations.of(context)!.avatarExportError)),
        );
        return;
      }
      final bytes = byteData.buffer.asUint8List();

      if (kIsWeb) {
        final res = await AdwPortal.saveFileBytes(
          fileName: 'avatar.png',
          bytes: bytes,
          mimeType: 'image/png',
        );
        if (!mounted) return;
        final currentL10n = AppLocalizations.of(context)!;
        if (res.isGranted) {
          AdwToastOverlay.of(context).addToast(
            AdwToast(title: Text(currentL10n.avatarExportedTo('avatar.png'))),
          );
        } else if (!res.isCancelled) {
          AdwToastOverlay.of(context).addToast(
            AdwToast(title: Text(currentL10n.avatarExportError)),
          );
        }
        return;
      }

      final result = await AdwPortal.saveFile(
        title: l10n.avatarSaveTitle,
        currentName: 'avatar.png',
      );
      final targetPath = result.isGranted ? result.value : null;
      if (!mounted || targetPath == null || targetPath.isEmpty) {
        return;
      }

      if (targetPath.startsWith('content://')) {
        final writeRes = await AdwPortal.writeUriBytes(
          uri: targetPath,
          bytes: bytes,
        );
        if (!mounted) return;
        if (!writeRes.isGranted || writeRes.value != true) {
          AdwToastOverlay.of(context).addToast(
            AdwToast(
              title: Text(AppLocalizations.of(context)!.avatarExportError),
            ),
          );
          return;
        }
      } else {
        await writeAvatarBytes(targetPath, bytes);
        if (!mounted) return;
      }

      final fileName = targetPath.startsWith('content://')
          ? 'avatar.png'
          : AdwPortal.displayFileName(targetPath);
      final currentL10n = AppLocalizations.of(context)!;
      AdwToastOverlay.of(context).addToast(
        AdwToast(title: Text(currentL10n.avatarExportedTo(fileName))),
      );
    } catch (_) {
      if (mounted) {
        AdwToastOverlay.of(context).addToast(
          AdwToast(
              title: Text(AppLocalizations.of(context)!.avatarExportError)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AdwPreferencesPage(
      icon: RepaintBoundary(
        key: _avatarKey,
        child: AdwAvatar(
          size: _size,
          text: _textController.text,
          showInitials: _showInitials,
          customImage: _customImageWebUrl != null
              ? NetworkImage(_customImageWebUrl!) as ImageProvider
              : (_customImagePath != null
                  ? avatarFileImage(_customImagePath!)
                  : null),
        ),
      ),
      title: Text(l10n.pageAvatar),
      description: Text(l10n.avatarSubtitle),
      maxWidth: 430,
      groupSpacing: 12,
      children: [
        AdwPreferencesGroup(
          margin: EdgeInsets.zero,
          children: [
            AdwEntryRow(
              title: Text(l10n.avatarText),
              controller: _textController,
              editIcon: const AdwIcon(
                AdwIcons.document_edit_symbolic,
                size: 16,
              ),
              onChanged: (_) => setState(() {}),
            ),
            AdwSwitchRow(
              title: Text(l10n.avatarShowInitials),
              value: _showInitials,
              onChanged: (value) => setState(() => _showInitials = value),
            ),
            AdwActionRow(
              title: Text(l10n.avatarFile),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: AdwButton(
                      onPressed: _pickAvatarFile,
                      child: AdwButtonContent(
                        icon: const AdwIcon(
                          AdwIcons.document_open_symbolic,
                          size: 16,
                        ),
                        label: _customImageWebName != null
                            ? _customImageWebName!
                            : (_customImagePath != null
                                ? AdwPortal.displayFileName(_customImagePath!)
                                : l10n.avatarNone),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  AdwButton.flat(
                    padding: const EdgeInsets.all(6),
                    onPressed:
                        (_customImagePath == null && _customImageWebUrl == null)
                            ? null
                            : () => setState(() {
                                  _customImagePath = null;
                                  _customImageWebUrl = null;
                                  _customImageWebName = null;
                                }),
                    child: const AdwIcon(
                      AdwIcons.user_trash_symbolic,
                      size: 16,
                    ),
                  ),
                ],
              ),
            ),
            AdwSpinRow(
              title: Text(l10n.avatarSize),
              value: _size,
              min: 24,
              max: 320,
              step: 8,
              onChanged: (value) => setState(() => _size = value),
            ),
            AdwActionRow(
              title: Text(l10n.avatarExportToFile),
              trailing: AdwButton.flat(
                padding: const EdgeInsets.all(6),
                onPressed: _isExporting ? null : _exportAvatarToFile,
                child: const AdwIcon(
                  AdwIcons.document_save_symbolic,
                  size: 16,
                ),
              ),
            ),
          ],
        ),
        AdwPreferencesGroup(
          margin: EdgeInsets.zero,
          children: [
            for (final name in _contacts)
              AdwActionRow(
                minHeight: 64,
                prefix: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: AdwAvatar(
                    size: 40,
                    text: name,
                    showInitials: true,
                  ),
                ),
                title: Text(name),
              ),
          ],
        ),
      ],
    );
  }
}
