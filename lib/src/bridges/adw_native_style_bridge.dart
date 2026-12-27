import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

import 'adw_style_emoji_stub.dart'
    if (dart.library.io) 'adw_style_emoji_io.dart' as style_emoji;

/// Native `libadwaitter/style` bridge supplying live Linux, Windows, and
/// Android system appearance, dynamic accent colors, Linux color emoji font
/// loading, Android window background sync, and Android multi-window detection.
///
/// Registered automatically by `LibadwaitterDartPlugin.registerWith()`.
class AdwNativeStyleDelegate implements AdwStyleDelegate {
  static const MethodChannel _channel = MethodChannel('libadwaitter/style');

  bool _handlerRegistered = false;
  bool _emojiFontLoaded = false;

  @override
  void initialize(AdwStyleManager manager) {
    if (kIsWeb) return;

    final bool isAndroid = defaultTargetPlatform == TargetPlatform.android;
    final bool isDesktop = defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows;
    if (!isAndroid && !isDesktop) {
      return;
    }

    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSystemAppearanceChanged') {
        final Map<dynamic, dynamic>? args =
            call.arguments as Map<dynamic, dynamic>?;
        if (args != null) {
          _applyAppearanceMap(manager, args);
        }
      } else if (call.method == 'onSystemDynamicAccentChanged') {
        final Map<dynamic, dynamic>? args =
            call.arguments as Map<dynamic, dynamic>?;
        final int? lightArgb = args?['light'] as int?;
        final int? darkArgb = args?['dark'] as int?;
        manager.applyPlatformDynamicAccent(
          light: lightArgb != null ? Color(lightArgb) : null,
          dark: darkArgb != null ? Color(darkArgb) : null,
        );
      }
    });

    if (isAndroid) {
      _fetchAndroidDynamicAccent(manager);
      return;
    }

    _fetchInitialAppearance(manager);
    if (defaultTargetPlatform == TargetPlatform.linux) {
      _loadSystemEmojiFont(manager);
    }
  }

  @override
  Future<void> refreshSystemAppearance(AdwStyleManager manager) async {
    if (kIsWeb) return;
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _fetchAndroidDynamicAccent(manager);
    } else if (defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows) {
      await _fetchInitialAppearance(manager);
    }
  }

  @override
  Future<void> setWindowBackground(Color color) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>(
        'setWindowBackground',
        <String, Object>{'color': color.toARGB32()},
      );
    } catch (_) {
      // Gracefully ignore when host runner does not expose setWindowBackground.
    }
  }

  @override
  Future<bool?> isInMultiWindowMode() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      return await _channel.invokeMethod<bool>('isInMultiWindowMode');
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _emojiFontLoaded = false;
    if (_handlerRegistered) {
      _handlerRegistered = false;
      _channel.setMethodCallHandler(null);
    }
  }

  Future<void> _fetchAndroidDynamicAccent(AdwStyleManager manager) async {
    try {
      final Map<dynamic, dynamic>? result = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('getSystemDynamicAccent');
      if (result == null) {
        manager.applyPlatformDynamicAccent(light: null, dark: null);
        return;
      }
      final int? lightArgb = result['light'] as int?;
      final int? darkArgb = result['dark'] as int?;
      manager.applyPlatformDynamicAccent(
        light: lightArgb != null ? Color(lightArgb) : null,
        dark: darkArgb != null ? Color(darkArgb) : null,
      );
    } catch (_) {
      // Gracefully fall back to standard Adwaita accent colors if unavailable.
    }
  }

  Future<void> _loadSystemEmojiFont(AdwStyleManager manager) async {
    if (_emojiFontLoaded) return;
    _emojiFontLoaded = true;
    try {
      String? fontPath;
      try {
        fontPath =
            await _channel.invokeMethod<String>('getSystemEmojiFontPath');
      } catch (_) {
        // Fall back to direct fc-match query if runner does not implement method.
      }
      if (fontPath == null || fontPath.isEmpty) {
        fontPath = await style_emoji.querySystemEmojiFontPath();
      }
      if (fontPath == null || fontPath.isEmpty) return;
      final bytes = await style_emoji.readLocalFileBytes(fontPath);
      if (bytes == null) return;
      final loader = FontLoader(AdwTypography.systemEmojiFamily)
        ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      await loader.load();
      manager.notifySystemFontLoaded();
    } catch (_) {
      _emojiFontLoaded = false;
    }
  }

  Future<void> _fetchInitialAppearance(AdwStyleManager manager) async {
    try {
      final Map<dynamic, dynamic>? result = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('getSystemAppearance');
      if (result != null) {
        _applyAppearanceMap(manager, result);
      }
    } catch (_) {
      // Gracefully retain platformBrightness / default accent if unavailable.
    }
  }

  static void _applyAppearanceMap(
    AdwStyleManager manager,
    Map<dynamic, dynamic> map,
  ) {
    final String? schemeStr = map['colorScheme'] as String?;
    final String? accentStr = map['accentColor'] as String?;
    final bool highContrast = map['highContrast'] as bool? ?? false;

    final appearance = AdwSystemAppearance(
      colorScheme: _parseColorScheme(schemeStr),
      accentColor: _parseAccentColor(accentStr),
      highContrast: highContrast,
    );

    final bool hasDynamicKeys = map.containsKey('dynamicAccentLight') ||
        map.containsKey('dynamicAccentDark') ||
        map.containsKey('accentArgb');
    Color? dynamicLight;
    Color? dynamicDark;
    if (hasDynamicKeys) {
      final int? lightArgb =
          (map['dynamicAccentLight'] as int?) ?? (map['accentArgb'] as int?);
      final int? darkArgb =
          (map['dynamicAccentDark'] as int?) ?? (map['accentArgb'] as int?);
      dynamicLight = lightArgb != null ? Color(lightArgb) : null;
      dynamicDark = darkArgb != null ? Color(darkArgb) : null;
    }

    // Appearance snapshots are authoritative: when dynamic accent keys are
    // omitted (for example when Windows disables custom accent color), clear
    // any previously cached dynamic accent rather than keeping stale colors.
    manager.applyPlatformAppearance(
      appearance: appearance,
      hasDynamicAccent: true,
      dynamicAccentLight: dynamicLight,
      dynamicAccentDark: dynamicDark,
    );
  }

  static AdwSystemColorScheme _parseColorScheme(String? value) {
    switch (value) {
      case 'prefer-dark':
        return AdwSystemColorScheme.preferDark;
      case 'prefer-light':
        return AdwSystemColorScheme.preferLight;
      default:
        return AdwSystemColorScheme.defaultScheme;
    }
  }

  static AdwAccentColor _parseAccentColor(String? value) {
    switch (value) {
      case 'teal':
        return AdwAccentColor.teal;
      case 'green':
        return AdwAccentColor.green;
      case 'yellow':
        return AdwAccentColor.yellow;
      case 'orange':
        return AdwAccentColor.orange;
      case 'red':
        return AdwAccentColor.red;
      case 'pink':
        return AdwAccentColor.pink;
      case 'purple':
        return AdwAccentColor.purple;
      case 'slate':
        return AdwAccentColor.slate;
      case 'blue':
      default:
        return AdwAccentColor.blue;
    }
  }
}
