import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' show FlutterView;

import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_native_window_controller.dart';

AdwNativeWindowingDelegate? createAdwNativeWindowingDelegate() =>
    AdwNativeDesktopWindowingDelegate();

int _nextPendingViewId = -100000;

FlutterView? _lookupFlutterView(int viewId) {
  if (viewId <= 0) return null;
  return WidgetsBinding.instance.platformDispatcher.view(id: viewId);
}

class _AdwNativeSubWindowImpl implements AdwNativeSubWindow {
  _AdwNativeSubWindowImpl({
    required this.tempId,
    required String title,
  }) : _title = title;

  final int tempId;
  int? _nativeViewId;
  String _title;
  bool _destroyed = false;
  bool _pendingActivate = false;
  bool _hasPendingTitle = false;

  @override
  int get viewId => _nativeViewId ?? tempId;

  @override
  String get title => _title;

  @override
  bool get isDestroyed => _destroyed;

  @override
  bool get isReady =>
      !_destroyed &&
      _nativeViewId != null &&
      _lookupFlutterView(_nativeViewId!) != null;

  void attachNativeViewId(int viewId) {
    if (_destroyed) {
      unawaited(AdwNativeWindowController.destroySubWindow(viewId));
      return;
    }
    _nativeViewId = viewId;
    if (_hasPendingTitle) {
      _hasPendingTitle = false;
      unawaited(AdwNativeWindowController.setSubWindowTitle(viewId, _title));
    }
    if (_pendingActivate) {
      _pendingActivate = false;
      unawaited(AdwNativeWindowController.activateSubWindow(viewId));
    }
  }

  @override
  void setTitle(String title) {
    _title = title;
    final vid = _nativeViewId;
    if (_destroyed) return;
    if (vid != null) {
      unawaited(AdwNativeWindowController.setSubWindowTitle(vid, title));
    } else {
      _hasPendingTitle = true;
    }
  }

  @override
  void activate() {
    if (_destroyed) return;
    final vid = _nativeViewId;
    if (vid != null) {
      unawaited(AdwNativeWindowController.activateSubWindow(vid));
    } else {
      _pendingActivate = true;
    }
  }

  @override
  void destroy() {
    if (_destroyed) return;
    _destroyed = true;
    final vid = _nativeViewId;
    if (vid != null) {
      unawaited(AdwNativeWindowController.destroySubWindow(vid));
    }
  }

  @override
  Widget buildView({required Key key, required Widget child}) {
    final vid = _nativeViewId;
    final flutterView = vid != null ? _lookupFlutterView(vid) : null;
    if (flutterView == null) {
      throw StateError('FlutterView $vid is not available yet.');
    }
    return View(
      key: key,
      view: flutterView,
      child: child,
    );
  }
}

class _AdwNativePopupHandleImpl implements AdwNativePopupHandle {
  _AdwNativePopupHandleImpl({required this.tempId});

  final int tempId;
  int? _nativeViewId;
  bool _destroyed = false;

  @override
  int get viewId => _nativeViewId ?? tempId;

  @override
  bool get isDestroyed => _destroyed;

  @override
  bool get isReady =>
      !_destroyed &&
      _nativeViewId != null &&
      _lookupFlutterView(_nativeViewId!) != null;

  void attachNativeViewId(int viewId) {
    if (_destroyed) {
      unawaited(AdwNativeWindowController.destroyPopupWindow(viewId));
      return;
    }
    _nativeViewId = viewId;
  }

  @override
  void destroy() {
    if (_destroyed) return;
    _destroyed = true;
    final vid = _nativeViewId;
    if (vid != null) {
      unawaited(AdwNativeWindowController.destroyPopupWindow(vid));
    }
  }

  @override
  Widget buildView({required Key key, required Widget child}) {
    final vid = _nativeViewId;
    final flutterView = vid != null ? _lookupFlutterView(vid) : null;
    if (flutterView == null) {
      throw StateError('Popup FlutterView $vid is not available yet.');
    }
    return View(
      key: key,
      view: flutterView,
      child: child,
    );
  }
}

/// Native Linux (GTK3) and Windows (Win32) multi-window and popup windowing
/// delegate backed strictly by `libadwaitter/window` and public Flutter
/// multi-view APIs (`PlatformDispatcher.view`, `View`).
///
/// Contains **zero** imports of private `package:flutter/src/...` APIs and
/// never transfers raw native window/view pointers across platform channels.
///
/// Registered automatically by `LibadwaitterDartPlugin.registerWith()`.
class AdwNativeDesktopWindowingDelegate implements AdwNativeWindowingDelegate {
  bool _windowsEngineAvailable = false;
  bool _windowsEngineChecked = false;

  @override
  bool get isNativeLinuxSupported => Platform.isLinux;

  @override
  bool get isNativeWindowsSupported =>
      Platform.isWindows && _windowsEngineAvailable;

