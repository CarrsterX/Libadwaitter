import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Menu item displayed in the desktop system tray context menu.
///
/// {@category Media & System Tray}
class AdwTrayMenuItem {
  /// Creates an interactive tray menu item with [id] and [label].
  const AdwTrayMenuItem({
    required this.id,
    required this.label,
    this.enabled = true,
  }) : isSeparator = false;

  /// Creates a horizontal menu separator item.
  const AdwTrayMenuItem.separator()
      : id = '',
        label = '',
        enabled = false,
        isSeparator = true;

  /// Unique identifier returned in [AdwTrayEvent.itemId] when clicked.
  final String id;

  /// Human-readable label shown in the tray context menu.
  final String label;

  /// Whether this menu item can be clicked. Defaults to `true`.
  final bool enabled;

  /// Whether this entry renders as a visual divider line.
  final bool isSeparator;

  /// Serializes this item to a platform-channel map.
  Map<String, dynamic> toMap() => {
        'id': id,
        'label': label,
        'enabled': enabled,
        'isSeparator': isSeparator,
      };
}

/// Event types emitted by [AdwSystemTray.events].
///
/// {@category Media & System Tray}
enum AdwTrayEventType {
  /// Primary click on the system tray icon.
  activate,

  /// A context menu item was clicked ([AdwTrayEvent.itemId] identifies it).
  menuItemClicked,

  /// The main window was hidden to background instead of closing.
  windowHiddenToTray,

  /// The main window was restored from background.
  windowRestored,
}

/// Event received from the native system tray bridge.
///
/// {@category Media & System Tray}
class AdwTrayEvent {
  /// Creates a system tray interaction event.
  const AdwTrayEvent({
    required this.type,
    this.itemId,
  });

  /// Kind of tray interaction or window visibility transition.
  final AdwTrayEventType type;

  /// Clicked [AdwTrayMenuItem.id] when [type] is [AdwTrayEventType.menuItemClicked].
  final String? itemId;
}

/// Desktop system tray & background-mode bridge (`libadwaitter/tray`).
///
/// On Linux, uses pure GLib `GDBus` (`org.kde.StatusNotifierItem` +
/// `com.canonical.dbusmenu`) with zero external library dependencies.
/// On Windows, uses native `Shell_NotifyIconW`, `CreatePopupMenu`, and
/// `WM_CLOSE` hide-to-tray interception. On unsupported platforms (such as
/// Android), [isAvailable] safely returns `false` and other calls are no-ops.
///
/// ```dart
/// if (await AdwSystemTray.isAvailable()) {
///   await AdwSystemTray.show(title: 'My App');
/// }
/// ```
///
/// {@category Media & System Tray}
class AdwSystemTray {
  AdwSystemTray._();

  /// Whether native system tray integration is supported on the current
  /// platform (Linux or Windows).
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows);

  static const MethodChannel _defaultChannel =
      MethodChannel('libadwaitter/tray');

  static MethodChannel _channel = _defaultChannel;
  static bool _handlerRegistered = false;
  static final StreamController<AdwTrayEvent> _eventController =
      StreamController<AdwTrayEvent>.broadcast();

  /// Broadcast stream of system tray interactions and background-mode transitions.
  static Stream<AdwTrayEvent> get events {
    _ensureHandlerRegistered();
    return _eventController.stream;
  }

  static void _ensureHandlerRegistered() {
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method != 'onTrayEvent') return;
    final args = call.arguments;
    if (args is! Map) return;
    final eventName = args['event'] as String?;
    final type = switch (eventName) {
      'activate' => AdwTrayEventType.activate,
      'menuItemClicked' => AdwTrayEventType.menuItemClicked,
      'windowHiddenToTray' => AdwTrayEventType.windowHiddenToTray,
      'windowRestored' => AdwTrayEventType.windowRestored,
      _ => null,
    };
    if (type == null) return;
    final itemId = args['itemId'] as String?;
    _eventController.add(
      AdwTrayEvent(
        type: type,
        itemId: (itemId != null && itemId.isNotEmpty) ? itemId : null,
      ),
    );
  }

  /// Returns `true` when running on Linux (with an active D-Bus
  /// StatusNotifier host such as GNOME AppIndicator, KDE Plasma, Waybar, or
  /// XFCE) or on Windows desktop.
  static Future<bool> isAvailable() async {
    if (!isSupported) return false;
    try {
      final result = await _channel.invokeMethod<bool>('isAvailable');
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Registers and displays the interactive system tray icon with optional
  /// context [menuItems].
  static Future<bool> show({
    required String title,
    String? tooltip,
    String? iconName,
    List<AdwTrayMenuItem> menuItems = const [],
  }) async {
    if (!isSupported) return false;
    _ensureHandlerRegistered();
    try {
      final result = await _channel.invokeMethod<bool>('show', {
        'title': title,
        if (tooltip != null) 'tooltip': tooltip,
        if (iconName != null) 'iconName': iconName,
        'menuItems': menuItems.map((m) => m.toMap()).toList(growable: false),
      });
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Updates the tray icon's context menu items live.
  static Future<void> updateMenu(List<AdwTrayMenuItem> menuItems) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('updateMenu', {
        'menuItems': menuItems.map((m) => m.toMap()).toList(growable: false),
      });
    } on MissingPluginException {
      // Runner does not register libadwaitter/tray.
    } on PlatformException {
      // Native tray bridge rejected menu update.
    }
  }

  /// When enabled, closing the main window hides it to the background instead
  /// of terminating the process.
  static Future<void> setHideOnClose(bool enabled) async {
    if (!isSupported) return;
    _ensureHandlerRegistered();
    try {
      await _channel.invokeMethod<void>('setHideOnClose', {
        'enabled': enabled,
      });
    } on MissingPluginException {
      // Runner does not register libadwaitter/tray.
    } on PlatformException {
      // Native tray bridge rejected hide-on-close state.
    }
  }

  /// Hides the main window to background (e.g. minimize to tray).
  static Future<void> hideWindow() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('hideWindow');
    } on MissingPluginException {
      // Runner does not register libadwaitter/tray.
    } on PlatformException {
      // Native tray bridge could not hide window.
    }
  }

  /// Restores and presents the main window from background.
  static Future<void> showWindow() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('showWindow');
    } on MissingPluginException {
      // Runner does not register libadwaitter/tray.
    } on PlatformException {
      // Native tray bridge could not restore window.
    }
  }

  /// Unregisters the system tray icon and disables hide-on-close.
  static Future<void> hide() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('hide');
    } on MissingPluginException {
      // Runner does not register libadwaitter/tray.
    } on PlatformException {
      // Native tray bridge already hidden.
    }
  }

  @visibleForTesting
  static void setChannelForTesting(MethodChannel channel) {
    if (_handlerRegistered) {
      _channel.setMethodCallHandler(null);
    }
    _channel = channel;
    _handlerRegistered = false;
  }

  @visibleForTesting
  static void resetChannelForTesting() {
    if (_handlerRegistered) {
      _channel.setMethodCallHandler(null);
    }
    _channel = _defaultChannel;
    _handlerRegistered = false;
  }
}
