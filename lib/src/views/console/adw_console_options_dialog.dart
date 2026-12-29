import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import '../../adw_pty.dart';
import 'adw_console_config.dart';
import 'adw_console_controller.dart';
import 'adw_console_scope.dart';

/// Opens the [AdwConsoleOptionsDialog] for the active [AdwConsoleScope] or
/// explicit [controller].
Future<void> showAdwConsoleOptionsDialog(
  BuildContext context, {
  AdwConsoleController? controller,
  AdwConsoleConfig? config,
}) {
  final scope = AdwConsoleScope.maybeOf(context);
  final effectiveController = controller ?? scope?.controller;
  final effectiveConfig = config ?? scope?.config ?? const AdwConsoleConfig();
  assert(
    effectiveController != null,
    'showAdwConsoleOptionsDialog requires an AdwConsoleScope or controller.',
  );

  return showAdwDialog<void>(
    context: context,
    builder: (dialogContext) => AdwConsoleScope(
      controller: effectiveController!,
      config: effectiveConfig,
      windowHandle: scope?.windowHandle,
      onClose: scope?.onClose,
      child: AdwConsoleOptionsDialog(
        controller: effectiveController,
        config: effectiveConfig,
      ),
    ),
  );
}

/// Atomic preferences dialog for [AdwConsoleView] (zoom & shell profiles).
///
/// {@category Universal Views}
class AdwConsoleOptionsDialog extends StatefulWidget {
  final AdwConsoleController? controller;
  final AdwConsoleConfig? config;

  const AdwConsoleOptionsDialog({
    super.key,
    this.controller,
    this.config,
  });

  @override
  State<AdwConsoleOptionsDialog> createState() =>
      _AdwConsoleOptionsDialogState();
}

class _AdwConsoleOptionsDialogState extends State<AdwConsoleOptionsDialog> {
  Future<List<AdwShellProfile>>? _profilesFuture;
  AdwConsoleController? _loadedController;

  AdwConsoleController get _controller =>
      widget.controller ?? AdwConsoleScope.of(context).controller;

  AdwConsoleConfig get _config =>
      widget.config ?? AdwConsoleScope.of(context).config;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ctrl = _controller;
    if (!identical(_loadedController, ctrl)) {
      _loadedController = ctrl;
      _profilesFuture = ctrl.refreshProfiles();
    }
  }

  @override
  void didUpdateWidget(covariant AdwConsoleOptionsDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      final ctrl = _controller;
      if (!identical(_loadedController, ctrl)) {
        _loadedController = ctrl;
        _profilesFuture = ctrl.refreshProfiles();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final config = _config;

    return AdwDialog(
      contentWidth: 420,
      contentHeight: 440,
      child: AdwToolbarView(
        topBar: AdwHeaderBar(
          title: Text(config.labels.terminalOptionsTitle),
        ),
        content: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AdwPreferencesGroup(
                title: Text(config.labels.appearanceGroupLabel),
                children: [
                  ValueListenableBuilder<int>(
                    valueListenable: controller.zoomNotifier,
                    builder: (context, zoom, _) => AdwSpinRow(
                      title: Text(config.labels.textSizeLabel),
                      subtitle: Text(
                        'Zoom scale in ${config.zoomStepPercent}% increments '
                        '(${config.minZoomPercent}–${config.maxZoomPercent}%)',
                      ),
                      min: config.minZoomPercent.toDouble(),
                      max: config.maxZoomPercent.toDouble(),
                      step: config.zoomStepPercent.toDouble(),
                      value: zoom.toDouble(),
                      onChanged: (v) => controller.setZoomPercent(v.round()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FutureBuilder<List<AdwShellProfile>>(
                future: _profilesFuture,
                initialData: controller.availableProfiles,
                builder: (context, snapshot) {
                  final profiles = snapshot.data ?? const <AdwShellProfile>[];
                  return AdwPreferencesGroup(
                    title: Text(config.labels.shellEnvironmentGroupLabel),
                    children: [
                      for (final profile in profiles)
                        AdwActionRow(
                          title: Text(profile.label),
                          suffix: (!controller.isEmulated &&
                                  (controller.selectedProfile?.id ==
                                          profile.id ||
                                      (controller.selectedProfile == null &&
                                          profile.executable ==
                                              AdwPty.defaultShell)))
                              ? config.icons.resolveSelectedCheck(context)
                              : null,
                          onPressed: () {
                            Navigator.of(context).pop();
                            controller.selectProfile(profile);
                          },
                        ),
                      if (config.useEmulatedFallback || config.forceEmulated)
                        AdwActionRow(
                          title: Text(config.labels.emulatedShellLabel),
                          suffix: controller.isEmulated
                              ? config.icons.resolveSelectedCheck(context)
                              : null,
                          onPressed: () {
                            Navigator.of(context).pop();
                            controller.switchToEmulated();
                          },
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
