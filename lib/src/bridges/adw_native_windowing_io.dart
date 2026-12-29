// ignore_for_file: invalid_use_of_internal_member, invalid_use_of_protected_member, implementation_imports

import 'dart:ffi' as ffi;
import 'dart:io' show Platform;
import 'dart:ui' show Display, FlutterView;

import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/src/foundation/_features.dart' as flutter_features;
import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/src/widgets/_window_linux.dart';
import 'package:flutter/src/widgets/_window_positioner.dart';
import 'package:flutter/src/widgets/_window_win32.dart';
import 'package:flutter/widgets.dart';

import 'adw_native_window_controller.dart';

typedef _BeginSubWindowCreateNative = ffi.Void Function(
  ffi.Int64 parentViewId,
  ffi.Int32 initialPosition,
  ffi.Bool hasCustomPos,
  ffi.Double customX,
  ffi.Double customY,
  ffi.Double requestedWidth,
  ffi.Double requestedHeight,
);
typedef _BeginSubWindowCreateDart = void Function(
  int parentViewId,
  int initialPosition,
  bool hasCustomPos,
  double customX,
  double customY,
  double requestedWidth,
  double requestedHeight,
);
typedef _EndSubWindowCreateNative = ffi.Void Function();
typedef _EndSubWindowCreateDart = void Function();

class _Win32SubWindowPlacementHook {
  _Win32SubWindowPlacementHook._();

  static bool _attemptedLoad = false;
  static _BeginSubWindowCreateDart? _begin;
  static _EndSubWindowCreateDart? _end;

  static void _ensureLoaded() {
    if (_attemptedLoad) return;
    _attemptedLoad = true;
    try {
      final lib = ffi.DynamicLibrary.open('libadwaitter_plugin.dll');
      _begin = lib.lookupFunction<_BeginSubWindowCreateNative,
          _BeginSubWindowCreateDart>('LibadwaitterBeginSubWindowCreate');
      _end = lib.lookupFunction<_EndSubWindowCreateNative,
          _EndSubWindowCreateDart>('LibadwaitterEndSubWindowCreate');
    } catch (_) {
      _begin = null;
      _end = null;
    }
  }

  static int _positionCode(AdwWindowPosition position) {
    return switch (position) {
      AdwWindowPosition.centerOnParent => 0,
      AdwWindowPosition.centerOnScreen => 1,
      AdwWindowPosition.systemDefault => 2,
      AdwWindowPosition.custom => 3,
    };
  }

  static void begin({
    required int? parentViewId,
    required AdwWindowPosition initialPosition,
    required Offset? position,
    required Size size,
  }) {
    _ensureLoaded();
    final beginFn = _begin;
    if (beginFn == null) return;
    beginFn(
      parentViewId ?? 0,
      _positionCode(initialPosition),
      position != null,
      position?.dx ?? 0.0,
      position?.dy ?? 0.0,
      size.width,
      size.height,
    );
  }

  static void end() {
    final endFn = _end;
    if (endFn == null) return;
    endFn();
  }
}

AdwNativeWindowingDelegate? createAdwNativeWindowingDelegate() =>
    AdwNativeDesktopWindowingDelegate();

WindowPositionerAnchor _toWindowPositionerAnchor(AdwPopoverAnchor anchor) {
  return switch (anchor) {
    AdwPopoverAnchor.topLeft => WindowPositionerAnchor.topLeft,
    AdwPopoverAnchor.top => WindowPositionerAnchor.top,
    AdwPopoverAnchor.topRight => WindowPositionerAnchor.topRight,
    AdwPopoverAnchor.left => WindowPositionerAnchor.left,
    AdwPopoverAnchor.center => WindowPositionerAnchor.center,
    AdwPopoverAnchor.right => WindowPositionerAnchor.right,
    AdwPopoverAnchor.bottomLeft => WindowPositionerAnchor.bottomLeft,
    AdwPopoverAnchor.bottom => WindowPositionerAnchor.bottom,
    AdwPopoverAnchor.bottomRight => WindowPositionerAnchor.bottomRight,
  };
}

class _AdwNativeSubWindowImpl implements AdwNativeSubWindow {
  final WindowController controller;

  _AdwNativeSubWindowImpl(this.controller);

  @override
  int get viewId => controller.rootView.viewId;

  @override
  String get title => controller.isDestroyed ? '' : controller.title;

  @override
  bool get isDestroyed => controller.isDestroyed;

  @override
  void setTitle(String title) => controller.setTitle(title);

  @override
  void activate() => controller.activate();

  @override
  void destroy() => controller.destroy();

  @override
  Widget buildView({required Key key, required Widget child}) {
    return Window(
      key: key,
      controller: controller,
      child: child,
    );
  }
}

class _AdwNativePopupHandleImpl implements AdwNativePopupHandle {
  final PopupWindowController controller;

  _AdwNativePopupHandleImpl(this.controller);

