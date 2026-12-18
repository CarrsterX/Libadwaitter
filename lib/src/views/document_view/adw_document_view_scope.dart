import 'package:flutter/widgets.dart';

import 'adw_document_view_config.dart';
import 'adw_document_view_controller.dart';

/// Inherited scope exposing [AdwDocumentViewController] and
/// [AdwDocumentViewConfig] to descendant document atoms.
class AdwDocumentViewScope
    extends InheritedNotifier<AdwDocumentViewController> {
  final AdwDocumentViewConfig config;

  const AdwDocumentViewScope({
    super.key,
    required AdwDocumentViewController controller,
    required this.config,
    required super.child,
  }) : super(notifier: controller);

  AdwDocumentViewController get controller => notifier!;

  static AdwDocumentViewScope of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<AdwDocumentViewScope>();
    assert(scope != null, 'No AdwDocumentViewScope found in context');
    return scope!;
  }

  static AdwDocumentViewScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdwDocumentViewScope>();
  }

  @override
  bool updateShouldNotify(covariant AdwDocumentViewScope oldWidget) {
    return super.updateShouldNotify(oldWidget) || oldWidget.config != config;
  }
}
