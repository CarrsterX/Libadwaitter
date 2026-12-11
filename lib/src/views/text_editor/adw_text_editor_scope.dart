import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_text_editor_config.dart';
import 'adw_text_editor_controller.dart';

/// Inherited scope exposing [AdwTextEditorController] and [AdwTextEditorConfig].
class AdwTextEditorScope extends InheritedNotifier<AdwTextEditorController> {
  final AdwTextEditorController controller;
  final AdwTextEditorConfig config;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;

  const AdwTextEditorScope({
    super.key,
    required this.controller,
    required this.config,
    this.windowHandle,
    this.onClose,
    required super.child,
  }) : super(notifier: controller);

  static AdwTextEditorScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdwTextEditorScope>();
  }

  static AdwTextEditorScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null, 'No AdwTextEditorScope found in context.');
    return scope!;
  }

  @override
  bool updateShouldNotify(covariant AdwTextEditorScope oldWidget) {
    return controller != oldWidget.controller ||
        config != oldWidget.config ||
        windowHandle != oldWidget.windowHandle ||
        onClose != oldWidget.onClose;
  }
}