  @override
  int get viewId => controller.rootView.viewId;

  @override
  bool get isDestroyed => controller.isDestroyed;

  @override
  void destroy() => controller.destroy();

  @override
  Widget buildView({required Key key, required Widget child}) {
    return PopupWindow(
      key: key,
      controller: controller,
      child: child,
    );
  }
}

class _AdwSubWindowDelegate with WindowControllerDelegate {
  final VoidCallback onCloseRequestedCallback;
  final VoidCallback onDestroyedCallback;

  _AdwSubWindowDelegate({
    required this.onCloseRequestedCallback,
    required this.onDestroyedCallback,
  });

  @override
  void onWindowCloseRequested(WindowController controller) {
    onCloseRequestedCallback();
  }

  @override
  void onWindowDestroyed() {
    onDestroyedCallback();
  }
}

class _AdwPopupWindowDelegate with PopupWindowControllerDelegate {
  final VoidCallback onDestroyedCallback;

  _AdwPopupWindowDelegate({required this.onDestroyedCallback});

  @override
  void onWindowDestroyed() {
    onDestroyedCallback();
  }
}

class _RootWindowController extends WindowController {
  _RootWindowController(FlutterView view) : super.empty() {
    rootView = view;
  }

  @override
  void activate() {}

  @override
  Size get contentSize => rootView.physicalSize / rootView.devicePixelRatio;

  @override
  void destroy() {}

  @override
  bool get isActivated => true;

  @override
  bool get isDestroyed => false;

  @override
  bool get isFullscreen => false;

  @override
  bool get isMaximized => false;

  @override
  bool get isMinimized => false;

  @override
  void setConstraints(BoxConstraints constraints) {}

  @override
  void setFullscreen(bool fullscreen, {Display? display}) {}

  @override
  void setMaximized(bool maximized) {}

  @override
  void setMinimized(bool minimized) {}

  @override
  void setSize(Size size) {}

  @override
  void setTitle(String title) {}

  @override
  String get title => '';
}

/// Native Linux (GTK3) and Windows (Win32) multi-window and popup windowing
/// delegate backed by Flutter Desktop's experimental windowing API.
///
/// Registered automatically by `LibadwaitterDartPlugin.registerWith()`.
class AdwNativeDesktopWindowingDelegate implements AdwNativeWindowingDelegate {
  _RootWindowController? _rootWindowController;
  Future<bool>? _rootRegistrationFuture;
  bool _rootWindowRegistered = false;

  @override
  bool get isNativeLinuxSupported =>
      Platform.isLinux &&
      WidgetsBinding.instance.platformDispatcher.engineId != null;

  @override
  bool get isNativeWindowsSupported =>
      Platform.isWindows &&
      WidgetsBinding.instance.platformDispatcher.engineId != null;

  @override
  bool get isRootWindowRegistered => _rootWindowRegistered;

  @override
  void ensureInitialized() {
    flutter_features.isWindowingEnabled = true;
    final binding = WidgetsBinding.instance;
    if (Platform.isLinux) {
      if (binding.windowingOwner is! WindowingOwnerLinux) {
        binding.windowingOwner = createDefaultWindowingOwner();
      }
    } else if (Platform.isWindows) {
      if (binding.windowingOwner is! WindowingOwnerWin32) {
        binding.windowingOwner = createDefaultWindowingOwner();
      }
    }
    _ensureRootController();
    if (isNativeLinuxSupported) {
      ensureRootWindowRegistered();
    }
  }

  void _ensureRootController() {
    final implicitView =
        WidgetsBinding.instance.platformDispatcher.implicitView;
    if (implicitView != null && _rootWindowController == null) {
      _rootWindowController = _RootWindowController(implicitView);
    }
  }

