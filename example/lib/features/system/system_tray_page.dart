import 'dart:async';

import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

class SystemTrayPage extends StatefulWidget {
  const SystemTrayPage({super.key});

  @override
  State<SystemTrayPage> createState() => _SystemTrayPageState();
}

class _SystemTrayPageState extends State<SystemTrayPage> {
  bool? _trayAvailable;
  bool _trayActive = false;
  bool _hideOnClose = false;
  bool _isTogglingTray = false;
  bool _isTogglingHideOnClose = false;
  int _pingCount = 0;
  final List<String> _eventLog = <String>[];
  StreamSubscription<AdwTrayEvent>? _eventSub;

  static bool get _isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  @override
  void initState() {
    super.initState();
    _eventSub = AdwSystemTray.events.listen(_handleTrayEvent);
    _checkAvailability();
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    if (_hideOnClose || _isTogglingHideOnClose) {
      unawaited(AdwSystemTray.setHideOnClose(false));
    }
    if (_trayActive || _isTogglingTray) {
      unawaited(AdwSystemTray.hide());
    }
    super.dispose();
  }

  Future<void> _checkAvailability() async {
    final available = await AdwSystemTray.isAvailable();
    if (!mounted) return;
    setState(() => _trayAvailable = available);
  }

  List<AdwTrayMenuItem> _buildMenuItems(AppLocalizations l10n) => [
        AdwTrayMenuItem(id: 'show', label: l10n.trayMenuShow),
        AdwTrayMenuItem(
          id: 'ping',
          label: _pingCount == 0
              ? l10n.trayMenuPing
              : l10n.trayMenuPingCount(_pingCount),
        ),
        const AdwTrayMenuItem.separator(),
        AdwTrayMenuItem(id: 'hide_tray', label: l10n.trayMenuRemove),
      ];

  void _logEvent(String text) {
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    setState(() {
      _eventLog.insert(0, '[$ts] $text');
      if (_eventLog.length > 10) {
        _eventLog.removeLast();
      }
    });
  }

