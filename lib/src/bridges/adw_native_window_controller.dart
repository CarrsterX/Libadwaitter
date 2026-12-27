import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        ValueListenable,
        defaultTargetPlatform,
        kIsWeb,
        visibleForTesting;
import 'package:flutter/gestures.dart'
    show
        PointerPanZoomEndEvent,
        PointerPanZoomStartEvent,
        PointerPanZoomUpdateEvent;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Native [AdwWindowController] implementation delegating to the desktop
/// platform channel (`libadwaitter/window`).
///
/// Registered automatically by `LibadwaitterDartPlugin.registerWith()` via
/// [AdwWindowController.defaultFactory].
///
/// {@category Layout}
class AdwNativeWindowController implements AdwWindowController {
  static const MethodChannel _channel = MethodChannel('libadwaitter/window');
  static final Map<int, List<AdwNativeWindowController>> _controllersByViewId =
      <int, List<AdwNativeWindowController>>{};
  static bool _handlerRegistered = false;

  final int viewId;
  final VoidCallback? onCloseOverride;
  final ValueNotifier<bool> _maximizedNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _fullscreenNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _tiledNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _hiddenNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _activeNotifier = ValueNotifier<bool>(true);
  bool _hasReceivedActiveEvent = false;
  bool _disposed = false;
  final ValueNotifier<bool> _maximizeButtonHoveredNotifier =
      ValueNotifier<bool>(false);
  final ValueNotifier<bool> _maximizeButtonPressedNotifier =
      ValueNotifier<bool>(false);
  Rect? _lastMaximizeButtonRect;
  Object? _maximizeButtonOwner;
  late final Listenable _stateListenable = Listenable.merge([
    _maximizedNotifier,
    _fullscreenNotifier,
    _tiledNotifier,
    _hiddenNotifier,
  ]);

