import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Native `libadwaitter/settings` bridge supplying host desktop and Android
/// animation, window button layout, accessibility, and contrast settings to
/// [AdwDesktopSettings].
///
/// Registered automatically by `LibadwaitterDartPlugin.registerWith()`.
class AdwNativeDesktopSettingsDelegate implements AdwDesktopSettingsDelegate {
  static const MethodChannel _channel = MethodChannel('libadwaitter/settings');

  _AndroidSettingsLifecycleObserver? _lifecycleObserver;
  bool _initialized = false;

  @override
  void initialize() {
    if (_initialized || kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.linux &&
        defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.windows) {
      return;
    }
    _initialized = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onAnimationSettingsChanged') {
        final Map<dynamic, dynamic>? args =
            call.arguments as Map<dynamic, dynamic>?;
        if (args != null) {
          _updateAnimationFromMap(args);
        }
      } else if (call.method == 'onWindowButtonLayoutChanged') {
        final String? layout = call.arguments as String?;
        if (layout != null) {
          AdwDesktopSettings.updateWindowButtonLayout(
            AdwWindowButtonLayout.parse(layout),
          );
        }
      } else if (call.method == 'onAccessibilitySettingsChanged') {
        final Map<dynamic, dynamic>? args =
            call.arguments as Map<dynamic, dynamic>?;
        if (args != null) {
          _updateAccessibilityFromMap(args);
        }
      } else if (call.method == 'onContrastSettingsChanged') {
        final Map<dynamic, dynamic>? args =
            call.arguments as Map<dynamic, dynamic>?;
        if (args != null) {
          _updateContrastFromMap(args);
        }
      }
    });

    if (defaultTargetPlatform == TargetPlatform.android) {
      _lifecycleObserver ??= _AndroidSettingsLifecycleObserver(this);
      WidgetsBinding.instance.addObserver(_lifecycleObserver!);
    }

    _fetchInitialSettings();
  }

  @override
  Future<void> refreshAnimationSettings() async {
    if (kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.linux &&
        defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.windows) {
      return;
    }
    try {
      final Map<dynamic, dynamic>? result = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('getAnimationSettings');
      if (result != null) {
        _updateAnimationFromMap(result);
      }
    } catch (_) {
      // Gracefully retain current animation settings if channel is unavailable.
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final Map<dynamic, dynamic>? contrast = await _channel
            .invokeMethod<Map<dynamic, dynamic>>('getContrastSettings');
        if (contrast != null) {
          _updateContrastFromMap(contrast);
        }
      } catch (_) {
        // Gracefully retain current contrast settings if channel is unavailable.
      }
    }
  }

  @override
  void dispose() {
    if (_initialized) {
      _initialized = false;
      _channel.setMethodCallHandler(null);
    }
    if (_lifecycleObserver != null) {
      WidgetsBinding.instance.removeObserver(_lifecycleObserver!);
      _lifecycleObserver = null;
    }
  }

  Future<void> _fetchInitialSettings() async {
    await refreshAnimationSettings();

    if (defaultTargetPlatform == TargetPlatform.linux) {
      try {
        final String? layout =
            await _channel.invokeMethod<String>('getWindowButtonLayout');
        if (layout != null) {
          AdwDesktopSettings.updateWindowButtonLayout(
            AdwWindowButtonLayout.parse(layout),
          );
        }
      } catch (_) {
        // Gracefully retain default button layout if channel is unavailable.
      }
    }

    if (defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows) {
      try {
        final Map<dynamic, dynamic>? a11y = await _channel
            .invokeMethod<Map<dynamic, dynamic>>('getAccessibilitySettings');
        if (a11y != null) {
          _updateAccessibilityFromMap(a11y);
        }
      } catch (_) {
        // Gracefully retain accessibility defaults if channel is unavailable.
      }
    }
  }

  static void _updateAccessibilityFromMap(Map<dynamic, dynamic> map) {
    final num? scaleNum = map['textScalingFactor'] as num?;
    final bool? overlay = map['overlayScrolling'] as bool?;
    final bool? shapes = map['showStatusShapes'] as bool?;
    AdwDesktopSettings.updateAccessibilitySettings(
      textScalingFactor: scaleNum?.toDouble(),
      overlayScrolling: overlay,
      showStatusShapes: shapes,
    );
  }

  static void _updateContrastFromMap(Map<dynamic, dynamic> map) {
    final num? levelNum = map['contrastLevel'] as num?;
    final bool? highText = map['highTextContrast'] as bool?;
    AdwDesktopSettings.updateContrastSettings(
      contrastLevel: levelNum?.toDouble(),
      highTextContrast: highText,
    );
  }

  static void _updateAnimationFromMap(Map<dynamic, dynamic> map) {
    final bool enabled = map['enableAnimations'] as bool? ?? true;
    final num? factorNum = map['durationFactor'] as num?;
    final double factor =
        (factorNum != null ? factorNum.toDouble() : 1.0).clamp(0.0, 10.0);
    final String desktop = map['desktop'] as String? ?? 'GNOME';

    AdwDesktopSettings.updateAnimationSettings(
      AdwAnimationSettings(
        enableAnimations: enabled,
        durationFactor: factor,
        desktop: desktop,
      ),
    );
  }
}

class _AndroidSettingsLifecycleObserver with WidgetsBindingObserver {
  final AdwNativeDesktopSettingsDelegate _delegate;

  _AndroidSettingsLifecycleObserver(this._delegate);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _delegate.refreshAnimationSettings();
    }
  }
}
