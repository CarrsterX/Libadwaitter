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
  static final Map<
          int,
          ({
            VoidCallback onCloseRequested,
            VoidCallback onDestroyed,
          })> _subWindowCallbacks =
      <int, ({VoidCallback onCloseRequested, VoidCallback onDestroyed})>{};
  static final Map<
      int,
      ({
        VoidCallback onDestroyed,
        void Function(
          double offsetX,
          double offsetY,
          double parentOriginX,
          double parentOriginY,
        ) onPlacementChanged,
      })> _popupCallbacks = <int,
      ({
    VoidCallback onDestroyed,
    void Function(
      double offsetX,
      double offsetY,
      double parentOriginX,
      double parentOriginY,
    ) onPlacementChanged,
  })>{};
  static bool _handlerRegistered = false;

  final int viewId;
  int _activeViewId;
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
    _subWindowCallbacks.clear();
    _popupCallbacks.clear();
  }

  AdwNativeWindowController({
    this.viewId = 0,
    this.onCloseOverride,
  }) : _activeViewId = viewId {
    (_controllersByViewId[_activeViewId] ??= <AdwNativeWindowController>[])
        .add(this);
    _ensureChannelHandler();
    _init();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final list = _controllersByViewId[_activeViewId];
    if (list != null) {
      list.remove(this);
      if (list.isEmpty) {
        _controllersByViewId.remove(_activeViewId);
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

  /// Checks whether the Windows host runner supplied a
  /// `FlutterDesktopEngineRef` for native secondary window creation.
  static Future<bool> hasWindowsEngine() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('hasWindowsEngine') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Creates a native secondary desktop window strictly identified by its
  /// returned Flutter `viewId` (never exposing raw native pointers to Dart).
  static Future<int?> createSubWindow({
    required Size size,
    BoxConstraints? constraints,
    required String title,
    int? parentViewId,
    String initialPosition = 'centerOnParent',
    Offset? position,
  }) async {
    if (kIsWeb) return null;
    _ensureChannelHandler();
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'createSubWindow',
        <String, Object>{
          'width': size.width,
          'height': size.height,
          'title': title,
          if (parentViewId != null) 'parentViewId': parentViewId,
          'initialPosition': initialPosition,
          if (position != null) 'positionX': position.dx,
          if (position != null) 'positionY': position.dy,
          if (constraints != null && constraints.minWidth > 0)
            'minWidth': constraints.minWidth,
          if (constraints != null && constraints.minHeight > 0)
            'minHeight': constraints.minHeight,
          if (constraints != null && constraints.maxWidth.isFinite)
            'maxWidth': constraints.maxWidth,
          if (constraints != null && constraints.maxHeight.isFinite)
            'maxHeight': constraints.maxHeight,
        },
      );
      final viewId = result?['viewId'];
      if (viewId is int && viewId > 0) {
        return viewId;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static void registerSubWindowCallbacks({
    required int viewId,
    required VoidCallback onCloseRequested,
    required VoidCallback onDestroyed,
  }) {
    _ensureChannelHandler();
    _subWindowCallbacks[viewId] = (
      onCloseRequested: onCloseRequested,
      onDestroyed: onDestroyed,
    );
  }

  static void unregisterSubWindowCallbacks(int viewId) {
    _subWindowCallbacks.remove(viewId);
  }

  static Future<void> destroySubWindow(int viewId) async {
    if (kIsWeb || viewId <= 0) return;
    _subWindowCallbacks.remove(viewId);
    try {
      await _channel.invokeMethod(
        'destroySubWindow',
        <String, Object>{'viewId': viewId},
      );
    } catch (_) {}
  }

  static Future<void> setSubWindowTitle(int viewId, String title) async {
    if (kIsWeb || viewId <= 0) return;
    try {
      await _channel.invokeMethod(
        'setSubWindowTitle',
        <String, Object>{'viewId': viewId, 'title': title},
      );
    } catch (_) {}
  }

  static Future<void> activateSubWindow(int viewId) async {
    if (kIsWeb || viewId <= 0) return;
    try {
      await _channel.invokeMethod(
        'activateSubWindow',
        <String, Object>{'viewId': viewId},
      );
    } catch (_) {}
  }

  /// Creates a native floating popup window on desktop:
  /// * Linux: `GTK_WINDOW_POPUP` + `fl_view_new_sized_to_content` +
  ///   `gdk_window_move_to_rect`.
  /// * Windows: `WS_POPUP` + `FlutterDesktopEngineCreateViewController`.
  static Future<int?> createPopupWindow({
    required int parentViewId,
    required Rect anchorRect,
    required String parentAnchor,
    required String childAnchor,
    required Offset offset,
    required BoxConstraints constraints,
    bool acceptFocus = true,
  }) async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.linux &&
            defaultTargetPlatform != TargetPlatform.windows)) {
      return null;
    }
    _ensureChannelHandler();
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'createPopupWindow',
        <String, Object>{
          'parentViewId': parentViewId,
          'anchorLeft': anchorRect.left,
          'anchorTop': anchorRect.top,
          'anchorWidth': anchorRect.width,
          'anchorHeight': anchorRect.height,
          'parentAnchor': parentAnchor,
          'childAnchor': childAnchor,
          'offsetX': offset.dx,
          'offsetY': offset.dy,
          if (constraints.minWidth > 0) 'minWidth': constraints.minWidth,
          if (constraints.minHeight > 0) 'minHeight': constraints.minHeight,
          if (constraints.maxWidth.isFinite) 'maxWidth': constraints.maxWidth,
          if (constraints.maxHeight.isFinite)
            'maxHeight': constraints.maxHeight,
          'acceptFocus': acceptFocus,
        },
      );
      final viewId = result?['viewId'];
      if (viewId is int && viewId > 0) {
        return viewId;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static void registerPopupCallbacks({
    required int viewId,
    required VoidCallback onDestroyed,
    required void Function(
      double offsetX,
      double offsetY,
      double parentOriginX,
      double parentOriginY,
    ) onPlacementChanged,
  }) {
    _ensureChannelHandler();
    _popupCallbacks[viewId] = (
      onDestroyed: onDestroyed,
      onPlacementChanged: onPlacementChanged,
    );
  }

  static void unregisterPopupCallbacks(int viewId) {
    _popupCallbacks.remove(viewId);
  }

  static Future<void> destroyPopupWindow(int viewId) async {
    if (kIsWeb || viewId <= 0) return;
    _popupCallbacks.remove(viewId);
    try {
      await _channel.invokeMethod(
        'destroyPopupWindow',
        <String, Object>{'viewId': viewId},
      );
    } catch (_) {}
  }

  static void rebindControllerViewId(
    AdwNativeWindowController controller,
    int newViewId,
  ) {
    if (controller._disposed || controller._activeViewId == newViewId) return;
    final oldList = _controllersByViewId[controller._activeViewId];
    if (oldList != null) {
      oldList.remove(controller);
      if (oldList.isEmpty) {
        _controllersByViewId.remove(controller._activeViewId);
      }
    }
    controller._activeViewId = newViewId;
    (_controllersByViewId[newViewId] ??= <AdwNativeWindowController>[])
        .add(controller);
    controller._init();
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
      } else if (call.method == 'onSubWindowCloseRequested') {
        final Map? map = call.arguments as Map?;
        final targetId = map?['viewId'] as int?;
        if (targetId != null) {
          _subWindowCallbacks[targetId]?.onCloseRequested();
        }
      } else if (call.method == 'onSubWindowDestroyed') {
        final Map? map = call.arguments as Map?;
        final targetId = map?['viewId'] as int?;
        if (targetId != null) {
          final cb = _subWindowCallbacks.remove(targetId);
          cb?.onDestroyed();
        }
      } else if (call.method == 'onPopupDestroyed') {
        final Map? map = call.arguments as Map?;
        final targetId = map?['viewId'] as int?;
        if (targetId != null) {
          final cb = _popupCallbacks.remove(targetId);
          cb?.onDestroyed();
        }
      } else if (call.method == 'onPopupPlacementChanged') {
        final Map? map = call.arguments as Map?;
        final targetId = map?['viewId'] as int?;
        if (targetId != null) {
          final cb = _popupCallbacks[targetId];
          if (cb != null) {
            cb.onPlacementChanged(
              (map?['offsetX'] as num?)?.toDouble() ?? 0.0,
              (map?['offsetY'] as num?)?.toDouble() ?? 0.0,
              (map?['parentOriginX'] as num?)?.toDouble() ?? 0.0,
              (map?['parentOriginY'] as num?)?.toDouble() ?? 0.0,
            );
          }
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
    if (kIsWeb || _disposed || _activeViewId < 0) return;
    final args = <String, Object>{'viewId': _activeViewId};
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
        <String, Object>{'viewId': _activeViewId, 'clear': true},
      ).catchError((_) {});
      return;
    }
    _maximizeButtonOwner = owner;
    if (normalized == _lastMaximizeButtonRect) return;
    _lastMaximizeButtonRect = normalized;
    _channel.invokeMethod(
      'setMaximizeButtonRect',
      <String, Object>{
        'viewId': _activeViewId,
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
    if (kIsWeb || _disposed || _activeViewId < 0) return;
    _channel.invokeMethod(
        'close', <String, Object>{'viewId': _activeViewId}).catchError((_) {});
  }

  @override
  void minimize() {
    if (kIsWeb || _disposed || _activeViewId < 0) return;
    _channel.invokeMethod('minimize',
        <String, Object>{'viewId': _activeViewId}).catchError((_) {});
  }

  @override
  void maximize() {
    if (kIsWeb || _disposed || _activeViewId < 0) return;
    _maximizedNotifier.value = !_maximizedNotifier.value;
    _channel.invokeMethod('maximize',
        <String, Object>{'viewId': _activeViewId}).catchError((_) {});
  }

  @override
  void toggleFullscreen() {
    setFullscreen(!_fullscreenNotifier.value);
  }

  @override
  void setFullscreen(bool fullscreen) {
    if (kIsWeb || _disposed || _activeViewId < 0) return;
    _fullscreenNotifier.value = fullscreen;
    _channel.invokeMethod(
      'setFullscreen',
      <String, Object>{'viewId': _activeViewId, 'fullscreen': fullscreen},
    ).catchError((_) {});
  }

  int? _lastShadowMargin;

  @override
  void setShadowMargin(int margin) {
    if (kIsWeb ||
        _disposed ||
        _activeViewId < 0 ||
        defaultTargetPlatform != TargetPlatform.linux) {
      return;
    }
    if (_lastShadowMargin == margin) return;
    _lastShadowMargin = margin;
    _channel.invokeMethod(
      'setShadowMargin',
      <String, Object>{'viewId': _activeViewId, 'margin': margin},
    ).catchError((_) {});
  }

  @override
  void startDragging() {
    if (kIsWeb || _disposed || _activeViewId < 0) return;
    _channel.invokeMethod('startDragging',
        <String, Object>{'viewId': _activeViewId}).catchError((_) {});
  }

  @override
  void beginResizeDrag(AdwWindowEdge edge) {
    if (kIsWeb || _disposed || _activeViewId < 0) return;
    _channel.invokeMethod('beginResizeDrag', <String, Object>{
      'edge': edge.name,
      'viewId': _activeViewId,
    }).catchError((_) {});
  }
}
