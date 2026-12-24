import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_console_config.dart';
import 'adw_console_controller.dart';
import 'adw_console_menu_button.dart';
import 'adw_console_scope.dart';

/// Atomic header bar for [AdwConsoleView] showing back/close navigation,
/// dynamic terminal title/subtitle, restart action on exit, and primary menu.
///
/// {@category Universal Views}
class AdwConsoleHeaderBar extends StatelessWidget {
  final AdwConsoleController? controller;
  final AdwConsoleConfig? config;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;
  final Widget? title;
  final List<Widget> extraStartActions;
  final List<Widget> extraEndActions;

  const AdwConsoleHeaderBar({
    super.key,
    this.controller,
    this.config,
    this.windowHandle,
    this.onClose,
    this.title,
    this.extraStartActions = const [],
    this.extraEndActions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final scope = AdwConsoleScope.maybeOf(context);
    final effectiveController = controller ?? scope!.controller;
    final effectiveConfig = config ?? scope?.config ?? const AdwConsoleConfig();
    final effectiveWindowHandle = windowHandle ?? scope?.windowHandle;
    final effectiveOnClose = onClose ?? scope?.onClose;
    final bool isNativeWindow = effectiveConfig.showWindowControls ??
        (effectiveWindowHandle?.windowController != null);
    final VoidCallback? closeAction =
        effectiveOnClose ?? effectiveWindowHandle?.close;

    final startItems = <Widget>[
      if (!isNativeWindow && closeAction != null)
        AdwButton.flat(
          width: 34,
          height: 34,
          padding: EdgeInsets.zero,
          onPressed: closeAction,
          child: effectiveConfig.icons.resolveBack(context),
        ),
      ...extraStartActions,
    ];

    return AdwHeaderBar(
      isFlat: true,
      showWindowControls: isNativeWindow,
      showStartWindowControls: isNativeWindow,
      showEndWindowControls: isNativeWindow,
      start: startItems.isEmpty
          ? null
          : (startItems.length == 1
              ? startItems.first
              : Row(mainAxisSize: MainAxisSize.min, children: startItems)),
      title: title ??
          ListenableBuilder(
            listenable: Listenable.merge([
              effectiveController,
              effectiveController.terminalController,
            ]),
            builder: (context, _) => AdwWindowTitle(
              title: effectiveController.title,
              subtitle: effectiveController.subtitle,
            ),
          ),
      end: ListenableBuilder(
        listenable: effectiveController,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (effectiveController.isExited)
              AdwButton.flat(
                width: 34,
                height: 34,
                padding: EdgeInsets.zero,
                onPressed: effectiveController.restartSession,
                child: effectiveConfig.icons.resolveRestart(context),
              ),
            ...extraEndActions,
            AdwConsoleMenuButton(
              controller: effectiveController,
              config: effectiveConfig,
              windowHandle: effectiveWindowHandle,
              onClose: effectiveOnClose,
            ),
          ],
        ),
      ),
    );
  }
}