  @override
  Future<bool> ensureRootWindowRegistered() async {
    if (!isNativeLinuxSupported) return false;
    if (_rootWindowRegistered) return true;
    if (_rootRegistrationFuture != null) {
      return _rootRegistrationFuture!;
    }
    _rootRegistrationFuture = () async {
      try {
        final handles =
            await AdwNativeWindowController.getWindowHandles(viewId: 0);
        if (handles == null) return false;
        final owner = WidgetsBinding.instance.windowingOwner;
        if (owner is! WindowingOwnerLinux) return false;
        final winPtr = ffi.Pointer<ffi.Void>.fromAddress(handles.windowHandle);
        final viewPtr = ffi.Pointer<ffi.Void>.fromAddress(handles.viewHandle);
        owner.registrar.register(
          viewId: 0,
          windowHandle: winPtr,
          viewHandle: viewPtr,
        );
        final implicitViewId =
            WidgetsBinding.instance.platformDispatcher.implicitView?.viewId;
        if (implicitViewId != null && implicitViewId != 0) {
          owner.registrar.register(
            viewId: implicitViewId,
            windowHandle: winPtr,
            viewHandle: viewPtr,
          );
        }
        _rootWindowRegistered = true;
        return true;
      } catch (_) {
        return false;
      }
    }();
    try {
      final result = await _rootRegistrationFuture!;
      if (!result) {
        _rootRegistrationFuture = null;
      }
      return result;
    } catch (_) {
      _rootRegistrationFuture = null;
      return false;
    }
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
    final binding = WidgetsBinding.instance;
    final delegate = _AdwSubWindowDelegate(
      onCloseRequestedCallback: onCloseRequested,
      onDestroyedCallback: onClosedBySystem,
    );

    WindowController? subController;
    try {
      if (isNativeLinuxSupported) {
        final owner = binding.windowingOwner;
        if (owner is! WindowingOwnerLinux) return null;
        final linuxController = WindowControllerLinux(
          owner: owner,
          delegate: delegate,
          size: size,
          constraints: constraints,
          title: title,
          decorated: false,
        );
        subController = linuxController;
        owner.registrar.register(
          viewId: linuxController.rootView.viewId,
          windowHandle: linuxController.windowHandle.cast(),
          viewHandle: linuxController.flutterViewHandle.cast(),
        );
        linuxController.setAppPaintable(true);
        linuxController.setBackgroundColor(const Color(0x00000000));
        AdwNativeWindowController.attachSubWindow(
          windowHandle: linuxController.windowHandle.address,
          viewHandle: linuxController.flutterViewHandle.address,
          viewId: linuxController.rootView.viewId,
          parentViewId: parentViewId,
          initialPosition: initialPosition.name,
          position: position,
        );
      } else if (isNativeWindowsSupported) {
        final owner = binding.windowingOwner;
        if (owner is! WindowingOwnerWin32) return null;
        _Win32SubWindowPlacementHook.begin(
          parentViewId: parentViewId,
          initialPosition: initialPosition,
          position: position,
          size: size,
        );
        final WindowControllerWin32 winController;
        try {
          winController = WindowControllerWin32(
            owner: owner,
            delegate: delegate,
            size: size,
            constraints: constraints,
            title: title,
            resizable: true,
          );
        } finally {
          _Win32SubWindowPlacementHook.end();
        }
        subController = winController;
        AdwNativeWindowController.attachSubWindow(
          windowHandle: winController.windowHandle.address,
          viewHandle: 0,
          viewId: winController.rootView.viewId,
          parentViewId: parentViewId,
          initialPosition: initialPosition.name,
          position: position,
        );
      }

      if (subController == null) return null;

      final adwController = AdwNativeWindowController(
        viewId: subController.rootView.viewId,
        onCloseOverride: onCloseRequested,
      );
      return (
        window: _AdwNativeSubWindowImpl(subController),
        controller: adwController,
      );
    } catch (_) {
      if (subController != null && !subController.isDestroyed) {
        try {
          subController.destroy();
        } catch (_) {}
      }
      rethrow;
    }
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
    if (!isNativeLinuxSupported) return null;
    ensureInitialized();
    final parentController =
        WindowScope.maybeOf(context) ?? _rootWindowController;
    if (parentController == null) return null;
    if (!_rootWindowRegistered && parentController.rootView.viewId == 0) {
      return null;
    }

    final positioner = WindowPositioner(
      parentAnchor: _toWindowPositionerAnchor(parentAnchor),
      childAnchor: _toWindowPositionerAnchor(childAnchor),
      offset: offset,
      constraintAdjustment: const WindowPositionerConstraintAdjustment(
        flipX: true,
        flipY: true,
        slideX: true,
        slideY: true,
      ),
    );

    final popupController = PopupWindowController(
      parent: parentController,
      anchorRect: anchorRect,
      positioner: positioner,
      constraints: constraints,
      delegate: _AdwPopupWindowDelegate(onDestroyedCallback: onDestroyed),
    );

    if (popupController is PopupWindowControllerLinux) {
      popupController.setAppPaintable(true);
      popupController.setBackgroundColor(const Color(0x00000000));
      AdwNativeWindowController.attachPopupWindow(
        windowHandle: popupController.windowHandle.address,
      );
    }

    Offset parentViewOrigin = Offset.zero;
    bool disposed = false;

    void syncPlacement() {
      if (disposed) return;
      onPlacementChanged(
        offsetFromParent: popupController.offsetFromParent,
        parentViewOrigin: parentViewOrigin,
      );
    }

    AdwNativeWindowController.getViewOrigin(
      viewId: parentController.rootView.viewId,
    ).then((origin) {
      if (disposed) return;
      if (origin != parentViewOrigin) {
        parentViewOrigin = origin;
        syncPlacement();
      }
    });

    popupController.addListener(syncPlacement);

    return (
      handle: _AdwNativePopupHandleImpl(popupController),
      disposePlacement: () {
        disposed = true;
        popupController.removeListener(syncPlacement);
      },
    );
  }
}
