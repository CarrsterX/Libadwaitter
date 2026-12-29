import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

typedef WebNotificationCallback = void Function(
  String id,
  String actionId,
  bool isClosed,
);

final Map<String, JSObject> _activeNotifications = <String, JSObject>{};
final Map<String, String> _webFileNamesByBlobUrl = <String, String>{};
const int _kMaxTrackedBlobUrls = 128;

String? webFileNameForUrl(String url) => _webFileNamesByBlobUrl[url];

void webRevokeBlobUrl(String blobUrl) {
  _webFileNamesByBlobUrl.remove(blobUrl);
  try {
    final urlApi = _window['URL'] as JSObject?;
    urlApi?.callMethod<JSAny?>('revokeObjectURL'.toJS, blobUrl.toJS);
  } catch (_) {}
}

String? webRegisterBlobFile(JSObject file) {
  final urlApi = _window['URL'] as JSObject?;
  if (urlApi == null) return null;
  final blobUrl =
      urlApi.callMethod<JSString>('createObjectURL'.toJS, file).toDart;
  final name = (file['name'] as JSString?)?.toDart;
  if (name != null && name.isNotEmpty) {
    if (_webFileNamesByBlobUrl.length >= _kMaxTrackedBlobUrls) {
      final oldest = _webFileNamesByBlobUrl.keys.first;
      webRevokeBlobUrl(oldest);
    }
    _webFileNamesByBlobUrl[blobUrl] = name;
  }
  return blobUrl;
}

@JS('window')
external JSObject get _window;

@JS('navigator')
external JSObject get _navigator;

JSFunction? get _notificationCtor {
  if (!_window.has('Notification')) return null;
  final raw = _window['Notification'];
  if (raw.isUndefinedOrNull) return null;
  return raw as JSFunction;
}

Future<Map<String, dynamic>> webOpenUri(String uri) async {
  try {
    _window.callMethod<JSAny?>(
      'open'.toJS,
      uri.toJS,
      '_blank'.toJS,
      'noopener,noreferrer'.toJS,
    );
    return const {'status': 'granted'};
  } catch (e) {
    return {'status': 'error', 'errorMessage': e.toString()};
  }
}

Future<Map<String, dynamic>> webShare({
  String? title,
  String? text,
  String? url,
}) async {
  try {
    if (_navigator.has('share')) {
      final data = JSObject();
      if (title != null && title.isNotEmpty) data['title'] = title.toJS;
      if (text != null && text.isNotEmpty) data['text'] = text.toJS;
      if (url != null && url.isNotEmpty) data['url'] = url.toJS;
      final promise = _navigator.callMethod<JSPromise<JSAny?>>(
        'share'.toJS,
        data,
      );
      await promise.toDart;
      return const {'status': 'granted'};
    }
    final fallback = text ?? url ?? title ?? '';
    if (fallback.isNotEmpty && _navigator.has('clipboard')) {
      final clipboard = _navigator['clipboard'] as JSObject?;
      if (clipboard != null && clipboard.has('writeText')) {
        final promise = clipboard.callMethod<JSPromise<JSAny?>>(
          'writeText'.toJS,
          fallback.toJS,
        );
        await promise.toDart;
        return const {'status': 'granted'};
      }
    }
    return const {
      'status': 'unsupported',
      'errorMessage': 'Web Share and Clipboard APIs are unavailable.',
    };
  } catch (e) {
    final msg = e.toString();
    if (msg.contains('AbortError')) {
      return const {'status': 'cancelled'};
    }
    return {'status': 'error', 'errorMessage': msg};
  }
}

Future<Map<String, dynamic>> webRequestNotificationPermission() async {
  final ctor = _notificationCtor;
  if (ctor == null) {
    return const {
      'status': 'unsupported',
      'errorMessage': 'Web Notifications API is not available in this browser.',
    };
  }
  try {
    final current = (ctor['permission'] as JSString?)?.toDart;
    if (current == 'granted') {
      return const {'status': 'granted', 'value': true};
    }
    final promise = ctor.callMethod<JSPromise<JSString>>(
      'requestPermission'.toJS,
    );
    final result = (await promise.toDart).toDart;
    if (result == 'granted') {
      return const {'status': 'granted', 'value': true};
    } else if (result == 'denied') {
      return const {
        'status': 'denied',
        'value': false,
        'errorMessage': 'Notification permission denied by user.',
      };
    }
    return const {'status': 'cancelled', 'value': false};
  } catch (e) {
    return {'status': 'error', 'errorMessage': e.toString()};
  }
}

