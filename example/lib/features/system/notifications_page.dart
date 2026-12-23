import 'dart:async';

import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  static const String _notificationId = 'libadwaitter-demo-test';
  static AdwPortalResult<dynamic>? _cachedPermissionResult;

  final TextEditingController _titleController =
      TextEditingController(text: 'Adwaitter Demo');
  final TextEditingController _bodyController = TextEditingController(
    text: 'Interactive system notification from Libadwaitter.',
  );

  int _priorityIndex = 1; // Normal
  bool _includeActions = true;
  AdwPortalResult<dynamic>? _permissionResult = _cachedPermissionResult;
  final List<String> _eventLog = <String>[];
  StreamSubscription<AdwNotificationEvent>? _subscription;

  static const List<String> _priorityLabels = [
    'Low',
    'Normal',
    'High',
    'Urgent',
  ];

  static const List<AdwNotificationPriority> _priorities = [
    AdwNotificationPriority.low,
    AdwNotificationPriority.normal,
    AdwNotificationPriority.high,
    AdwNotificationPriority.urgent,
  ];

  @override
  void initState() {
    super.initState();
    _subscription = AdwPortal.notificationEvents.listen(_onNotificationEvent);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  void _onNotificationEvent(AdwNotificationEvent event) {
    if (!mounted) return;
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final kind = event.isDefaultAction
        ? 'Tapped notification body'
        : 'Clicked action "${event.actionId}"';
    final payloadInfo =
        event.payload != null ? ' (payload: ${event.payload})' : '';
    setState(() {
      _eventLog.insert(0, '[$ts] $kind — id: ${event.notificationId}$payloadInfo');
      if (_eventLog.length > 10) {
        _eventLog.removeLast();
      }
    });
  }

  String _localizedPermissionStatus(AppLocalizations l10n) {
    final result = _permissionResult;
    if (result == null) return l10n.notifStatusNotRequested;
    if (result.isGranted) return l10n.notifStatusGranted;
    final detail =
        result.errorMessage != null ? ' (${result.errorMessage})' : '';
    return '${l10n.notifStatusDenied}$detail';
  }

  Future<void> _requestPermission(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await AdwPortal.requestNotificationPermission();
    if (!mounted) return;
    _cachedPermissionResult = result;
    setState(() {
      _permissionResult = result;
    });
    if (context.mounted) {
      AdwToastOverlay.maybeOf(context)?.addToast(
        AdwToast(
          title: Text(l10n.notifStatusLabel(_localizedPermissionStatus(l10n))),
        ),
      );
    }
  }

  Future<void> _sendNotification(BuildContext context) async {
    final title = _titleController.text.trim().isEmpty
        ? 'Adwaitter Demo'
        : _titleController.text.trim();
    final body = _bodyController.text.trim();

    final result = await AdwPortal.sendNotification(
      id: _notificationId,
      title: title,
      body: body.isEmpty ? null : body,
      priority: _priorities[_priorityIndex],
      payload: 'demo-payload',
      actions: (!kIsWeb && _includeActions)
          ? const [
              AdwNotificationAction(id: 'open', label: 'Open'),
              AdwNotificationAction(id: 'ack', label: 'Acknowledge'),
            ]
          : const [],
    );
    if (!mounted) return;
    if (result.isGranted) {
      _cachedPermissionResult = result;
      setState(() {
        _permissionResult = result;
      });
    }
    final l10n = AppLocalizations.of(context)!;
    final message = result.isGranted
        ? l10n.notifSentToast
        : l10n.notifErrorToast(result.status.name, result.errorMessage ?? '');
    if (context.mounted) {
      AdwToastOverlay.maybeOf(context)?.addToast(
        AdwToast(title: Text(message)),
      );
    }
  }

  Future<void> _withdrawNotification(BuildContext context) async {
    await AdwPortal.withdrawNotification(_notificationId);
    if (!mounted) return;
    if (context.mounted) {
      final l10n = AppLocalizations.of(context)!;
      AdwToastOverlay.maybeOf(context)?.addToast(
        AdwToast(title: Text(l10n.notifWithdrawnToast)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);

    return Builder(
      builder: (toastContext) => AdwPreferencesPage(
          children: [
            AdwStatusPage(
              icon: const AdwIcon(
                AdwIcons.preferences_system_notifications_symbolic,
                size: 128,
              ),
              title: Text(l10n.pageNotifications),
              description: Text(l10n.notificationsDesc),
            ),
            const SizedBox(height: 16),
            AdwPreferencesGroup(
              title: Text(l10n.notifPermission),
              children: [
                AdwActionRow(
                  title: Text(l10n.notifPermissionTitle),
                  subtitle: Text(
                    l10n.notifStatusLabel(_localizedPermissionStatus(l10n)),
                  ),
                  trailing: AdwButton(
                    onPressed: () => _requestPermission(toastContext),
                    child: Text(l10n.notifRequest),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AdwPreferencesGroup(
              title: Text(l10n.notifCompose),
              children: [
                AdwEntryRow(
                  title: Text(l10n.notifTitle),
                  controller: _titleController,
                ),
                AdwEntryRow(
                  title: Text(l10n.notifBody),
                  controller: _bodyController,
                ),
                AdwComboRow<String>(
                  title: Text(l10n.notifPriority),
                  items: _priorityLabels,
                  selectedItem: _priorityLabels[_priorityIndex],
                  onSelected: (value) {
                    final idx = _priorityLabels.indexOf(value);
                    if (idx >= 0) setState(() => _priorityIndex = idx);
                  },
                ),
                if (!kIsWeb)
                  AdwActionRow(
                    title: Text(l10n.notifIncludeActions),
                    subtitle: Text(l10n.notifIncludeActionsDesc),
                    trailing: AdwSwitch(
                      value: _includeActions,
                      onChanged: (v) => setState(() => _includeActions = v),
                    ),
                    onPressed: () =>
                        setState(() => _includeActions = !_includeActions),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AdwButton.suggested(
                  isPill: true,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                  onPressed: () => _sendNotification(toastContext),
                  child: Text(l10n.notifSend),
                ),
                const SizedBox(width: 12),
                AdwButton(
                  isPill: true,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  onPressed: () => _withdrawNotification(toastContext),
                  child: Text(l10n.notifWithdraw),
                ),
              ],
            ),
            if (!kIsWeb) ...[
              const SizedBox(height: 24),
              AdwPreferencesGroup(
                title: Text(l10n.notifReceivedEvents),
                description: Text(l10n.notifReceivedEventsDesc),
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
                            l10n.notifNoEvents,
                            style: theme.typography.body.copyWith(
                              color: theme.colors.windowForeground
                                  .withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      ]
                    : _eventLog
                        .map((entry) => AdwActionRow(title: Text(entry)))
                        .toList(growable: false),
              ),
            ],
          ],
        ),
    );
  }
}
