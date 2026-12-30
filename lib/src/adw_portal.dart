import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'web/adw_portal_web_stub.dart'
    if (dart.library.js_interop) 'web/adw_portal_web.dart' as web_portal;

/// Outcome status of an XDG Desktop Portal or native desktop integration call.
///
/// {@category Desktop Portals}
enum AdwPortalStatus {
  /// The user granted permission or the portal action completed successfully.
  granted,

  /// The user explicitly denied permission in the system prompt.
  denied,

  /// The user dismissed or cancelled the system dialog.
  cancelled,

  /// The current platform or environment does not support this portal.
  unsupported,

  /// An unexpected native or D-Bus error occurred.
  error,
}

/// Result returned by [AdwPortal] calls.
///
/// Designed to degrade gracefully on non-Linux platforms (Android, iOS, macOS,
/// Windows, Web) where [status] will be [AdwPortalStatus.unsupported].
///
/// {@category Desktop Portals}
class AdwPortalResult<T> {
  const AdwPortalResult({
    required this.status,
    this.value,
    this.errorMessage,
  });

  const AdwPortalResult.granted([T? value])
      : this(status: AdwPortalStatus.granted, value: value);

  const AdwPortalResult.denied([String? message, T? value])
      : this(
            status: AdwPortalStatus.denied,
            value: value,
            errorMessage: message);

  const AdwPortalResult.cancelled([String? message, T? value])
      : this(
          status: AdwPortalStatus.cancelled,
          value: value,
          errorMessage: message,
        );

  const AdwPortalResult.unsupported([String? message, T? value])
      : this(
          status: AdwPortalStatus.unsupported,
          value: value,
          errorMessage: message,
        );

  const AdwPortalResult.error(String message, [T? value])
      : this(
            status: AdwPortalStatus.error, value: value, errorMessage: message);

  final AdwPortalStatus status;
  final T? value;
  final String? errorMessage;

  bool get isGranted => status == AdwPortalStatus.granted;
  bool get isDenied => status == AdwPortalStatus.denied;
  bool get isCancelled => status == AdwPortalStatus.cancelled;
  bool get isUnsupported => status == AdwPortalStatus.unsupported;
  bool get isError => status == AdwPortalStatus.error;
}

/// Information about the active Linux runtime and sandbox environment.
///
/// {@category Desktop Portals}
class AdwSandboxInfo {
  const AdwSandboxInfo({
    required this.isLinux,
    required this.isFlatpak,
    required this.isSnap,
    required this.isWayland,
    this.flatpakId,
    this.snapName,
    this.snapConfinement,
  });

  const AdwSandboxInfo.nonLinux()
      : isLinux = false,
        isFlatpak = false,
        isSnap = false,
        isWayland = false,
        flatpakId = null,
        snapName = null,
        snapConfinement = null;

  final bool isLinux;
  final bool isFlatpak;
  final bool isSnap;
  final bool isWayland;
  final String? flatpakId;
  final String? snapName;

  /// Snap confinement mode reported by `$SNAP/meta/snap.yaml` (for example
  /// `'strict'`, `'classic'`, or `'devmode'`), when available.
  final String? snapConfinement;

  /// Whether the app is running inside a confined Snap package.
  ///
  /// When [snapConfinement] is unavailable, a Snap environment is conservatively
  /// treated as confined.
  bool get isStrictSnap => isSnap && snapConfinement != 'classic';

  bool get isSandboxed => isFlatpak || isStrictSnap;
  bool get isNativeSystem => isLinux && !isSandboxed;
}

/// Result returned by [AdwPortal.runCommand], [AdwPortal.runElevated], and
/// [AdwProcessSession.done] on Linux and Windows.
///
/// On Linux `pkexec`, exit codes `126` and `127` are inherently ambiguous: they
/// may originate from `pkexec` (dialog dismissed / authorization failed /
/// executable not found) or from the target executable itself. Native bridges
/// therefore return [exitCode], [stdout], and [stderr] alongside
/// [AdwPortalResult.status] and [AdwPortalResult.errorMessage] whenever the
/// process ran.
///
/// {@category Desktop Portals}
class AdwCommandResult {
  /// Creates a command execution result.
  const AdwCommandResult({
    this.exitCode,
    this.signal,
    required this.stdout,
    required this.stderr,
  });

  /// Process exit code (`0` indicates success), or `null` if terminated by a
  /// signal or before exit status could be determined.
  final int? exitCode;

  /// POSIX signal number that terminated the process, or `null` if it exited
  /// normally.
  final int? signal;

  /// Captured standard output text.
  final String stdout;

  /// Captured standard error text.
  final String stderr;

  /// Whether the command exited normally with exit code `0`.
  bool get isSuccess => exitCode == 0 && signal == null;

  /// Whether the command was terminated by a POSIX signal.
  bool get wasSignaled => signal != null;
}

/// Stateful UTF-8 byte-stream decoder preventing multibyte corruption across
/// arbitrary native pipe read boundaries.
class _Utf8ChunkDecoder {
  _Utf8ChunkDecoder(this._onText) {
    _byteSink = const Utf8Decoder(allowMalformed: true)
        .startChunkedConversion(_CallbackStringSink(_onText));
  }

  final void Function(String chunk) _onText;
  late final ByteConversionSink _byteSink;
  bool _closed = false;

  void addBytes(List<int> bytes) {
    if (_closed || bytes.isEmpty) return;
    _byteSink.add(bytes);
  }

  void addText(String text) {
    if (_closed || text.isEmpty) return;
    _onText(text);
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _byteSink.close();
  }
}

class _CallbackStringSink implements Sink<String> {
  _CallbackStringSink(this._onData);

  final void Function(String data) _onData;

  @override
  void add(String data) {
    if (data.isNotEmpty) {
      _onData(data);
    }
  }

