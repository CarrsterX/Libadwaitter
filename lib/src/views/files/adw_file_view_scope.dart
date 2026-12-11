import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_file_view_config.dart';
import 'adw_file_view_controller.dart';

/// [InheritedWidget] providing [AdwFileViewController], [AdwFileViewConfig], and
/// window/close callbacks to atomic file-view sub-widgets.
class AdwFileViewScope extends InheritedWidget {
  final AdwFileViewController controller;
  final AdwFileViewConfig config;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;

  const AdwFileViewScope({
    super.key,
    required this.controller,
    required this.config,
    this.windowHandle,
    this.onClose,
    required super.child,
  });

  /// Returns the nearest [AdwFileViewScope] ancestor, or throws if missing.
  static AdwFileViewScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null, 'No AdwFileViewScope found in widget tree.');
    return scope!;
  }

  /// Returns the nearest [AdwFileViewScope] ancestor, or `null` if absent.
  static AdwFileViewScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdwFileViewScope>();
  }

  @override
  bool updateShouldNotify(covariant AdwFileViewScope oldWidget) {
    return controller != oldWidget.controller ||
        config != oldWidget.config ||
        windowHandle != oldWidget.windowHandle ||
        onClose != oldWidget.onClose;
  }
}
