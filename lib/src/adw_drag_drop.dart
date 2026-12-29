import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/rendering.dart' show HitTestResult;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'web/adw_dnd_web_stub.dart'
    if (dart.library.js_interop) 'web/adw_dnd_web.dart' as web_dnd;

/// Lifecycle phase of an external drag-and-drop operation targeting the window.
///
/// {@category Drag & Drop}
enum AdwDropEventType {
  /// External drag entered the window bounds.
  enter,

  /// External drag moved within the window bounds.
  update,

  /// External drag left the window bounds without dropping.
  leave,

  /// External drag payload was dropped onto the window.
  drop,
}

/// Payload emitted on [AdwDragAndDrop.events] when files or text are dragged
/// from another application into the window (Linux GTK3, Windows OLE, Android,
/// and Web).
///
/// {@category Drag & Drop}
class AdwDropEvent {
  /// Creates an external drag-and-drop event payload.
  const AdwDropEvent({
    required this.type,
    this.position = Offset.zero,
    this.files = const [],
    this.text,
  });

  /// Lifecycle phase of this drag event.
  final AdwDropEventType type;

  /// Pointer position in logical window coordinates.
  final Offset position;

  /// Local file paths dropped into the window.
  final List<String> files;

  /// Plain text or URL dropped into the window, if any.
  final String? text;
}

/// Cross-platform external Drag & Drop bridge (`libadwaitter/dnd`).
///
/// * **Linux:** Receives external files (`text/uri-list`) and text (`text/plain`)
///   dragged from file managers or browsers via GTK3 `drag-data-received`.
/// * **Windows:** Receives and exports external files (`CF_HDROP`) and text
///   (`CF_UNICODETEXT` / `CF_TEXT`) via native OLE Drag & Drop.
/// * **Android:** Receives files and text dragged in split-screen / desktop
///   mode via `View.OnDragListener` and `requestDragAndDropPermissions`.
/// * **Web:** Bridges HTML5 Drag & Drop events.
///
/// {@category Drag & Drop}
/// Payload returned by [AdwDragAndDrop.getClipboardFiles].
///
/// {@category Drag & Drop}
class AdwClipboardFiles {
  /// Local file or directory paths currently on the system clipboard.
  final List<String> files;

  /// Whether the clipboard operation is a cut (move) rather than copy.
  final bool isCut;

  /// Creates a file clipboard payload.
  const AdwClipboardFiles({
    this.files = const <String>[],
    this.isCut = false,
  });

  /// Whether the clipboard currently contains at least one file path.
  bool get isNotEmpty => files.isNotEmpty;
}

class AdwDragAndDrop {
  AdwDragAndDrop._();

  /// Whether external drag-and-drop into the window is supported on the current
  /// platform (Linux, Windows, Android, or Web).
  static bool get isSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.linux ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.android;

