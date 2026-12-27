import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'adw_portal_web.dart';

typedef WebDropCallback = void Function({
  required String type,
  required double x,
  required double y,
  List<String> files,
  String? text,
});

@JS('window')
external JSObject get _window;

bool _registered = false;
int _dragDepth = 0;

bool _hasExternalPayload(JSObject event) {
  final dt = event['dataTransfer'] as JSObject?;
  if (dt == null) return false;
  final types = dt['types'] as JSObject?;
  if (types == null) return false;
  final len = (types['length'] as JSNumber?)?.toDartInt ?? 0;
  for (var i = 0; i < len; i++) {
    final entry = (types[i.toString()] as JSString?)?.toDart;
    if (entry == 'Files' || entry == 'text/uri-list' || entry == 'text/plain') {
      return true;
    }
  }
  return false;
}

void webDndRegister(WebDropCallback onEvent) {
  if (_registered) return;
  _registered = true;

  _window.callMethod<JSAny?>(
    'addEventListener'.toJS,
    'dragenter'.toJS,
    ((JSObject event) {
      if (!_hasExternalPayload(event)) return;
      event.callMethod<JSAny?>('preventDefault'.toJS);
      final wasZero = _dragDepth == 0;
      _dragDepth++;
      if (wasZero) {
        final x = (event['clientX'] as JSNumber?)?.toDartDouble ?? 0.0;
        final y = (event['clientY'] as JSNumber?)?.toDartDouble ?? 0.0;
        onEvent(type: 'enter', x: x, y: y);
      }
    }).toJS,
  );

  _window.callMethod<JSAny?>(
    'addEventListener'.toJS,
    'dragover'.toJS,
    ((JSObject event) {
      if (!_hasExternalPayload(event)) return;
      event.callMethod<JSAny?>('preventDefault'.toJS);
      final x = (event['clientX'] as JSNumber?)?.toDartDouble ?? 0.0;
      final y = (event['clientY'] as JSNumber?)?.toDartDouble ?? 0.0;
      onEvent(type: 'update', x: x, y: y);
    }).toJS,
  );

  _window.callMethod<JSAny?>(
    'addEventListener'.toJS,
    'dragleave'.toJS,
    ((JSObject event) {
      if (_dragDepth > 0) _dragDepth--;
      final related = event['relatedTarget'];
      if (_dragDepth == 0 || related.isUndefinedOrNull) {
        _dragDepth = 0;
        onEvent(type: 'leave', x: 0.0, y: 0.0);
      }
    }).toJS,
  );

  _window.callMethod<JSAny?>(
    'addEventListener'.toJS,
    'drop'.toJS,
    ((JSObject event) {
      if (!_hasExternalPayload(event)) return;
      event.callMethod<JSAny?>('preventDefault'.toJS);
      _dragDepth = 0;
      final x = (event['clientX'] as JSNumber?)?.toDartDouble ?? 0.0;
      final y = (event['clientY'] as JSNumber?)?.toDartDouble ?? 0.0;

      final files = <String>[];
      String? text;

      final dt = event['dataTransfer'] as JSObject?;
      if (dt != null) {
        final fileList = dt['files'] as JSObject?;
        final len = (fileList?['length'] as JSNumber?)?.toDartInt ?? 0;
        for (var i = 0; i < len; i++) {
          final file = fileList?.callMethod<JSObject?>('item'.toJS, i.toJS);
          if (file != null) {
            final blobUrl = webRegisterBlobFile(file);
            if (blobUrl != null) {
              files.add(blobUrl);
            }
          }
        }
        try {
          final rawText = dt
              .callMethod<JSString?>('getData'.toJS, 'text/plain'.toJS)
              ?.toDart;
          if (rawText != null && rawText.isNotEmpty) {
            text = rawText;
          }
        } catch (_) {}
      }

      onEvent(
        type: 'drop',
        x: x,
        y: y,
        files: files,
        text: text,
      );
    }).toJS,
  );
}