  @override
  bool get isRootWindowRegistered =>
      Platform.isLinux || (Platform.isWindows && _windowsEngineAvailable);

  @override
  void ensureInitialized() {
    if (Platform.isWindows && !_windowsEngineChecked) {
      _windowsEngineChecked = true;
      unawaited(
        AdwNativeWindowController.hasWindowsEngine().then((available) {
          _windowsEngineAvailable = available;
          if (available) {
            AdwSubWindowManager.instance.notifyNativeViewReady();
          }
        }),
      );
    }
  }

  @override
  Future<bool> ensureRootWindowRegistered() async {
    if (Platform.isLinux) return true;
    if (Platform.isWindows) {
      if (!_windowsEngineChecked) {
        _windowsEngineChecked = true;
        _windowsEngineAvailable =
            await AdwNativeWindowController.hasWindowsEngine();
      }
      return _windowsEngineAvailable;
    }
    return false;
  }

  @override
  ({AdwNativeSubWindow window, AdwWindowController controller})?
      createSubWindow({
    required Size size,
    required BoxConstraints? constraints,
    required String title,
    required int? parentViewId,
    required AdwWindowPosition initialPosition,
    required Offset? position,
    required VoidCallback onClosedBySystem,
    required VoidCallback onCloseRequested,
  }) {
    if (!isNativeLinuxSupported && !isNativeWindowsSupported) {
      return null;
    }

    final tempId = _nextPendingViewId--;
    final nativeWindow = _AdwNativeSubWindowImpl(
      tempId: tempId,
      title: title,
    );
    final adwController = AdwNativeWindowController(
      viewId: tempId,
      onCloseOverride: onCloseRequested,
    );

    unawaited(
      AdwNativeWindowController.createSubWindow(
        size: size,
        constraints: constraints,
        title: title,
        parentViewId: parentViewId,
        initialPosition: initialPosition.name,
        position: position,
      ).then((viewId) {
        if (viewId == null || viewId <= 0) {
          if (!nativeWindow.isDestroyed) {
            onClosedBySystem();
          }
          return;
        }
        if (nativeWindow.isDestroyed) {
          unawaited(AdwNativeWindowController.destroySubWindow(viewId));
          return;
        }
        AdwNativeWindowController.registerSubWindowCallbacks(
          viewId: viewId,
          onCloseRequested: onCloseRequested,
          onDestroyed: onClosedBySystem,
        );
        nativeWindow.attachNativeViewId(viewId);
        AdwNativeWindowController.rebindControllerViewId(
          adwController,
          viewId,
        );
        // Trigger a rebuild of ViewCollection now that FlutterView exists.
        AdwSubWindowManager.instance.notifyNativeViewReady();
      }),
    );

    return (
      window: nativeWindow,
      controller: adwController,
    );
  }

  @override
  ({AdwNativePopupHandle handle, VoidCallback disposePlacement})?
      createPopupWindow({
    required BuildContext context,
    required Rect anchorRect,
    required AdwPopoverAnchor parentAnchor,
    required AdwPopoverAnchor childAnchor,
    required Offset offset,
    required BoxConstraints constraints,
    required VoidCallback onDestroyed,
    required AdwNativePopupPlacementCallback onPlacementChanged,
  }) {
    if (!isNativeLinuxSupported && !isNativeWindowsSupported) return null;
    final parentViewId = View.maybeOf(context)?.viewId ?? 0;
    final tempId = _nextPendingViewId--;
    final popupHandle = _AdwNativePopupHandleImpl(tempId: tempId);
    bool disposed = false;

    unawaited(
      AdwNativeWindowController.createPopupWindow(
        parentViewId: parentViewId,
        anchorRect: anchorRect,
        parentAnchor: parentAnchor.name,
        childAnchor: childAnchor.name,
        offset: offset,
        constraints: constraints,
      ).then((viewId) {
        if (disposed || popupHandle.isDestroyed) {
          if (viewId != null && viewId > 0) {
            unawaited(AdwNativeWindowController.destroyPopupWindow(viewId));
          }
          return;
        }
        if (viewId == null || viewId <= 0) {
          onDestroyed();
          return;
        }
        AdwNativeWindowController.registerPopupCallbacks(
          viewId: viewId,
          onDestroyed: onDestroyed,
          onPlacementChanged: (
            double offsetX,
            double offsetY,
            double parentOriginX,
            double parentOriginY,
          ) {
            if (disposed) return;
            onPlacementChanged(
              offsetFromParent: Offset(offsetX, offsetY),
              parentViewOrigin: Offset(parentOriginX, parentOriginY),
            );
          },
        );
        popupHandle.attachNativeViewId(viewId);
        // Trigger a rebuild of ViewCollection now that FlutterView exists.
        AdwSubWindowManager.instance.notifyNativeViewReady();
      }),
    );

    return (
      handle: popupHandle,
      disposePlacement: () {
        disposed = true;
      },
    );
  }
}