  /// Whether dragging files out to other desktop or mobile apps is supported
  /// (Linux, Windows, or Android).
  static bool get supportsExternalDragOut =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.android);

  static const MethodChannel _defaultChannel =
      MethodChannel('libadwaitter/dnd');

  static MethodChannel _channel = _defaultChannel;
  static bool _handlerRegistered = false;
  static final StreamController<AdwDropEvent> _eventController =
      StreamController<AdwDropEvent>.broadcast();

  /// Broadcast stream of external drag-and-drop events targeting the window.
  static Stream<AdwDropEvent> get events {
    _ensureHandlerRegistered();
    return _eventController.stream;
  }

  static void _ensureHandlerRegistered() {
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    if (kIsWeb) {
      web_dnd.webDndRegister(({
        required String type,
        required double x,
        required double y,
        List<String> files = const [],
        String? text,
      }) {
        final eventType = switch (type) {
          'enter' => AdwDropEventType.enter,
          'update' => AdwDropEventType.update,
          'leave' => AdwDropEventType.leave,
          'drop' => AdwDropEventType.drop,
          _ => null,
        };
        if (eventType == null) return;
        _eventController.add(
          AdwDropEvent(
            type: eventType,
            position: Offset(x, y),
            files: files,
            text: text,
          ),
        );
      });
      return;
    }
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method != 'onDropEvent') return;
    final args = call.arguments;
    if (args is! Map) return;

    final typeName = args['type'] as String?;
    final type = switch (typeName) {
      'enter' => AdwDropEventType.enter,
      'update' => AdwDropEventType.update,
      'leave' => AdwDropEventType.leave,
      'drop' => AdwDropEventType.drop,
      _ => null,
    };
    if (type == null) return;

    final x = (args['x'] as num?)?.toDouble() ?? 0.0;
    final y = (args['y'] as num?)?.toDouble() ?? 0.0;
    final rawFiles = args['files'];
    final files = rawFiles is List
        ? rawFiles.whereType<String>().toList(growable: false)
        : const <String>[];
    final rawText = args['text'] as String?;
    final text = (rawText != null && rawText.isNotEmpty) ? rawText : null;

    _eventController.add(
      AdwDropEvent(
        type: type,
        position: Offset(x, y),
        files: files,
        text: text,
      ),
    );
  }

  /// Starts an outgoing native Drag & Drop session carrying local [files]
  /// and/or plain [text] to external applications (Linux GTK3, Windows OLE,
  /// and Android 7+).
  ///
  /// Returns `true` if the host OS accepted and initiated the drag session.
  static Future<bool> startDrag({
    List<String> files = const <String>[],
    String? text,
    Offset position = Offset.zero,
  }) async {
    if (kIsWeb) return false;
    if (files.isEmpty && (text == null || text.isEmpty)) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'startDrag',
        <String, Object?>{
          if (files.isNotEmpty) 'files': files,
          if (text != null && text.isNotEmpty) 'text': text,
          'x': position.dx,
          'y': position.dy,
        },
      );
      final started = result ?? false;
      if (started &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        HapticFeedback.mediumImpact();
      }
      return started;
    } catch (_) {
      return false;
    }
  }

  static List<String> _fallbackClipboardFiles = const <String>[];
  static bool _fallbackClipboardIsCut = false;

  /// Places [files] onto the native OS file clipboard (`x-special/gnome-copied-files`
  /// on Linux, `CF_HDROP` + `Preferred DropEffect` on Windows, `ClipboardManager`
  /// on Android) with an in-memory fallback on Web/virtual backends.
  static Future<bool> setClipboardFiles(
    List<String> files, {
    bool isCut = false,
  }) async {
    if (files.isEmpty) return false;
    _fallbackClipboardFiles = List<String>.unmodifiable(files);
    _fallbackClipboardIsCut = isCut;
    if (kIsWeb) return true;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'setClipboardFiles',
        <String, Object>{
          'files': files,
          'isCut': isCut,
        },
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Reads file paths and cut/copy intent from the native OS file clipboard,
  /// falling back to the in-app clipboard when unavailable.
  static Future<AdwClipboardFiles> getClipboardFiles() async {
    if (!kIsWeb) {
      try {
        final raw = await _channel.invokeMapMethod<String, dynamic>(
          'getClipboardFiles',
        );
        if (raw != null) {
          final rawFiles = raw['files'];
          final files = rawFiles is List
              ? rawFiles.whereType<String>().where((s) => s.isNotEmpty).toList()
              : const <String>[];
          if (files.isNotEmpty) {
            return AdwClipboardFiles(
              files: files,
              isCut: raw['isCut'] == true,
            );
          }
        }
      } catch (_) {}
    }
    return AdwClipboardFiles(
      files: _fallbackClipboardFiles,
      isCut: _fallbackClipboardIsCut,
    );
  }

  /// Clears the in-app fallback file clipboard (e.g. after completing a cut).
  static void clearFallbackClipboard() {
    _fallbackClipboardFiles = const <String>[];
    _fallbackClipboardIsCut = false;
  }

  @visibleForTesting
  static void setChannelForTesting(MethodChannel channel) {
    if (_handlerRegistered && !kIsWeb) {
      _channel.setMethodCallHandler(null);
    }
    _channel = channel;
    _handlerRegistered = false;
  }

  @visibleForTesting
  static void resetChannelForTesting() {
    if (_handlerRegistered && !kIsWeb) {
      _channel.setMethodCallHandler(null);
    }
    _channel = _defaultChannel;
    _handlerRegistered = false;
  }
}

/// Declarative drop zone widget that reacts to external files or text dragged
/// from other applications via [AdwDragAndDrop].
///
/// ```dart
/// AdwDropTarget(
///   onDrop: (files, text) {},
///   child: const AdwCard(child: Text('Drop files here')),
/// )
/// ```
///
/// {@category Drag & Drop}
class AdwDropTarget extends StatefulWidget {
  /// Creates a declarative external drop target wrapping [child].
  const AdwDropTarget({
    super.key,
    required this.child,
    this.onDrop,
    this.onDropAt,
    this.onDragMove,
    this.onDragStateChanged,
    this.builder,
  });

  /// Target widget subtree that accepts dropped payloads.
  final Widget child;

  /// Invoked when files and/or text are dropped inside this widget's bounds.
  final void Function(List<String> files, String? text)? onDrop;

  /// Invoked when files and/or text are dropped inside this widget's bounds,
  /// including the global drop position.
  final void Function(List<String> files, String? text, Offset position)?
      onDropAt;

  /// Invoked when an external drag moves inside this widget's bounds.
  final ValueChanged<Offset>? onDragMove;

  /// Invoked when an external drag enters or leaves this widget's bounds.
  final ValueChanged<bool>? onDragStateChanged;