  @override
  void close() {}
}

/// Live streaming session returned by [AdwPortal.startCommand] and
/// [AdwPortal.startElevated].
///
/// Listen to [stdout] and [stderr] to receive output chunks as they arrive,
/// await [done] for the final [AdwPortalResult] with exit metadata, and call
/// [cancel] to request termination of the running process.
///
/// {@category Desktop Portals}
class AdwProcessSession {
  AdwProcessSession._({
    required this.id,
    required Future<bool> Function(String id) onCancel,
  }) : _onCancel = onCancel {
    _stdoutDecoder = _Utf8ChunkDecoder((text) {
      if (!_stdoutController.isClosed) {
        _stdoutController.add(text);
      }
    });
    _stderrDecoder = _Utf8ChunkDecoder((text) {
      if (!_stderrController.isClosed) {
        _stderrController.add(text);
      }
    });
  }

  /// Opaque process session identifier assigned by the native bridge.
  final String id;

  final Future<bool> Function(String id) _onCancel;
  final StreamController<String> _stdoutController = StreamController<String>();
  final StreamController<String> _stderrController = StreamController<String>();
  final Completer<AdwPortalResult<AdwCommandResult>> _doneCompleter =
      Completer<AdwPortalResult<AdwCommandResult>>();
  late final _Utf8ChunkDecoder _stdoutDecoder;
  late final _Utf8ChunkDecoder _stderrDecoder;
  bool _finished = false;

  /// Live decoded UTF-8 standard output stream.
  Stream<String> get stdout => _stdoutController.stream;

  /// Live decoded UTF-8 standard error stream.
  Stream<String> get stderr => _stderrController.stream;

  /// Completes when the process exits, is cancelled, fails, or is dismissed.
  Future<AdwPortalResult<AdwCommandResult>> get done => _doneCompleter.future;

  /// Whether this session has already completed.
  bool get isCompleted => _finished;

  /// Requests termination of the underlying process.
  ///
  /// Returns `true` if a termination signal was sent to an active process.
  Future<bool> cancel() {
    if (_finished) return Future<bool>.value(false);
    return _onCancel(id);
  }

  void _emitStdout(Object? data) {
    if (_finished || data == null) return;
    if (data is Uint8List) {
      _stdoutDecoder.addBytes(data);
    } else if (data is List<int>) {
      _stdoutDecoder.addBytes(data);
    } else if (data is String) {
      _stdoutDecoder.addText(data);
    }
  }

  void _emitStderr(Object? data) {
    if (_finished || data == null) return;
    if (data is Uint8List) {
      _stderrDecoder.addBytes(data);
    } else if (data is List<int>) {
      _stderrDecoder.addBytes(data);
    } else if (data is String) {
      _stderrDecoder.addText(data);
    }
  }

  void _finish(AdwPortalResult<AdwCommandResult> result) {
    if (_finished) return;
    _finished = true;
    _stdoutDecoder.close();
    _stderrDecoder.close();
    if (!_stdoutController.isClosed) {
      unawaited(_stdoutController.close());
    }
    if (!_stderrController.isClosed) {
      unawaited(_stderrController.close());
    }
    if (!_doneCompleter.isCompleted) {
      _doneCompleter.complete(result);
    }
  }
}

/// Priority levels for [AdwPortal.sendNotification].
///
/// {@category Desktop Portals}
enum AdwNotificationPriority {
  /// Low-priority silent notification.
  low,

  /// Standard default notification priority.
  normal,

  /// High-priority notification.
  high,

  /// Urgent notification requiring immediate attention.
  urgent,
}

/// Action button attached to a system notification sent via [AdwPortal.sendNotification].
///
/// {@category Desktop Portals}
class AdwNotificationAction {
  /// Creates a notification action button descriptor.
  const AdwNotificationAction({
    required this.id,
    required this.label,
  });

  /// Identifier returned in [AdwNotificationEvent.actionId] when clicked.
  final String id;

  /// Human-readable button label displayed in the system notification.
  final String label;

  /// Serializes this action to a platform-channel map.
  Map<String, String> toMap() => {'id': id, 'label': label};
}

/// Event emitted on [AdwPortal.notificationEvents] when the user taps a
/// notification or clicks one of its [AdwNotificationAction] buttons.
///
/// {@category Desktop Portals}
class AdwNotificationEvent {
  /// Creates a notification interaction event.
  const AdwNotificationEvent({
    required this.notificationId,
    this.actionId,
    this.payload,
  });

  /// The `id` originally passed to [AdwPortal.sendNotification].
  final String notificationId;

  /// The clicked [AdwNotificationAction.id], or `null` when the user tapped
  /// the notification body itself (default action).
  final String? actionId;

  /// Optional custom string payload passed to [AdwPortal.sendNotification].
  final String? payload;

  /// Whether this event was triggered by tapping the notification body rather
  /// than an explicit action button.
  bool get isDefaultAction => actionId == null || actionId!.isEmpty;
}

/// Optional Linux desktop & Wayland portal bridge (`libadwaitter/portal`).
///
/// ```dart
/// final info = await AdwPortal.getSandboxInfo();
/// if (info.isLinux) {
///   await AdwPortal.sendNotification(
///     id: 'sync-done',
///     title: 'Sync Complete',
///     body: 'All files are up to date.',
///   );
/// }
/// ```
///
/// {@category Desktop Portals}
///
/// This bridge is strictly decoupled from Libadwaitter's UI widgets: apps
/// targeting Android, iOS, or other platforms can use the full UI library
/// without depending on Linux portals, and calls to [AdwPortal] safely return
/// [AdwPortalStatus.unsupported] when not running on Linux.
class AdwPortal {
  AdwPortal._();

  static const MethodChannel _defaultChannel =
      MethodChannel('libadwaitter/portal');

