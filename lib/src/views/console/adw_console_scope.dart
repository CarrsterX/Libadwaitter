import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_console_config.dart';
import 'adw_console_controller.dart';

/// [InheritedWidget] providing [AdwConsoleController], [AdwConsoleConfig], and
/// window/close callbacks to atomic console sub-widgets.
class AdwConsoleScope extends InheritedWidget {
  final AdwConsoleController controller;
  final AdwConsoleConfig config;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;

  const AdwConsoleScope({
    super.key,
    required this.controller,
    required this.config,
    this.windowHandle,
    this.onClose,
    required super.child,
  });

  /// Returns the nearest [AdwConsoleScope] ancestor, or throws if missing.
  static AdwConsoleScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null, 'No AdwConsoleScope found in widget tree.');
    return scope!;
  }

  /// Returns the nearest [AdwConsoleScope] ancestor, or `null` if absent.
  static AdwConsoleScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdwConsoleScope>();
  }

  @override
  bool updateShouldNotify(covariant AdwConsoleScope oldWidget) {
    return controller != oldWidget.controller ||
        config != oldWidget.config ||
        windowHandle != oldWidget.windowHandle ||
        onClose != oldWidget.onClose;
  }
}
