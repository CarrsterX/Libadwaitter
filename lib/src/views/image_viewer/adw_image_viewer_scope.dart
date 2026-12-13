import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_image_viewer_config.dart';
import 'adw_image_viewer_controller.dart';

/// Inherited scope exposing [AdwImageViewerController] and [AdwImageViewerConfig].
class AdwImageViewerScope extends InheritedNotifier<AdwImageViewerController> {
  final AdwImageViewerController controller;
  final AdwImageViewerConfig config;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;

  const AdwImageViewerScope({
    super.key,
    required this.controller,
    required this.config,
    this.windowHandle,
    this.onClose,
    required super.child,
  }) : super(notifier: controller);

  static AdwImageViewerScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdwImageViewerScope>();
  }

  static AdwImageViewerScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null, 'No AdwImageViewerScope found in context.');
    return scope!;
  }

  @override
  bool updateShouldNotify(covariant AdwImageViewerScope oldWidget) {
    return controller != oldWidget.controller ||
        config != oldWidget.config ||
        windowHandle != oldWidget.windowHandle ||
        onClose != oldWidget.onClose;
  }
}