  /// Optional wrapper builder receiving the current `isDraggingOver` state.
  final Widget Function(
    BuildContext context,
    bool isDraggingOver,
    Widget child,
  )? builder;

  @override
  State<AdwDropTarget> createState() => _AdwDropTargetState();
}

class _AdwDropTargetState extends State<AdwDropTarget> {
  final GlobalKey _key = GlobalKey();
  StreamSubscription<AdwDropEvent>? _sub;
  bool _isDraggingOver = false;
  bool _routeIsCurrent = true;
  bool _tickerEnabled = true;

  @override
  void initState() {
    super.initState();
    _sub = AdwDragAndDrop.events.listen(_handleEvent);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeIsCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    if ((!_routeIsCurrent || !_tickerEnabled) && _isDraggingOver) {
      _isDraggingOver = false;
      final cb = widget.onDragStateChanged;
      if (cb != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) cb(false);
        });
      }
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  bool _isActivelyVisible() {
    if (!mounted || !_routeIsCurrent || !_tickerEnabled) return false;
    bool hiddenByOffstage = false;
    context.visitAncestorElements((element) {
      final w = element.widget;
      if (w is Offstage && w.offstage) {
        hiddenByOffstage = true;
        return false;
      }
      return true;
    });
    if (hiddenByOffstage) return false;
    final renderObject = _key.currentContext?.findRenderObject();
    return renderObject is RenderBox &&
        renderObject.attached &&
        renderObject.hasSize;
  }

  bool _containsGlobalPoint(Offset globalPos) {
    final renderObject = _key.currentContext?.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return false;
    }
    final local = renderObject.globalToLocal(globalPos);
    if (!(Offset.zero & renderObject.size).contains(local)) {
      return false;
    }
    final view = View.maybeOf(context);
    if (view == null) return true;
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, globalPos, view.viewId);
    for (final entry in result.path) {
      if (identical(entry.target, renderObject)) {
        return true;
      }
    }
    return false;
  }

  void _setDraggingOver(bool value) {
    if (_isDraggingOver == value) return;
    setState(() => _isDraggingOver = value);
    widget.onDragStateChanged?.call(value);
  }

  void _handleEvent(AdwDropEvent event) {
    if (!_isActivelyVisible()) {
      if (mounted && _isDraggingOver) {
        _setDraggingOver(false);
      }
      return;
    }
    switch (event.type) {
      case AdwDropEventType.enter:
      case AdwDropEventType.update:
        final inside = _containsGlobalPoint(event.position);
        _setDraggingOver(inside);
        if (inside) {
          widget.onDragMove?.call(event.position);
        }
      case AdwDropEventType.leave:
        _setDraggingOver(false);
      case AdwDropEventType.drop:
        final inside = _containsGlobalPoint(event.position) ||
            (event.position == Offset.zero && _isDraggingOver);
        if (inside && (event.files.isNotEmpty || event.text != null)) {
          widget.onDrop?.call(event.files, event.text);
          widget.onDropAt?.call(event.files, event.text, event.position);
        }
        _setDraggingOver(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.builder != null
        ? widget.builder!(context, _isDraggingOver, widget.child)
        : widget.child;
    return MetaData(
      key: _key,
      behavior: HitTestBehavior.translucent,
      metaData: this,
      child: content,
    );
  }
}

/// Declarative drag source widget that starts an outgoing native Drag & Drop
/// session via [AdwDragAndDrop.startDrag] when the user drags [child].
///
/// ```dart
/// AdwDragSource(
///   text: 'Hello from Libadwaitter',
///   child: const AdwCard(child: Text('Drag me to another app')),
/// )
/// ```
///
/// {@category Drag & Drop}
class AdwDragSource extends StatelessWidget {
  /// Creates a declarative outgoing drag source wrapping [child].
  const AdwDragSource({
    super.key,
    required this.child,
    this.filesProvider,
    this.text,
    this.onDragStarted,
  });

  /// Interactive subtree that initiates a native drag when dragged.
  final Widget child;

  /// Async or sync callback returning local file paths to export on drag.
  final FutureOr<List<String>> Function()? filesProvider;

  /// Optional plain text payload to export alongside or instead of files.
  final String? text;

  /// Optional callback invoked when the native drag session starts.
  final VoidCallback? onDragStarted;

  Future<void> _beginDrag(BuildContext context, Offset globalPosition) async {
    final files =
        filesProvider != null ? await filesProvider!() : const <String>[];
    if (!context.mounted) return;
    final started = await AdwDragAndDrop.startDrag(
      files: files,
      text: text,
      position: globalPosition,
    );
    if (started && context.mounted) {
      onDragStarted?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: isMobile
            ? null
            : (details) => _beginDrag(context, details.globalPosition),
        onLongPressStart: isMobile
            ? (details) => _beginDrag(context, details.globalPosition)
            : null,
        child: child,
      ),
    );
  }
}