String? _resolveWebNotificationIcon(String? icon) {
  if (icon != null && icon.isNotEmpty) {
    final lower = icon.toLowerCase();
    if (lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('/') ||
        lower.startsWith('./') ||
        lower.startsWith('../') ||
        lower.startsWith('data:') ||
        lower.startsWith('blob:') ||
        lower.endsWith('.png') ||
        lower.endsWith('.svg') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.ico')) {
      return icon;
    }
  }
  try {
    final doc = _window['document'] as JSObject?;
    if (doc == null) return null;
    const selectors = <String>[
      'link[rel="apple-touch-icon"]',
      'link[rel~="icon"]',
    ];
    for (final selector in selectors) {
      final link =
          doc.callMethod<JSObject?>('querySelector'.toJS, selector.toJS);
      final href = (link?['href'] as JSString?)?.toDart;
      if (href != null && href.isNotEmpty) {
        return href;
      }
    }
  } catch (_) {}
  return null;
}

Future<Map<String, dynamic>> webSendNotification({
  required String id,
  required String title,
  String? body,
  String? icon,
  required WebNotificationCallback onEvent,
}) async {
  final ctor = _notificationCtor;
  if (ctor == null) {
    return const {
      'status': 'unsupported',
      'errorMessage': 'Web Notifications API is not available in this browser.',
    };
  }
  try {
    var permission = (ctor['permission'] as JSString?)?.toDart;
    if (permission == 'default') {
      final promise = ctor.callMethod<JSPromise<JSString>>(
        'requestPermission'.toJS,
      );
      permission = (await promise.toDart).toDart;
    }
    if (permission != 'granted') {
      return const {
        'status': 'denied',
        'errorMessage': 'Notification permission not granted.',
      };
    }

    final options = JSObject();
    if (body != null && body.isNotEmpty) {
      options['body'] = body.toJS;
    }
    final resolvedIcon = _resolveWebNotificationIcon(icon);
    if (resolvedIcon != null && resolvedIcon.isNotEmpty) {
      options['icon'] = resolvedIcon.toJS;
    }
    options['tag'] = id.toJS;

    final notif = ctor.callAsConstructor<JSObject>(title.toJS, options);
    _activeNotifications[id] = notif;

    notif['onclick'] = (() {
      try {
        _window.callMethod<JSAny?>('focus'.toJS);
      } catch (_) {}
      onEvent(id, '', false);
    }).toJS;

    notif['onclose'] = (() {
      if (identical(_activeNotifications[id], notif)) {
        _activeNotifications.remove(id);
      }
      onEvent(id, '', true);
    }).toJS;

    return const {'status': 'granted'};
  } catch (e) {
    return {'status': 'error', 'errorMessage': e.toString()};
  }
}

Future<Map<String, dynamic>> webWithdrawNotification(String id) async {
  final notif = _activeNotifications.remove(id);
  if (notif != null) {
    try {
      notif.callMethod<JSAny?>('close'.toJS);
    } catch (_) {}
  }
  return const {'status': 'granted'};
}

