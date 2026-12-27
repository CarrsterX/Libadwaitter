import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_console_config.dart';
import 'adw_console_controller.dart';
import 'adw_console_options_dialog.dart';
import 'adw_console_scope.dart';
import 'adw_console_zoom_controls.dart';

/// Atomic primary menu button for [AdwConsoleView].
///
/// {@category Universal Views}
class AdwConsoleMenuButton extends StatefulWidget {
  final AdwConsoleController? controller;
  final AdwConsoleConfig? config;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;

  const AdwConsoleMenuButton({
    super.key,
    this.controller,
    this.config,
    this.windowHandle,
    this.onClose,
  });

  @override
  State<AdwConsoleMenuButton> createState() => _AdwConsoleMenuButtonState();
}

class _AdwConsoleMenuButtonState extends State<AdwConsoleMenuButton> {
  final GlobalKey _buttonKey = GlobalKey();

  void _showMenu() {
    final scope = AdwConsoleScope.maybeOf(context);
    final controller = widget.controller ?? scope!.controller;
    final config = widget.config ?? scope?.config ?? const AdwConsoleConfig();
    final windowHandle = widget.windowHandle ?? scope?.windowHandle;
    final onClose = widget.onClose ?? scope?.onClose;
    final box = _buttonKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchorRect = box.localToGlobal(Offset.zero) & box.size;
    final toastOverlay = AdwToastOverlay.maybeOf(context);

    showAdwPopover(
      context: context,
      anchorRect: anchorRect,
      owner: _buttonKey,
      parentAnchor: AdwPopoverAnchor.bottom,
      childAnchor: AdwPopoverAnchor.top,
      offset: const Offset(0, 4),
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 260),
      builder: (popoverContext, handle) => AdwConsoleScope(
        controller: controller,
        config: config,
        windowHandle: windowHandle,
        onClose: onClose,
        child: AdwPopoverSurface(
          arrowSide: AdwPopoverArrowSide.top,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdwConsoleZoomControls(
                  controller: controller,
                  config: config,
                ),
                const AdwPopoverDivider(),
                if (config.extraMenuItems != null)
                  ...config.extraMenuItems!(popoverContext, controller, handle),
                AdwPopoverMenuItem(
                  label: config.labels.copyLabel,
                  onTap: () async {
                    handle.dismiss();
                    final copied = await controller.copySelection();
                    if (copied && mounted) {
                      toastOverlay?.addToast(
                        AdwToast(title: Text(config.copiedToastMessage)),
                      );
                    }
                  },
                ),
                AdwPopoverMenuItem(
                  label: config.labels.pasteLabel,
                  onTap: () {
                    handle.dismiss();
                    controller.pasteClipboard();
                  },
                ),
                AdwPopoverMenuItem(
                  label: config.labels.clearLabel,
                  onTap: () {
                    handle.dismiss();
                    controller.clear();
                  },
                ),
                if (config.showOptionsAction) ...[
                  const AdwPopoverDivider(),
                  AdwPopoverMenuItem(
                    label: config.labels.terminalOptionsMenuLabel,
                    onTap: () {
                      handle.dismiss();
                      if (!mounted) return;
                      showAdwConsoleOptionsDialog(
                        context,
                        controller: controller,
                        config: config,
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.config ??
        AdwConsoleScope.maybeOf(context)?.config ??
        const AdwConsoleConfig();
    return AdwButton.flat(
      key: _buttonKey,
      width: 34,
      height: 34,
      padding: EdgeInsets.zero,
      onPressed: _showMenu,
      child: config.icons.resolveMenu(context),
    );
  }
}
