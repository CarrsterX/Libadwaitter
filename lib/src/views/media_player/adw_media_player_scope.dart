import 'package:flutter/widgets.dart';

import 'adw_media_player_config.dart';
import 'adw_media_player_controller.dart';

/// Inherited scope exposing [AdwMediaPlayerController] and [AdwMediaPlayerConfig].
class AdwMediaPlayerScope extends InheritedNotifier<AdwMediaPlayerController> {
  final AdwMediaPlayerController controller;
  final AdwMediaPlayerConfig config;
  final VoidCallback? onClose;

  const AdwMediaPlayerScope({
    super.key,
    required this.controller,
    required this.config,
    this.onClose,
    required super.child,
  }) : super(notifier: controller);

  static AdwMediaPlayerScope of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<AdwMediaPlayerScope>();
    assert(scope != null, 'No AdwMediaPlayerScope found in context.');
    return scope!;
  }

  static AdwMediaPlayerScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdwMediaPlayerScope>();
  }

  @override
  bool updateShouldNotify(covariant AdwMediaPlayerScope oldWidget) {
    return controller != oldWidget.controller ||
        config != oldWidget.config ||
        onClose != oldWidget.onClose;
  }
}