Future<Map<String, dynamic>> webOpenFiles({
  bool multiple = false,
  bool directory = false,
}) async {
  try {
    final doc = _window['document'] as JSObject?;
    if (doc == null) {
      return const {
        'status': 'unsupported',
        'errorMessage': 'DOM document unavailable.',
      };
    }
    final input = doc.callMethod<JSObject>('createElement'.toJS, 'input'.toJS);
    input['type'] = 'file'.toJS;
    final style = input['style'] as JSObject?;
    if (style != null) {
      style['display'] = 'none'.toJS;
    }
    if (multiple) {
      input['multiple'] = true.toJS;
    }
    if (directory) {
      input['webkitdirectory'] = true.toJS;
    }

    final body = doc['body'] as JSObject?;
    body?.callMethod<JSAny?>('appendChild'.toJS, input);

    final completer = Completer<Map<String, dynamic>>();
    Timer? focusFallbackTimer;
    late final JSFunction onWindowFocus;

    void cleanup() {
      focusFallbackTimer?.cancel();
      focusFallbackTimer = null;
      try {
        _window.callMethod<JSAny?>(
          'removeEventListener'.toJS,
          'focus'.toJS,
          onWindowFocus,
        );
      } catch (_) {}
      try {
        input.callMethod<JSAny?>('remove'.toJS);
      } catch (_) {}
    }

    void finish(Map<String, dynamic> result) {
      if (!completer.isCompleted) {
        cleanup();
        completer.complete(result);
      }
    }

    onWindowFocus = ((JSAny? _) {
      focusFallbackTimer?.cancel();
      focusFallbackTimer = Timer(const Duration(milliseconds: 350), () {
        if (!completer.isCompleted) {
          final files = input['files'] as JSObject?;
          final len = (files?['length'] as JSNumber?)?.toDartInt ?? 0;
          if (len == 0) {
            finish(const {'status': 'cancelled'});
          }
        }
      });
    }).toJS;

    input.callMethod<JSAny?>(
      'addEventListener'.toJS,
      'change'.toJS,
      ((JSAny? _) {
        try {
          final files = input['files'] as JSObject?;
          final len = (files?['length'] as JSNumber?)?.toDartInt ?? 0;
          if (files == null || len == 0) {
            finish(const {'status': 'cancelled'});
            return;
          }
          final urls = <String>[];
          for (int i = 0; i < len; i++) {
            final file = files.callMethod<JSObject?>('item'.toJS, i.toJS);
            if (file != null) {
              final blobUrl = webRegisterBlobFile(file);
              if (blobUrl != null) {
                urls.add(blobUrl);
              }
            }
          }
          finish({'status': 'granted', 'value': urls});
        } catch (e) {
          finish({'status': 'error', 'errorMessage': e.toString()});
        }
      }).toJS,
    );

    input.callMethod<JSAny?>(
      'addEventListener'.toJS,
      'cancel'.toJS,
      ((JSAny? _) => finish(const {'status': 'cancelled'})).toJS,
    );

    _window.callMethod<JSAny?>(
      'addEventListener'.toJS,
      'focus'.toJS,
      onWindowFocus,
    );

    input.callMethod<JSAny?>('click'.toJS);
    return await completer.future;
  } catch (e) {
    return {'status': 'error', 'errorMessage': e.toString()};
  }
}

Future<Map<String, dynamic>> webSaveFileBytes({
  required String fileName,
  required List<int> bytes,
  String mimeType = 'application/octet-stream',
}) async {
  try {
    final doc = _window['document'] as JSObject?;
    final urlApi = _window['URL'] as JSObject?;
    final blobCtor = _window['Blob'] as JSFunction?;
    if (doc == null || urlApi == null || blobCtor == null) {
      return const {
        'status': 'unsupported',
        'errorMessage': 'Browser download APIs are unavailable.',
      };
    }
    final data = Uint8List.fromList(bytes).toJS;
    final parts = <JSAny?>[data].toJS;
    final opts = JSObject();
    opts['type'] = mimeType.toJS;
    final blob = blobCtor.callAsConstructor<JSObject>(parts, opts);
    final blobUrl =
        urlApi.callMethod<JSString>('createObjectURL'.toJS, blob).toDart;

    final anchor = doc.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
    anchor['href'] = blobUrl.toJS;
    anchor['download'] = fileName.toJS;
    anchor.callMethod<JSAny?>('click'.toJS);

    Future<void>.delayed(const Duration(seconds: 1), () {
      try {
        urlApi.callMethod<JSAny?>('revokeObjectURL'.toJS, blobUrl.toJS);
      } catch (_) {}
    });

    return {'status': 'granted', 'value': fileName};
  } catch (e) {
    return {'status': 'error', 'errorMessage': e.toString()};
  }
}

Future<String?> webReadBlobAsText(
  String blobUrl, {
  bool revokeAfterRead = true,
}) async {
  try {
    final fetchPromise =
        _window.callMethod<JSPromise<JSObject>>('fetch'.toJS, blobUrl.toJS);
    final response = await fetchPromise.toDart;
    final textPromise = response.callMethod<JSPromise<JSString>>('text'.toJS);
    final jsText = await textPromise.toDart;
    return jsText.toDart;
  } catch (_) {
    return null;
  } finally {
    if (revokeAfterRead) {
      webRevokeBlobUrl(blobUrl);
    }
  }
}
