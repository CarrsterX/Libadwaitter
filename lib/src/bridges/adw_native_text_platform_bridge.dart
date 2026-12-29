import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

import '../adw_portal.dart';

/// Native `libadwaitter/text_actions` + [AdwPortal] bridge supplying localized
/// OS menu labels, Android `ACTION_PROCESS_TEXT` actions, Linux native touch
/// magnifier, system sharing, and desktop emoji picker to
/// [AdwTextSelectionControls] and [AdwTerminalView].
///
/// Registered automatically by `LibadwaitterDartPlugin.registerWith()`.
class AdwNativeTextPlatformDelegate implements AdwTextPlatformDelegate {
  static const MethodChannel _textActionsChannel =
      MethodChannel('libadwaitter/text_actions');

  @override
  bool get supportsLocalizedLabels =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.linux);

  @override
  bool get supportsShare =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.linux ||
      defaultTargetPlatform == TargetPlatform.windows;

  @override
  bool get supportsEmojiPicker =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows);

  @override
  bool get supportsTextActions =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  bool get supportsNativeMagnifier =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  @override
  Future<Map<String, String>> getLocalizedLabels() async {
    if (!supportsLocalizedLabels) return const <String, String>{};
    try {
      final raw = await _textActionsChannel
          .invokeMapMethod<String, dynamic>('getLocalizedLabels');
      if (raw == null) return const <String, String>{};
      return raw.map((k, v) => MapEntry(k, v?.toString() ?? ''));
    } catch (_) {
      return const <String, String>{};
    }
  }

  @override
  Future<void> shareText(String text) async {
    if (text.isEmpty || !supportsShare) return;
    try {
      await AdwPortal.share(text: text);
    } catch (_) {}
  }

  @override
  Future<String?> pickEmoji({Offset? anchor}) async {
    if (!supportsEmojiPicker) return null;
    try {
      final result = await AdwPortal.pickEmoji(
        x: anchor?.dx,
        y: anchor?.dy,
      );
      if (result.isGranted &&
          result.value != null &&
          result.value!.isNotEmpty) {
        return result.value;
      }
    } catch (_) {}
    return null;
  }

  @override
  Future<List<AdwPlatformTextAction>> getTextActions() async {
    if (!supportsTextActions) return const <AdwPlatformTextAction>[];
    try {
      final raw =
          await _textActionsChannel.invokeListMethod<dynamic>('getTextActions');
      if (raw == null) return const <AdwPlatformTextAction>[];
      final actions = <AdwPlatformTextAction>[];
      for (final entry in raw) {
        if (entry is! Map) continue;
        final label = entry['label']?.toString() ?? '';
        final pkg = entry['packageName']?.toString() ?? '';
        final cls = entry['className']?.toString() ?? '';
        if (label.isEmpty || pkg.isEmpty || cls.isEmpty) continue;
        final id = entry['id']?.toString() ?? '$pkg/$cls';
        final rawIcon = entry['iconBytes'];
        actions.add(
          AdwPlatformTextAction(
            id: id,
            label: label,
            packageName: pkg,
            className: cls,
            iconBytes:
                rawIcon is Uint8List && rawIcon.isNotEmpty ? rawIcon : null,
          ),
        );
      }
      return actions;
    } catch (_) {
      return const <AdwPlatformTextAction>[];
    }
  }

  @override
  Future<String?> performTextAction(
    AdwPlatformTextAction action, {
    required String text,
    required bool readOnly,
  }) async {
    if (!supportsTextActions) return null;
    try {
      return await _textActionsChannel.invokeMethod<String>(
        'performTextAction',
        <String, Object>{
          'packageName': action.packageName,
          'className': action.className,
          'text': text,
          'readOnly': readOnly,
        },
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> updateMagnifier(AdwNativeMagnifierParams params) async {
    if (!supportsNativeMagnifier) return false;
    try {
      final ok = await _textActionsChannel.invokeMethod<bool>(
        'updateMagnifier',
        <String, Object>{
          'x': params.x,
          'y': params.y,
          'text': params.text,
          'fontFamily': params.fontFamily,
          'fontSize': params.fontSize,
          'caretIndex': params.caretIndex,
          'selectionStart': params.selectionStart,
          'selectionEnd': params.selectionEnd,
          'hasSelection': params.hasSelection,
          'textColor': params.textColor,
          'bgColor': params.bgColor,
          'selectionColor': params.selectionColor,
          'cursorColor': params.cursorColor,
        },
      );
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> hideMagnifier() async {
    if (!supportsNativeMagnifier) return;
    try {
      await _textActionsChannel.invokeMethod<void>('hideMagnifier');
    } catch (_) {}
  }
}
