import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_console_config.dart';
import 'adw_console_controller.dart';
import 'adw_console_scope.dart';

/// Atomic zoom-out / reset / zoom-in control row for [AdwConsoleView].
///
/// {@category Universal Views}
class AdwConsoleZoomControls extends StatelessWidget {
  final AdwConsoleController? controller;
  final AdwConsoleConfig? config;

  const AdwConsoleZoomControls({
    super.key,
    this.controller,
    this.config,
  });

  @override
  Widget build(BuildContext context) {
    final scope = AdwConsoleScope.maybeOf(context);
    final effectiveController = controller ?? scope?.controller;
    final effectiveConfig = config ?? scope?.config ?? const AdwConsoleConfig();
    assert(
      effectiveController != null,
      'AdwConsoleZoomControls requires an AdwConsoleScope or explicit controller.',
    );
    final ctrl = effectiveController!;

    return ValueListenableBuilder<int>(
      valueListenable: ctrl.zoomNotifier,
      builder: (context, zoom, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            AdwButton.flat(
              width: 34,
              height: 30,
              padding: EdgeInsets.zero,
              onPressed:
                  zoom > effectiveConfig.minZoomPercent ? ctrl.zoomOut : null,
              child: effectiveConfig.icons.resolveZoomOut(context),
            ),
            AdwButton.flat(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              onPressed: ctrl.resetZoom,
              child: Text('$zoom%'),
            ),
            AdwButton.flat(
              width: 34,
              height: 30,
              padding: EdgeInsets.zero,
              onPressed:
                  zoom < effectiveConfig.maxZoomPercent ? ctrl.zoomIn : null,
              child: effectiveConfig.icons.resolveZoomIn(context),
            ),
          ],
        ),
      ),
    );
  }
}
