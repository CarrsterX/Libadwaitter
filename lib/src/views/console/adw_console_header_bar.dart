import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_console_menu_button.dart';
import 'adw_console_scope.dart';

/// Atomic header bar for [AdwConsoleView] showing back/close navigation,
/// dynamic terminal title/subtitle, restart action on exit, and primary menu.
class AdwConsoleHeaderBar extends StatelessWidget {
  const AdwConsoleHeaderBar({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AdwConsoleScope.of(context);
    final controller = scope.controller;
    final config = scope.config;
    final bool isNativeWindow =
        config.showWindowControls ?? (scope.windowHandle?.windowController != null);
    final VoidCallback? closeAction =
        scope.onClose ?? scope.windowHandle?.close;

    return SafeArea(
      top: !isNativeWindow,
      bottom: false,
      child: AdwHeaderBar(
        isFlat: false,
        showWindowControls: isNativeWindow,
        showStartWindowControls: isNativeWindow,
        showEndWindowControls: isNativeWindow,
        start: (!isNativeWindow && closeAction != null)
            ? AdwButton.flat(
                width: 34,
                height: 34,
                padding: EdgeInsets.zero,
                onPressed: closeAction,
                child: config.icons.resolveBack(context),
              )
            : null,
        title: ListenableBuilder(
          listenable: Listenable.merge([
            controller,
            controller.terminalController,
          ]),
          builder: (context, _) => AdwWindowTitle(
            title: controller.title,
            subtitle: controller.subtitle,
          ),
        ),
        end: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (controller.isExited)
                AdwButton.flat(
                  width: 34,
                  height: 34,
                  padding: EdgeInsets.zero,
                  onPressed: controller.restartSession,
                  child: config.icons.resolveRestart(context),
                ),
              const AdwConsoleMenuButton(),
            ],
          ),
        ),
      ),
    );
  }
}
