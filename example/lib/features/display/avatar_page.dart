import 'dart:math' as math;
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
    final result = await AdwPortal.openFiles(
      title: 'Select an Avatar',
      multiple: false,
    );
    final path = (result.isGranted &&
            result.value != null &&
            result.value!.isNotEmpty)
        ? result.value!.first
        : null;
    if (!mounted || path == null || path.isEmpty) return;

    if (kIsWeb) {
      setState(() {
        _customImagePath = null;
        _customImageWebUrl = path;
        _customImageWebName = AdwPortal.displayFileName(path);
      });
      return;
    }

    final lower = path.toLowerCase();
    const imageExts = ['.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp'];
    if (!imageExts.any(lower.endsWith)) {
      final l10n = AppLocalizations.of(context)!;
      AdwToastOverlay.of(context).addToast(
        AdwToast(title: Text(l10n.avatarInvalidImage)),
      );
      return;
    }
    setState(() {
      _customImageWebUrl = null;
      _customImagePath = path;
    });
  }

  Future<void> _exportAvatarToFile() async {
    final boundary =
        _avatarKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    final image = await boundary.toImage(pixelRatio: 2.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null || !mounted) return;
    final bytes = byteData.buffer.asUint8List();

    if (kIsWeb) {
      final res = await AdwPortal.saveFileBytes(
        fileName: 'avatar.png',
        bytes: bytes,
        mimeType: 'image/png',
      );
      if (!mounted) return;
      if (res.isGranted) {
        final l10n = AppLocalizations.of(context)!;
        AdwToastOverlay.of(context).addToast(
          AdwToast(title: Text(l10n.avatarExportedTo('avatar.png'))),
        );
      }
      return;
    }

    final result = await AdwPortal.saveFile(
      title: 'Save Avatar',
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
      if (!writeRes.isGranted || writeRes.value != true || !mounted) return;
    } else {
      await writeAvatarBytes(targetPath, bytes);
      if (!mounted) return;
    }

    final fileName = targetPath.startsWith('content://')
        ? 'avatar.png'
        : AdwPortal.displayFileName(targetPath);
    final l10n = AppLocalizations.of(context)!;
    AdwToastOverlay.of(context).addToast(
      AdwToast(title: Text(l10n.avatarExportedTo(fileName))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);
    final double bottomInset = adwBottomSystemInset(context);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 32, 16, 32 + bottomInset),
      child: Column(
        children: [
          RepaintBoundary(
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
          const SizedBox(height: 32),
          Text(
            l10n.pageAvatar,
            style: theme.typography.title1,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.avatarSubtitle,
            style: theme.typography.body,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 38),
          AdwClamp(
            maximumSize: 430,
            child: Column(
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
                      onChanged: (value) =>
                          setState(() => _showInitials = value),
                    ),
                    AdwActionRow(
                      title: Text(l10n.avatarFile),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 180),
                            child: AdwButton(
                              onPressed: _pickAvatarFile,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const AdwIcon(
                                    AdwIcons.document_open_symbolic,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      _customImageWebName != null
                                          ? _customImageWebName!
                                          : (_customImagePath != null
                                              ? AdwPortal.displayFileName(
                                                  _customImagePath!,
                                                )
                                              : l10n.avatarNone),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          AdwButton.flat(
                            padding: const EdgeInsets.all(6),
                            onPressed: (_customImagePath == null &&
                                    _customImageWebUrl == null)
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
                        onPressed: (_customImagePath == null &&
                                _customImageWebUrl == null)
                            ? null
                            : _exportAvatarToFile,
                        child: const AdwIcon(
                          AdwIcons.document_save_symbolic,
                          size: 16,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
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
            ),
          ),
        ],
      ),
    );
  }
}
