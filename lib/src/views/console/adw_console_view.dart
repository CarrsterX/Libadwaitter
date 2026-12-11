import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_console_config.dart';
import 'adw_console_controller.dart';
import 'adw_console_header_bar.dart';
import 'adw_console_scope.dart';

/// Universal ready-to-use GNOME Console view built from atomic widgets.
///
/// Composes [AdwConsoleScope], [AdwToolbarView], [AdwConsoleHeaderBar], and
/// [AdwTerminalView] wired to [AdwConsoleController].
class AdwConsoleView extends StatefulWidget {
  final AdwConsoleController? controller;
  final AdwConsoleConfig config;
  final AdwSubWindowHandle? windowHandle;
  final VoidCallback? onClose;
  final Widget? headerBar;

  const AdwConsoleView({
    super.key,
    this.controller,
    this.config = const AdwConsoleConfig(),
    this.windowHandle,
    this.onClose,
    this.headerBar,
  });

  @override
  State<AdwConsoleView> createState() => _AdwConsoleViewState();
}

class _AdwConsoleViewState extends State<AdwConsoleView> {
  AdwConsoleController? _ownedController;

  AdwConsoleController get _effectiveController =>
      widget.controller ?? _ownedController!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _ownedController = AdwConsoleController(config: widget.config);
    }
    if (widget.config.autoStart && !_effectiveController.hasStarted) {
      _effectiveController.startSession();
    }
  }

  @override
  void didUpdateWidget(covariant AdwConsoleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (widget.controller == null && _ownedController == null) {
        _ownedController = AdwConsoleController(config: widget.config);
        if (widget.config.autoStart) {
          _ownedController!.startSession();
        }
      } else if (widget.controller != null && _ownedController != null) {
        _ownedController!.dispose();
        _ownedController = null;
      }
    }
  }

  @override
  void dispose() {
    _ownedController?.dispose();
    super.dispose();
  }

  Future<void> _handleOpenInFileManager() async {
    final opened =
        await _effectiveController.openCurrentDirectoryInFileManager();
    if (!opened && mounted) {
      AdwToastOverlay.maybeOf(context)?.addToast(
        AdwToast(
          title: Text(widget.config.webFileManagerUnsupportedMessage),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _effectiveController;
    final config = widget.config;

    return AdwConsoleScope(
      controller: controller,
      config: config,
      windowHandle: widget.windowHandle,
      onClose: widget.onClose,
      child: AdwToolbarView(
        bottomSafeArea: true,
        topBar: config.showHeaderBar
            ? (widget.headerBar ?? const AdwConsoleHeaderBar())
            : null,
        content: ValueListenableBuilder<int>(
          valueListenable: controller.zoomNotifier,
          builder: (context, zoom, _) => AdwTerminalView(
            controller: controller.terminalController,
            fontSize: config.baseFontSize * zoom / 100.0,
            readOnly: config.readOnly,
            autofocus: config.autofocus,
            padding: config.terminalPadding,
            onInput: controller.sendInput,
            onResize: controller.resize,
            onOpenInFileManager: config.enableOpenInFileManager
                ? _handleOpenInFileManager
                : null,
            contextMenuBuilder: config.terminalContextMenuBuilder,
          ),
        ),
      ),
    );
  }
}