  void _handleTrayEvent(AdwTrayEvent event) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    switch (event.type) {
      case AdwTrayEventType.activate:
        AdwSystemTray.showWindow();
        _logEvent(l10n.trayEventActivated);
      case AdwTrayEventType.menuItemClicked:
        final id = event.itemId ?? '';
        _logEvent(l10n.trayEventMenuClicked(id));
        if (id == 'show') {
          AdwSystemTray.showWindow();
        } else if (id == 'ping') {
          setState(() => _pingCount++);
          AdwSystemTray.updateMenu(_buildMenuItems(l10n));
        } else if (id == 'hide_tray') {
          unawaited(_toggleTray(false));
        }
      case AdwTrayEventType.windowHiddenToTray:
        _logEvent(l10n.trayEventHidden);
      case AdwTrayEventType.windowRestored:
        _logEvent(l10n.trayEventRestored);
    }
  }

  Future<void> _toggleTray(bool enabled, [BuildContext? toastContext]) async {
    if (_isTogglingTray) return;
    setState(() => _isTogglingTray = true);
    try {
      if (enabled) {
        final l10n = AppLocalizations.of(context)!;
        final ok = await AdwSystemTray.show(
          title: l10n.appTitle,
          tooltip: l10n.trayTooltip,
          iconName: _isWindows
              ? 'libadwaitter-symbolic'
              : 'applications-system-symbolic',
          menuItems: _buildMenuItems(l10n),
        );
        if (!mounted) {
          if (ok) {
            unawaited(AdwSystemTray.hide());
          }
          return;
        }
        final currentL10n = AppLocalizations.of(context)!;
        setState(() => _trayActive = ok);
        if (ok) {
          _logEvent(currentL10n.trayEventRegistered);
        } else {
          _logEvent(currentL10n.trayShowFailed);
          if (toastContext != null && toastContext.mounted) {
            AdwToastOverlay.maybeOf(toastContext)?.addToast(
              AdwToast(title: Text(currentL10n.trayShowFailed)),
            );
          }
        }
      } else {
        await AdwSystemTray.hide();
        if (!mounted) return;
        final currentL10n = AppLocalizations.of(context)!;
        setState(() {
          _trayActive = false;
          _hideOnClose = false;
        });
        _logEvent(currentL10n.trayEventRemoved);
      }
    } finally {
      if (mounted) {
        setState(() => _isTogglingTray = false);
      }
    }
  }

  Future<void> _toggleHideOnClose(bool enabled) async {
    if (_isTogglingHideOnClose) return;
    setState(() => _isTogglingHideOnClose = true);
    try {
      await AdwSystemTray.setHideOnClose(enabled);
      if (!mounted) {
        if (enabled) {
          unawaited(AdwSystemTray.setHideOnClose(false));
        }
        return;
      }
      setState(() => _hideOnClose = enabled);
    } finally {
      if (mounted) {
        setState(() => _isTogglingHideOnClose = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final canToggleTray = !_isTogglingTray &&
        AdwSystemTray.isSupported &&
        _trayAvailable != false;
    final statusText = switch (_trayAvailable) {
      null => _isWindows ? l10n.trayCheckingWin : l10n.trayCheckingLinux,
      true => _isWindows ? l10n.trayAvailableWin : l10n.trayAvailableLinux,
      false => _isWindows ? l10n.trayUnavailableWin : l10n.trayUnavailableLinux,
    };

    return Builder(
      builder: (toastContext) => AdwPreferencesPage(
        icon: const AdwIcon(AdwIcons.applications_system_symbolic, size: 128),
        title: Text(l10n.pageSystemTray),
        description: Text(l10n.systemTrayDesc),
        children: [
          AdwPreferencesGroup(
            title: Text(l10n.trayDetection),
            children: [
              AdwActionRow(
                title: Text(
                  _isWindows
                      ? l10n.trayNotificationArea
                      : l10n.trayStatusNotifierHost,
                ),
                subtitle: Text(statusText),
                trailing: AdwButton(
                  onPressed: _checkAvailability,
                  child: Text(l10n.commonRefresh),
                ),
              ),
            ],
          ),
          AdwPreferencesGroup(
            title: Text(l10n.trayControls),
            children: [
              AdwActionRow(
                title: Text(l10n.trayShowIcon),
                subtitle: Text(
                  _isWindows
                      ? l10n.trayShowIconDescWin
                      : l10n.trayShowIconDescLinux,
                ),
                trailing: AdwSwitch(
                  value: _trayActive,
                  onChanged: canToggleTray
                      ? (v) => _toggleTray(v, toastContext)
                      : null,
                ),
                onPressed: canToggleTray
                    ? () => _toggleTray(!_trayActive, toastContext)
                    : null,
              ),
              AdwActionRow(
                title: Text(l10n.trayHideOnClose),
                subtitle: Text(l10n.trayHideOnCloseDesc),
                trailing: AdwSwitch(
                  value: _hideOnClose,
                  onChanged: (_trayActive && !_isTogglingHideOnClose)
                      ? _toggleHideOnClose
                      : null,
                ),
                onPressed: (_trayActive && !_isTogglingHideOnClose)
                    ? () => _toggleHideOnClose(!_hideOnClose)
                    : null,
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AdwButton.suggested(
                isPill: true,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                onPressed:
                    _trayActive ? () => AdwSystemTray.hideWindow() : null,
                child: Text(l10n.trayHideWindow),
              ),
            ],
          ),
          AdwPreferencesGroup(
            title: Text(l10n.trayEvents),
            headerSuffix: _eventLog.isNotEmpty
                ? AdwButton.flat(
                    onPressed: () => setState(_eventLog.clear),
                    child: Text(l10n.commonClear),
                  )
                : null,
            children: _eventLog.isEmpty
                ? [
                    AdwActionRow(
                      title: Text(
                        l10n.trayNoEvents,
                        style: theme.typography.body.copyWith(
                          color: theme.colors.secondaryForeground,
                        ),
                      ),
                    ),
                  ]
                : _eventLog
                    .map((entry) => AdwActionRow(title: Text(entry)))
                    .toList(growable: false),
          ),
        ],
      ),
    );
  }
}