  /// Default factory callback suitable for [AdwWindowController.defaultFactory].
  static AdwWindowController? createDefault({
    int viewId = 0,
    VoidCallback? onCloseOverride,
  }) {
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.linux ||
            defaultTargetPlatform == TargetPlatform.windows)) {
      return AdwNativeWindowController(
        viewId: viewId,
        onCloseOverride: onCloseOverride,
      );
    }
    return null;
  }

  /// Resets static channel handler state for unit and widget tests.
  @visibleForTesting
  static void resetForTesting() {
    if (_handlerRegistered) {
      _handlerRegistered = false;
      _channel.setMethodCallHandler(null);
    }
    _controllersByViewId.clear();
  }

  AdwNativeWindowController({
    this.viewId = 0,
    this.onCloseOverride,
  }) {
    (_controllersByViewId[viewId] ??= <AdwNativeWindowController>[]).add(this);
    _ensureChannelHandler();
    _init();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final list = _controllersByViewId[viewId];
    if (list != null) {
      list.remove(this);
      if (list.isEmpty) {
        _controllersByViewId.remove(viewId);
      }
    }
    _maximizedNotifier.dispose();
    _fullscreenNotifier.dispose();
    _tiledNotifier.dispose();
    _hiddenNotifier.dispose();
    _activeNotifier.dispose();
    _maximizeButtonHoveredNotifier.dispose();
    _maximizeButtonPressedNotifier.dispose();
  }

  static Future<void> attachSubWindow({
    required int windowHandle,
    required int viewHandle,
    required int viewId,
    int? parentViewId,
    String initialPosition = 'centerOnParent',
    Offset? position,
  }) async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod('attachSubWindow', <String, Object>{
        'windowHandle': windowHandle,
        'viewHandle': viewHandle,
        'viewId': viewId,
        if (parentViewId != null) 'parentViewId': parentViewId,
        'initialPosition': initialPosition,
        if (position != null) 'positionX': position.dx,
        if (position != null) 'positionY': position.dy,
      });
    } catch (_) {}
  }

  static Future<({int windowHandle, int viewHandle, int viewId})?>
      getWindowHandles({int viewId = 0}) async {
    if (kIsWeb) return null;
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'getWindowHandles',
        <String, Object>{'viewId': viewId},
      );
      if (result == null) return null;
      final windowHandle = result['windowHandle'] as int?;
      final viewHandle = result['viewHandle'] as int?;
      final resolvedViewId = (result['viewId'] as int?) ?? viewId;
      if (windowHandle == null ||
          viewHandle == null ||
          windowHandle == 0 ||
          viewHandle == 0) {
        return null;
      }
      return (
        windowHandle: windowHandle,
        viewHandle: viewHandle,
        viewId: resolvedViewId,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> attachPopupWindow({
    required int windowHandle,
    bool acceptFocus = true,
  }) async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod('attachPopupWindow', <String, Object>{
        'windowHandle': windowHandle,
        'acceptFocus': acceptFocus,
      });
    } catch (_) {}
  }

  /// Returns the `(x, y)` origin of the `FlView` inside its host `GtkWindow`
  /// (i.e. the GTK3 CSD decoration/shadow margin on floating Linux windows,
  /// or `Offset.zero` when maximized/tiled or on other platforms).
  static Future<Offset> getViewOrigin({int? viewId}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.linux) {
      return Offset.zero;
    }
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getViewOrigin',
        viewId != null ? <String, Object>{'viewId': viewId} : null,
      );
      if (result == null) return Offset.zero;
      final x = (result['x'] as num?)?.toDouble() ?? 0.0;
      final y = (result['y'] as num?)?.toDouble() ?? 0.0;
      return Offset(x, y);
    } catch (_) {
      return Offset.zero;
    }
  }

  static void _forEachController(
    int viewId,
    void Function(AdwNativeWindowController controller) action,
  ) {
    final list = _controllersByViewId[viewId];
    if (list == null || list.isEmpty) return;
    for (final target in List<AdwNativeWindowController>.of(list)) {
      if (!target._disposed) {
        action(target);
      }
    }
  }

  static void _ensureChannelHandler() {
    if (kIsWeb || _handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onWindowActiveChanged') {
        final args = call.arguments;
        if (args is bool) {
          _forEachController(0, (target) {
            target._hasReceivedActiveEvent = true;
            target._activeNotifier.value = args;
          });
        } else if (args is Map) {
          final targetId = (args['viewId'] as int?) ?? 0;
          final active = args['isActive'] as bool?;
          if (active != null) {
            _forEachController(targetId, (target) {
              target._hasReceivedActiveEvent = true;
              target._activeNotifier.value = active;
            });
          }
        }
      } else if (call.method == 'onWindowStateChanged') {
        final Map? map = call.arguments as Map?;
        if (map != null) {
          final targetId = (map['viewId'] as int?) ?? 0;
          final isMax = map['isMaximized'] as bool?;
          final isFull = map['isFullscreen'] as bool?;
          final isTiled = map['isTiled'] as bool?;
          final isHidden = map['isHidden'] as bool?;
          _forEachController(targetId, (target) {
            if (isMax != null) target._maximizedNotifier.value = isMax;
            if (isFull != null) target._fullscreenNotifier.value = isFull;
            if (isTiled != null) target._tiledNotifier.value = isTiled;
            if (isHidden != null) target._hiddenNotifier.value = isHidden;
          });
        }
      } else if (call.method == 'onMaximizeButtonStateChanged') {
        final Map? map = call.arguments as Map?;
        if (map != null) {
          final targetId = (map['viewId'] as int?) ?? 0;
          final isHovered = map['isHovered'] as bool?;
          final isPressed = map['isPressed'] as bool?;
          _forEachController(targetId, (target) {
            if (isHovered != null) {
              target._maximizeButtonHoveredNotifier.value = isHovered;
            }
            if (isPressed != null) {
              target._maximizeButtonPressedNotifier.value = isPressed;
            }
          });
        }
      } else if (call.method == 'onTouchpadPinch') {
        final Map? map = call.arguments as Map?;
        if (map != null) {
          final viewId = (map['viewId'] as int?) ?? 0;
          final phase = map['phase'] as String?;
          final scale = (map['scale'] as num?)?.toDouble() ?? 1.0;
          final x = (map['x'] as num?)?.toDouble() ?? 0.0;
          final y = (map['y'] as num?)?.toDouble() ?? 0.0;
          final pointerId = 0x41445700 + viewId;
          final pos = Offset(x, y);
          if (phase == 'start') {
            WidgetsBinding.instance.handlePointerEvent(
              PointerPanZoomStartEvent(
                viewId: viewId,
                pointer: pointerId,
                position: pos,
              ),
            );
          } else if (phase == 'update') {
            WidgetsBinding.instance.handlePointerEvent(
              PointerPanZoomUpdateEvent(
                viewId: viewId,
                pointer: pointerId,
                position: pos,
                scale: scale,
              ),
            );
          } else if (phase == 'end') {
            WidgetsBinding.instance.handlePointerEvent(
              PointerPanZoomEndEvent(
                viewId: viewId,
                pointer: pointerId,
                position: pos,
              ),
            );
          }
        }
      }
    });
  }

  void _init() async {
    if (kIsWeb || _disposed) return;
    final args = <String, Object>{'viewId': viewId};
    try {
      final bool? isMax =
          await _channel.invokeMethod<bool>('isMaximized', args);
      if (_disposed) return;
      if (isMax != null) {
        _maximizedNotifier.value = isMax;
      }
      final bool? isFull =
          await _channel.invokeMethod<bool>('isFullscreen', args);
      if (_disposed) return;
      if (isFull != null) {
        _fullscreenNotifier.value = isFull;
      }
      final bool? tiled = await _channel.invokeMethod<bool>('isTiled', args);
      if (_disposed) return;
      if (tiled != null) {
        _tiledNotifier.value = tiled;
      }
      final bool? active = await _channel.invokeMethod<bool>('isActive', args);
      if (_disposed) return;
      if (active != null && !_hasReceivedActiveEvent) {
        _activeNotifier.value = active;
      }
    } catch (_) {}
  }

  @override
  bool get isMaximized => _maximizedNotifier.value;

  @override
  bool get isFullscreen => _fullscreenNotifier.value;

  @override
  bool get isTiled => _tiledNotifier.value;

  @override
  bool get isHidden => _hiddenNotifier.value;

  @override
  bool get isActive => _activeNotifier.value;

  @override
  ValueListenable<bool> get activeListenable => _activeNotifier;

  @override
  Listenable get windowStateListenable => _stateListenable;

  @override
  ValueListenable<bool> get maximizeButtonHoveredListenable =>
      _maximizeButtonHoveredNotifier;

  @override
  ValueListenable<bool> get maximizeButtonPressedListenable =>
      _maximizeButtonPressedNotifier;

  @override
  void setMaximizeButtonRect(Rect? physicalRect, {Object? owner}) {
    if (kIsWeb ||
        _disposed ||
        defaultTargetPlatform != TargetPlatform.windows) {
      return;
    }
    final Rect? normalized = (physicalRect == null || physicalRect.isEmpty)
        ? null
        : Rect.fromLTRB(
            physicalRect.left.roundToDouble(),
            physicalRect.top.roundToDouble(),
            physicalRect.right.roundToDouble(),
            physicalRect.bottom.roundToDouble(),
          );
    if (normalized == null) {
      if (owner != null &&
          _maximizeButtonOwner != null &&
          !identical(owner, _maximizeButtonOwner)) {
        return;
      }
      _maximizeButtonOwner = null;
      if (_lastMaximizeButtonRect == null) return;
      _lastMaximizeButtonRect = null;
      _channel.invokeMethod(
        'setMaximizeButtonRect',
        <String, Object>{'viewId': viewId, 'clear': true},
      ).catchError((_) {});
      return;
    }
    _maximizeButtonOwner = owner;
    if (normalized == _lastMaximizeButtonRect) return;
    _lastMaximizeButtonRect = normalized;
    _channel.invokeMethod(
      'setMaximizeButtonRect',
      <String, Object>{
        'viewId': viewId,
        'left': normalized.left,
        'top': normalized.top,
        'right': normalized.right,
        'bottom': normalized.bottom,
      },
    ).catchError((_) {});
  }

  @override
  void close() {
    if (onCloseOverride != null) {
      onCloseOverride!();
      return;
    }
    if (kIsWeb || _disposed) return;
    _channel.invokeMethod(
        'close', <String, Object>{'viewId': viewId}).catchError((_) {});
  }

  @override
  void minimize() {
    if (kIsWeb || _disposed) return;
    _channel.invokeMethod(
        'minimize', <String, Object>{'viewId': viewId}).catchError((_) {});
  }

  @override
  void maximize() {
    if (kIsWeb || _disposed) return;
    _maximizedNotifier.value = !_maximizedNotifier.value;
    _channel.invokeMethod(
        'maximize', <String, Object>{'viewId': viewId}).catchError((_) {});
  }

  @override
  void toggleFullscreen() {
    setFullscreen(!_fullscreenNotifier.value);
  }

  @override
  void setFullscreen(bool fullscreen) {
    if (kIsWeb || _disposed) return;
    _fullscreenNotifier.value = fullscreen;
    _channel.invokeMethod(
      'setFullscreen',
      <String, Object>{'viewId': viewId, 'fullscreen': fullscreen},
    ).catchError((_) {});
  }

  int? _lastShadowMargin;

  @override
  void setShadowMargin(int margin) {
    if (kIsWeb || _disposed || defaultTargetPlatform != TargetPlatform.linux) {
      return;
    }
    if (_lastShadowMargin == margin) return;
    _lastShadowMargin = margin;
    _channel.invokeMethod(
      'setShadowMargin',
      <String, Object>{'viewId': viewId, 'margin': margin},
    ).catchError((_) {});
  }

  @override
  void startDragging() {
    if (kIsWeb || _disposed) return;
    _channel.invokeMethod(
        'startDragging', <String, Object>{'viewId': viewId}).catchError((_) {});
  }

  @override
  void beginResizeDrag(AdwWindowEdge edge) {
    if (kIsWeb || _disposed) return;
    _channel.invokeMethod('beginResizeDrag', <String, Object>{
      'edge': edge.name,
      'viewId': viewId,
    }).catchError((_) {});
  }
}