  static MethodChannel _channel = _defaultChannel;
  static bool _handlerRegistered = false;
  static final StreamController<AdwNotificationEvent> _notificationController =
      StreamController<AdwNotificationEvent>.broadcast(
    onListen: _flushPendingNotificationEvents,
  );

  /// Stream of system notification clicks and action button activations.
  ///
  /// Works on Linux (`GNotification` / `org.freedesktop.portal.Notification`),
  /// Windows (`ToastNotificationManager`), and Android (`NotificationManager`).
  static Stream<AdwNotificationEvent> get notificationEvents {
    _ensureHandlerRegistered();
    return _notificationController.stream;
  }

  static void _ensureHandlerRegistered() {
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static void _emitNotificationEventFromMap(Map<dynamic, dynamic> args) {
    final notifId = args['id'] as String? ?? 'default';
    final rawAction = args['actionId'] as String?;
    final actionId =
        (rawAction == null || rawAction.isEmpty) ? null : rawAction;
    final rawPayload = args['payload'] as String?;
    final payload =
        (rawPayload == null || rawPayload.isEmpty) ? null : rawPayload;
    _notificationController.add(
      AdwNotificationEvent(
        notificationId: notifId,
        actionId: actionId,
        payload: payload,
      ),
    );
  }

  static Future<void> _flushPendingNotificationEvents() async {
    if (!_isAndroid) return;
    _ensureHandlerRegistered();
    try {
      final pending =
          await _channel.invokeListMethod<dynamic>('flushNotificationEvents');
      if (pending == null) return;
      for (final item in pending) {
        if (item is Map) {
          _emitNotificationEventFromMap(item);
        }
      }
    } catch (_) {
      // Ignore on platforms/mocks that do not implement cold-start buffering.
    }
  }

  static final Map<String, AdwProcessSession> _activeProcesses =
      <String, AdwProcessSession>{};
  static final Map<String, List<Map<dynamic, dynamic>>> _pendingProcessEvents =
      <String, List<Map<dynamic, dynamic>>>{};
  static const int _maxPendingProcessEvents = 256;

  static Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onNotificationAction') {
      final args = call.arguments;
      if (args is Map) {
        _emitNotificationEventFromMap(args);
      }
    } else if (call.method == 'onProcessEvent') {
      final args = call.arguments;
      if (args is Map) {
        _handleProcessEvent(args);
      }
    }
  }

  static void _handleProcessEvent(Map<dynamic, dynamic> args) {
    final id = args['id'] as String?;
    if (id == null || id.isEmpty) return;
    final session = _activeProcesses[id];
    if (session == null) {
      final queue = _pendingProcessEvents[id] ??= <Map<dynamic, dynamic>>[];
      if (queue.length < _maxPendingProcessEvents) {
        queue.add(args);
      }
      return;
    }
    _dispatchProcessEvent(session, args);
  }

  static void _dispatchProcessEvent(
    AdwProcessSession session,
    Map<dynamic, dynamic> args,
  ) {
    final type = args['type'] as String?;
    switch (type) {
      case 'stdout':
        session._emitStdout(args['data']);
      case 'stderr':
        session._emitStderr(args['data']);
      case 'done':
        _activeProcesses.remove(session.id);
        _pendingProcessEvents.remove(session.id);
        final statusName = args['status'] as String?;
        final message = args['errorMessage'] as String?;
        final rawValue = args['value'];
        AdwCommandResult? parsedValue;
        if (rawValue is Map) {
          parsedValue = _parseCommandResultMap(rawValue);
        }
        final result = _buildPortalResult<AdwCommandResult>(
          statusName: statusName,
          value: parsedValue,
          message: message,
        );
        session._finish(result);
    }
  }

  static AdwCommandResult _parseCommandResultMap(Map<dynamic, dynamic> map) {
    final rawExit = map['exitCode'];
    final rawSignal = map['signal'];
    return AdwCommandResult(
      exitCode: rawExit is num ? rawExit.toInt() : null,
      signal: rawSignal is num ? rawSignal.toInt() : null,
      stdout: map['stdout'] as String? ?? '',
      stderr: map['stderr'] as String? ?? '',
    );
  }

  static AdwPortalResult<T> _buildPortalResult<T>({
    required String? statusName,
    T? value,
    String? message,
  }) {
    switch (statusName) {
      case 'granted':
        return AdwPortalResult<T>.granted(value);
      case 'denied':
        return AdwPortalResult<T>.denied(message, value);
      case 'cancelled':
        return AdwPortalResult<T>.cancelled(message, value);
      case 'unsupported':
        return AdwPortalResult<T>.unsupported(message, value);
      default:
        return AdwPortalResult<T>.error(
          message ?? 'Unknown portal response status.',
          value,
        );
    }
  }

  static void _resetActiveProcesses() {
    final sessions = _activeProcesses.values.toList(growable: false);
    _activeProcesses.clear();
    _pendingProcessEvents.clear();
    for (final session in sessions) {
      session._finish(
        const AdwPortalResult<AdwCommandResult>.cancelled(
          'Portal channel reset.',
        ),
      );
    }
  }

  /// Allows overriding the underlying [MethodChannel] in tests.
  @visibleForTesting
  static void setChannelForTesting(MethodChannel channel) {
    _resetActiveProcesses();
    if (_handlerRegistered) {
      _channel.setMethodCallHandler(null);
    }
    _channel = channel;
    _handlerRegistered = false;
  }

  /// Restores the default [MethodChannel] after tests.
  @visibleForTesting
  static void resetChannelForTesting() {
    _resetActiveProcesses();
    if (_handlerRegistered) {
      _channel.setMethodCallHandler(null);
    }
    _channel = _defaultChannel;
    _handlerRegistered = false;
  }

  static bool get _isLinux =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get _isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  /// Inspects whether the app is running natively on Linux, inside Flatpak,
  /// or inside Snap, and whether Wayland is active.
  static Future<AdwSandboxInfo> getSandboxInfo() async {
    if (!_isLinux) {
      return const AdwSandboxInfo.nonLinux();
    }
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getSandboxInfo',
      );
      if (result == null) {
        return const AdwSandboxInfo(
          isLinux: true,
          isFlatpak: false,
          isSnap: false,
          isWayland: false,
        );
      }
      return AdwSandboxInfo(
        isLinux: true,
        isFlatpak: result['isFlatpak'] == true,
        isSnap: result['isSnap'] == true,
        isWayland: result['isWayland'] == true,
        flatpakId: result['flatpakId'] as String?,
        snapName: result['snapName'] as String?,
        snapConfinement: result['snapConfinement'] as String?,
      );
    } on MissingPluginException {
      return const AdwSandboxInfo(
        isLinux: true,
        isFlatpak: false,
        isSnap: false,
        isWayland: false,
      );
    } on PlatformException {
      return const AdwSandboxInfo(
        isLinux: true,
        isFlatpak: false,
        isSnap: false,
        isWayland: false,
      );
    }
  }

  static AdwPortalResult<T> _parseWebResult<T>(Map<String, dynamic> raw) {
    final statusName = raw['status'] as String?;
    final message = raw['errorMessage'] as String?;
    final Object? rawValue = raw['value'];
    final T? value;
    if (rawValue == null) {
      value = null;
    } else if (rawValue is T) {
      value = rawValue as T;
    } else if (statusName == 'granted') {
      return AdwPortalResult<T>.error(
        'Unexpected web portal response value type: ${rawValue.runtimeType}',
      );
    } else {
      value = null;
    }
    return _buildPortalResult<T>(
      statusName: statusName,
      value: value,
      message: message ??
          (statusName == 'granted' ||
                  statusName == 'denied' ||
                  statusName == 'cancelled' ||
                  statusName == 'unsupported'
              ? null
              : 'Unexpected web portal response.'),
    );
  }

  /// Opens a URI (web URL, `mailto:`, etc.) via `org.freedesktop.portal.OpenURI`
  /// on Linux, `Intent.ACTION_VIEW` on Android, or `window.open` on Web.
  static Future<AdwPortalResult<void>> openUri(String uri) async {
    if (kIsWeb) {
      return _parseWebResult<void>(await web_portal.webOpenUri(uri));
    }
    return _invokePortal<void>('openUri', {'uri': uri}, true, true);
  }

  /// Shares [text] and/or local [filePaths] with other applications.
  ///
  /// - **Android:** Opens the native Android Share Sheet (`Intent.createChooser`
  ///   with `ACTION_SEND` / `ACTION_SEND_MULTIPLE`).
  /// - **Linux:** Opens the native "Open With..." chooser for files via
  ///   `org.freedesktop.portal.OpenURI` (or copies plain text to the clipboard).
  /// - **Windows:** Opens the native Windows Share UI
  ///   (`DataTransferManager`, with clipboard / shell open fallback).
  /// - **Web:** Uses `navigator.share` with clipboard fallback.
  static Future<AdwPortalResult<void>> share({
    String? text,
    String? subject,
    List<String> filePaths = const [],
    String? title,
  }) async {
    if (kIsWeb) {
      return _parseWebResult<void>(
        await web_portal.webShare(
          title: title ?? subject,
          text: text,
        ),
      );
    }
    return _invokePortal<void>(
      'share',
      {
        if (text != null) 'text': text,
        if (subject != null) 'subject': subject,
        if (filePaths.isNotEmpty) 'filePaths': filePaths,
        if (title != null) 'title': title,
      },
      true,
      true,
    );
  }

  /// Requests permission to post system notifications.
  ///
  /// On Android 13+ (API 33+) this prompts for `POST_NOTIFICATIONS` if not yet
  /// granted. On Windows this checks the host app's Toast Notification setting.
  /// On Web this calls `Notification.requestPermission()`.
  /// On Linux and older Android versions it returns granted immediately.
  static Future<AdwPortalResult<bool>> requestNotificationPermission() async {
    if (kIsWeb) {
      final result = _parseWebResult<bool>(
        await web_portal.webRequestNotificationPermission(),
      );
      return AdwPortalResult<bool>(
        status: result.status,
        value: result.value ?? result.isGranted,
        errorMessage: result.errorMessage,
      );
    }
    if (_isLinux) {
      return const AdwPortalResult.granted(true);
    }
    if (!_isAndroid && !_isWindows) {
      return const AdwPortalResult.unsupported(
        'System notifications are only supported on Linux, Windows, Android, and Web.',
      );
    }
    final result = await _invokePortal<bool>(
      'requestNotificationPermission',
      null,
      true,
      true,
    );
    return AdwPortalResult<bool>(
      status: result.status,
      value: result.value ?? result.isGranted,
      errorMessage: result.errorMessage,
    );
  }

  /// Returns whether the app currently has full filesystem access on Android
  /// (`Environment.isExternalStorageManager()` on Android 11+). Always returns
  /// `true` on other platforms.
  static Future<bool> hasAllFilesAccess() async {
    if (kIsWeb || !_isAndroid) return true;
    try {
      final granted = await _channel.invokeMethod<bool>('hasAllFilesAccess');
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the Android system settings screen to grant all-files access
  /// (`MANAGE_EXTERNAL_STORAGE`).
  static Future<bool> requestAllFilesAccess() async {
    if (kIsWeb || !_isAndroid) return true;
    try {
      final opened = await _channel.invokeMethod<bool>('requestAllFilesAccess');
      return opened ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Sends a system notification via `GNotification` /
  /// `org.freedesktop.portal.Notification` on Linux, `ToastNotificationManager`
  /// on Windows, `NotificationManager` on Android, or the Web Notifications API
  /// on Web.
  ///
  /// Taps on the notification body or any [actions] button are delivered on
  /// [notificationEvents].
  static Future<AdwPortalResult<void>> sendNotification({
    required String id,
    required String title,
    String? body,
    String? iconName,
    AdwNotificationPriority priority = AdwNotificationPriority.normal,
    List<AdwNotificationAction> actions = const [],
    String? payload,
    String? category,
  }) async {
    if (kIsWeb) {
      return _parseWebResult<void>(
        await web_portal.webSendNotification(
          id: id,
          title: title,
          body: body,
          icon: iconName,
          onEvent: (notifId, actionId, isClosed) {
            if (isClosed) return;
            _notificationController.add(
              AdwNotificationEvent(
                notificationId: notifId,
                actionId: actionId.isEmpty ? null : actionId,
                payload: payload,
              ),
            );
          },
        ),
      );
    }
    _ensureHandlerRegistered();
    return _invokePortal<void>(
      'sendNotification',
      {
        'id': id,
        'title': title,
        if (body != null) 'body': body,
        if (iconName != null) 'iconName': iconName,
        'priority': priority.name,
        if (actions.isNotEmpty)
          'actions': actions.map((a) => a.toMap()).toList(growable: false),
        if (payload != null) 'payload': payload,
        if (category != null) 'category': category,
      },
      true,
      true,
    );
  }

  /// Withdraws a previously sent notification by [id].
  static Future<AdwPortalResult<void>> withdrawNotification(String id) async {
    if (kIsWeb) {
      return _parseWebResult<void>(
        await web_portal.webWithdrawNotification(id),
      );
    }
    return _invokePortal<void>('withdrawNotification', {'id': id}, true, true);
  }

  /// Opens the native desktop emoji chooser (`GtkEntry::insert-emoji` on Linux
  /// or the Windows Emoji Panel on Windows) anchored near optional window
  /// coordinates [x], [y] and returns the selected emoji string.
  ///
  /// On Android, emojis are entered natively via the system virtual keyboard,
  /// so this returns [AdwPortalStatus.unsupported].
  static Future<AdwPortalResult<String?>> pickEmoji({
    double? x,
    double? y,
  }) async {
    return _invokePortal<String?>(
      'pickEmoji',
      {
        if (x != null) 'x': x,
        if (y != null) 'y': y,
      },
      false,
      true,
    );
  }

  /// Opens the native system file chooser (portal-backed in Flatpak/Snap)
  /// to select one or more files or a directory without broad filesystem access.
  static Future<AdwPortalResult<List<String>>> openFiles({
    String? title,
    bool multiple = false,
    bool directory = false,
  }) async {
    if (kIsWeb) {
      final raw = await web_portal.webOpenFiles(
        multiple: multiple,
        directory: directory,
      );
      final parsed = _parseWebResult<List<dynamic>>(raw);
      if (!parsed.isGranted) {
        return AdwPortalResult<List<String>>(
          status: parsed.status,
          errorMessage: parsed.errorMessage,
        );
      }
      final paths =
          parsed.value?.whereType<String>().toList(growable: false) ?? const [];
      return AdwPortalResult.granted(paths);
    }
    final result = await _invokePortal<List<dynamic>>(
      'openFiles',
      {
        if (title != null) 'title': title,
        'multiple': multiple,
        'directory': directory,
      },
      true,
      true,
    );
    if (!result.isGranted) {
      return AdwPortalResult<List<String>>(
        status: result.status,
        errorMessage: result.errorMessage,
      );
    }
    final paths =
        result.value?.whereType<String>().toList(growable: false) ?? const [];
    return AdwPortalResult.granted(paths);
  }

  /// Returns the original file name for a Web `blob:` URL returned by
  /// [openFiles], or `null` on non-web platforms.
  static String? webFileNameFor(String url) {
    if (!kIsWeb) return null;
    return web_portal.webFileNameForUrl(url);
  }

  /// Reads UTF-8 text contents from a Web `blob:` URL returned by [openFiles]
  /// (and revokes the object URL afterwards by default), or returns `null` on
  /// non-web platforms.
  static Future<String?> readWebTextFile(
    String blobUrl, {
    bool revokeAfterRead = true,
  }) async {
    if (!kIsWeb) return null;
    return web_portal.webReadBlobAsText(
      blobUrl,
      revokeAfterRead: revokeAfterRead,
    );
  }

  /// Extracts a user-facing file name from [path], resolving Web `blob:` URLs
  /// and stripping internal Android portal cache prefixes (`adw_portal_<n>_`).
  static String displayFileName(String path) {
    if (kIsWeb) {
      return webFileNameFor(path) ?? path;
    }
    var normalized = path.replaceAll('\\', '/');
    while (normalized.length > 1 && normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    if (normalized == '/') return '/';
    final base = normalized.split('/').last;
    return base.replaceFirst(RegExp(r'^adw_portal_\d+_'), '');
  }

  /// Opens the native system save file dialog (portal-backed in Flatpak/Snap).
  static Future<AdwPortalResult<String?>> saveFile({
    String? title,
    String? currentName,
  }) async {
    return _invokePortal<String?>(
      'saveFile',
      {
        if (title != null) 'title': title,
        if (currentName != null) 'currentName': currentName,
      },
      true,
      true,
    );
  }

  /// Writes [bytes] to an Android `content://` URI returned by [saveFile].
  static Future<AdwPortalResult<bool>> writeUriBytes({
    required String uri,
    required List<int> bytes,
  }) async {
    return _invokePortal<bool>(
      'writeUriBytes',
      {
        'uri': uri,
        'bytes': Uint8List.fromList(bytes),
      },
      true,
      false,
    );
  }

  /// Returns Android metadata (`uri`, `displayName`, `displayPath`) for a
  /// cached file path returned by [openFiles].
  static Future<AdwPortalResult<Map<String, String>?>> getFileInfo(
    String path,
  ) async {
    final res = await _invokePortal<Map<dynamic, dynamic>?>(
      'getFileInfo',
      {'path': path},
      true,
      false,
    );
    if (!res.isGranted) {
      return AdwPortalResult<Map<String, String>?>(
        status: res.status,
        errorMessage: res.errorMessage,
      );
    }
    final raw = res.value;
    if (raw == null) return const AdwPortalResult.granted(null);
    return AdwPortalResult.granted(
      raw.map((k, v) => MapEntry(k.toString(), v.toString())),
    );
  }

  /// Triggers a browser file download of [bytes] as [fileName] on Web.
  static Future<AdwPortalResult<String?>> saveFileBytes({
    required String fileName,
    required List<int> bytes,
    String mimeType = 'application/octet-stream',
  }) async {
    if (!kIsWeb) {
      return const AdwPortalResult<String?>.unsupported(
        'saveFileBytes is a Web download helper; use saveFile on desktop/mobile.',
      );
    }
    return _parseWebResult<String?>(
      await web_portal.webSaveFileBytes(
        fileName: fileName,
        bytes: bytes,
        mimeType: mimeType,
      ),
    );
  }

  /// Requests permission to run in the background and optionally autostart on
  /// login via `org.freedesktop.portal.Background`.
  static Future<AdwPortalResult<bool>> requestBackground({
    String? reason,
    bool autostart = false,
  }) async {
    final result = await _invokePortal<bool>(
      'requestBackground',
      {
        if (reason != null) 'reason': reason,
        'autostart': autostart,
      },
      false,
      true,
    );
    return AdwPortalResult<bool>(
      status: result.status,
      value: result.value ?? result.isGranted,
      errorMessage: result.errorMessage,
    );
  }

  /// Requests camera permission via `org.freedesktop.portal.Camera`.
  static Future<AdwPortalResult<bool>> requestCamera() async {
    final result = await _invokePortal<bool>(
      'requestCamera',
      null,
      false,
      true,
    );
    return AdwPortalResult<bool>(
      status: result.status,
      value: result.value ?? result.isGranted,
      errorMessage: result.errorMessage,
    );
  }

  /// Captures a screenshot through the system confirmation dialog via
  /// `org.freedesktop.portal.Screenshot`, returning the resulting URI if granted.
  static Future<AdwPortalResult<String?>> takeScreenshot({
    bool interactive = true,
  }) async {
    return _invokePortal<String?>(
      'takeScreenshot',
      {'interactive': interactive},
      false,
      true,
    );
  }

  /// Inhibits idle, suspend, or logout via `org.freedesktop.portal.Inhibit`.
  ///
  /// Returns an opaque handle string that should later be passed to [uninhibit].
  static Future<AdwPortalResult<String?>> inhibit({
    required String reason,
    bool idle = true,
    bool suspend = false,
    bool logout = false,
  }) async {
    return _invokePortal<String?>(
      'inhibit',
      {
        'reason': reason,
        'idle': idle,
        'suspend': suspend,
        'logout': logout,
      },
      false,
      true,
    );
  }

  /// Releases a previously acquired [inhibit] handle.
  static Future<AdwPortalResult<void>> uninhibit(String handle) async {
    return _invokePortal<void>(
      'uninhibit',
      {'handle': handle},
      false,
      true,
    );
  }

  static bool _hasInvalidControlChars(String value) {
    for (var i = 0; i < value.length; i++) {
      final code = value.codeUnitAt(i);
      if (code < 0x20 || code == 0x7f) return true;
    }
    return false;
  }

  static bool _isWindowsAbsolutePath(String path) {
    if (path.length >= 3) {
      final c0 = path.codeUnitAt(0);
      final isDrive = (c0 >= 0x41 && c0 <= 0x5A) || (c0 >= 0x61 && c0 <= 0x7A);
      if (isDrive &&
          path.codeUnitAt(1) == 0x3A &&
          (path.codeUnitAt(2) == 0x5C || path.codeUnitAt(2) == 0x2F)) {
        return true;
      }
    }
    return path.startsWith(r'\\') || path.startsWith('//');
  }

  static bool _isWindowsBatchPath(String path) {
    var trimmed = path;
    while (trimmed.endsWith(' ') || trimmed.endsWith('.')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    final lower = trimmed.toLowerCase();
    return lower.endsWith('.bat') || lower.endsWith('.cmd');
  }

  static String? _validateCommandArguments({
    required String executable,
    required List<String> arguments,
    String? workingDirectory,
    required bool elevated,
  }) {
    if (executable.isEmpty) {
      return 'Missing executable argument.';
    }
    if (executable.contains('\u0000') || _hasInvalidControlChars(executable)) {
      return 'Executable contains invalid control characters.';
    }
    if (elevated && executable.startsWith('-')) {
      return 'Executable path must not start with "-".';
    }
    for (final arg in arguments) {
      if (arg.contains('\u0000')) {
        return 'Command argument contains invalid NUL byte.';
      }
    }
    if (workingDirectory != null && workingDirectory.contains('\u0000')) {
      return 'Working directory contains invalid NUL byte.';
    }
    if (elevated) {
      if (_isLinux && !executable.startsWith('/')) {
        return 'Elevated executable path must be an absolute path on Linux.';
      }
      if (_isWindows) {
        if (!_isWindowsAbsolutePath(executable)) {
          return 'Elevated executable path must be an absolute path on Windows.';
        }
        if (_isWindowsBatchPath(executable)) {
          return 'Refusing to run batch scripts (.bat/.cmd) with elevation.';
        }
      }
    }
    return null;
  }

  /// Checks whether elevated execution ([startElevated] / [runElevated]) is
  /// supported in the current runtime environment without prompting the user.
  ///
  /// Returns [AdwPortalStatus.unsupported] with a descriptive
  /// [AdwPortalResult.errorMessage] when running inside Flatpak, a confined
  /// Snap, when `/usr/bin/pkexec` (or `/bin/pkexec`) is missing on Linux, or
  /// on unsupported platforms.
  static Future<AdwPortalResult<bool>> checkElevationSupport() async {
    final result = await _invokePortal<bool>(
      'checkElevationSupport',
      null,
      false,
      true,
    );
    return AdwPortalResult<bool>(
      status: result.status,
      value: result.value ?? result.isGranted,
      errorMessage: result.errorMessage,
    );
  }

  /// Checks administrator authorization via Polkit on Linux
  /// (`org.freedesktop.PolicyKit1.Authority.CheckAuthorization`) or User
  /// Account Control (UAC) on Windows.
  ///
  /// **Important:** This method does **not** elevate the Flutter/Dart process
  /// and does **not** return a reusable credential for [runElevated] or
  /// [startElevated]. On Linux it only evaluates (and optionally prompts for)
  /// the given [actionId] for the calling D-Bus connection (`auth_admin_keep`
  /// may temporarily cache authorization for that specific action). On Windows,
  /// [actionId] is ignored and an interactive check spawns a short-lived
  /// elevated `cmd.exe /c exit 0` prompt; calling [runElevated] afterward will
  /// trigger another UAC prompt.
  ///
  /// For privileged operations on Linux, ship a small non-GUI helper binary
  /// paired with a `.policy` file using `org.freedesktop.policykit.exec.path`
  /// and execute that fixed absolute path with [startElevated] or
  /// [runElevated]. See `doc/portals.md` for a complete example.
  ///
  /// Returns [AdwPortalStatus.unsupported] on unsupported platforms or when
  /// running inside a sandbox without Polkit access.
  static Future<AdwPortalResult<bool>> requestAdminAuthorization({
    String actionId = 'org.freedesktop.policykit.exec',
    bool allowUserInteraction = true,
  }) async {
    final result = await _invokePortal<bool>(
      'requestAdminAuthorization',
      {
        'actionId': actionId,
        'allowUserInteraction': allowUserInteraction,
      },
      false,
      true,
    );
    return AdwPortalResult<bool>(
      status: result.status,
      value: result.value ?? result.isGranted,
      errorMessage: result.errorMessage,
    );
  }

  /// Starts [executable] with [arguments] elevated via Polkit (`pkexec`) on
  /// Linux or UAC (`runas`) on Windows, returning an [AdwProcessSession] with
  /// live [AdwProcessSession.stdout] and [AdwProcessSession.stderr] streams.
  ///
  /// [executable] must be an absolute path on Linux and Windows. On Windows,
  /// `.bat` and `.cmd` scripts are rejected for elevated execution.
  ///
  /// Returns [AdwPortalStatus.unsupported] when running inside Flatpak, a
  /// confined Snap, when `pkexec` is absent at `/usr/bin/pkexec` or
  /// `/bin/pkexec`, or on platforms other than Linux and Windows.
  static Future<AdwPortalResult<AdwProcessSession>> startElevated(
    String executable, {
    List<String> arguments = const [],
  }) async {
    final validationError = _validateCommandArguments(
      executable: executable,
      arguments: arguments,
      elevated: true,
    );
    if (validationError != null && (_isLinux || _isWindows)) {
      return AdwPortalResult<AdwProcessSession>.error(validationError);
    }
    return _startProcessSession(
      'startElevated',
      {
        'executable': executable,
        'arguments': arguments,
      },
    );
  }

  /// Executes [executable] with [arguments] using Linux Polkit elevation
  /// (`pkexec` from `/usr/bin/pkexec` or `/bin/pkexec`) or Windows UAC
  /// elevation (`ShellExecuteExW` with `runas`), waiting for completion and
  /// returning the captured output and exit status.
  ///
  /// [executable] must be an absolute path on Linux and Windows.
  ///
  /// On Linux `pkexec`, exit codes `126` and `127` are ambiguous because they
  /// may come from `pkexec` or from the target executable itself. This method
  /// therefore preserves [AdwCommandResult] in [AdwPortalResult.value] and
  /// diagnostic text in [AdwPortalResult.errorMessage] even when
  /// [AdwPortalResult.status] is [AdwPortalStatus.cancelled] or
  /// [AdwPortalStatus.denied].
  ///
  /// Returns [AdwPortalStatus.unsupported] inside Flatpak, confined Snaps,
  /// when `pkexec` is missing at fixed system paths, or on platforms other
  /// than Linux and Windows.
  static Future<AdwPortalResult<AdwCommandResult>> runElevated(
    String executable, {
    List<String> arguments = const [],
  }) async {
    final started = await startElevated(executable, arguments: arguments);
    if (!started.isGranted || started.value == null) {
      return AdwPortalResult<AdwCommandResult>(
        status: started.status,
        errorMessage: started.errorMessage,
      );
    }
    return _collectProcessSession(started.value!);
  }

  /// Starts [executable] with [arguments] as the current unprivileged user
  /// on Linux (`GSubprocess`) or Windows (`CreateProcessW`), returning an
  /// [AdwProcessSession] with live [AdwProcessSession.stdout] and
  /// [AdwProcessSession.stderr] streams.
  ///
  /// When [detached] is `true`, the process is launched without capturing
  /// output and [AdwProcessSession.done] resolves immediately after spawn.
  ///
  /// Returns [AdwPortalStatus.unsupported] on platforms other than Linux and
  /// Windows.
  static Future<AdwPortalResult<AdwProcessSession>> startCommand(
    String executable, {
    List<String> arguments = const [],
    String? workingDirectory,
    bool detached = false,
  }) async {
    final validationError = _validateCommandArguments(
      executable: executable,
      arguments: arguments,
      workingDirectory: workingDirectory,
      elevated: false,
    );
    if (validationError != null && (_isLinux || _isWindows)) {
      return AdwPortalResult<AdwProcessSession>.error(validationError);
    }
    return _startProcessSession(
      'startCommand',
      {
        'executable': executable,
        'arguments': arguments,
        if (workingDirectory != null && workingDirectory.isNotEmpty)
          'workingDirectory': workingDirectory,
        'detached': detached,
      },
    );
  }

  /// Executes [executable] with [arguments] as the current unprivileged user
  /// on Linux (`GSubprocess`) or Windows (`CreateProcessW`), waiting for exit
  /// unless [detached] is `true`.
  ///
  /// Never passes arguments through a shell unless the caller explicitly
  /// invokes a shell executable.
  ///
  /// Returns [AdwPortalStatus.unsupported] on platforms other than Linux and
  /// Windows.
  static Future<AdwPortalResult<AdwCommandResult>> runCommand(
    String executable, {
    List<String> arguments = const [],
    String? workingDirectory,
    bool detached = false,
  }) async {
    final started = await startCommand(
      executable,
      arguments: arguments,
      workingDirectory: workingDirectory,
      detached: detached,
    );
    if (!started.isGranted || started.value == null) {
      return AdwPortalResult<AdwCommandResult>(
        status: started.status,
        errorMessage: started.errorMessage,
      );
    }
    return _collectProcessSession(started.value!);
  }

  static Future<AdwPortalResult<AdwProcessSession>> _startProcessSession(
    String method,
    Map<String, dynamic> arguments,
  ) async {
    if (!_isLinux && !_isWindows) {
      return const AdwPortalResult<AdwProcessSession>.unsupported(
        'AdwPortal is not supported on this platform.',
      );
    }
    _ensureHandlerRegistered();
    final result = await _invokePortal<String>(
      method,
      arguments,
      false,
      true,
    );
    if (!result.isGranted || result.value == null || result.value!.isEmpty) {
      return AdwPortalResult<AdwProcessSession>(
        status: result.status,
        errorMessage: result.errorMessage,
      );
    }
    final id = result.value!;
    final session = AdwProcessSession._(
      id: id,
      onCancel: _cancelProcess,
    );
    _activeProcesses[id] = session;
    final pending = _pendingProcessEvents.remove(id);
    if (pending != null) {
      for (final event in pending) {
        _dispatchProcessEvent(session, event);
      }
    }
    return AdwPortalResult<AdwProcessSession>.granted(session);
  }

  static Future<bool> _cancelProcess(String id) async {
    if (!_isLinux && !_isWindows) return false;
    try {
      final res = await _channel.invokeMethod<dynamic>(
        'cancelProcess',
        {'id': id},
      );
      return res == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<AdwPortalResult<AdwCommandResult>> _collectProcessSession(
    AdwProcessSession session,
  ) async {
    final stdoutBuf = StringBuffer();
    final stderrBuf = StringBuffer();
    final outSub = session.stdout.listen(stdoutBuf.write);
    final errSub = session.stderr.listen(stderrBuf.write);
    final result = await session.done;
    await outSub.cancel();
    await errSub.cancel();
    final finalValue = result.value;
    if (finalValue != null) {
      return AdwPortalResult<AdwCommandResult>(
        status: result.status,
        value: AdwCommandResult(
          exitCode: finalValue.exitCode,
          signal: finalValue.signal,
          stdout: finalValue.stdout.isNotEmpty
              ? finalValue.stdout
              : stdoutBuf.toString(),
          stderr: finalValue.stderr.isNotEmpty
              ? finalValue.stderr
              : stderrBuf.toString(),
        ),
        errorMessage: result.errorMessage,
      );
    }
    if (result.isGranted) {
      return AdwPortalResult<AdwCommandResult>.granted(
        AdwCommandResult(
          stdout: stdoutBuf.toString(),
          stderr: stderrBuf.toString(),
        ),
      );
    }
    return AdwPortalResult<AdwCommandResult>(
      status: result.status,
      errorMessage: result.errorMessage,
    );
  }

  static Future<AdwPortalResult<T>> _invokePortal<T>(
    String method, [
    Map<String, dynamic>? arguments,
    bool allowAndroid = false,
    bool allowWindows = false,
  ]) async {
    if (!_isLinux &&
        !(allowAndroid && _isAndroid) &&
        !(allowWindows && _isWindows)) {
      return const AdwPortalResult.unsupported(
        'AdwPortal is not supported on this platform.',
      );
    }
    try {
      final Object? raw = await _channel.invokeMethod<dynamic>(
        method,
        arguments,
      );
      if (raw is Map) {
        final statusName = raw['status'] as String?;
        final message = raw['errorMessage'] as String?;
        final Object? rawValue = raw['value'];
        final T? value;
        if (rawValue == null) {
          value = null;
        } else if (rawValue is T) {
          value = rawValue as T;
        } else if (statusName == 'granted') {
          return AdwPortalResult<T>.error(
            'Unexpected portal response value type for $method: '
            '${rawValue.runtimeType}',
          );
        } else {
          value = null;
        }
        return _buildPortalResult<T>(
          statusName: statusName,
          value: value,
          message: message,
        );
      }
      if (raw == null) {
        return AdwPortalResult<T>.granted(null);
      }
      if (raw is T) {
        return AdwPortalResult<T>.granted(raw as T);
      }
      return AdwPortalResult<T>.error(
        'Unexpected portal response type for $method: ${raw.runtimeType}',
      );
    } on MissingPluginException {
      return const AdwPortalResult.unsupported(
        'libadwaitter/portal channel is not registered on this platform.',
      );
    } on PlatformException catch (e) {
      return AdwPortalResult<T>.error(e.message ?? e.code);
    }
  }
}
