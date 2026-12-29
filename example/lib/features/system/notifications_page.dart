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
  final TextEditingController _bodyController = TextEditingController();
  bool _bodyInitialized = false;

  AdwNotificationPriority _priority = AdwNotificationPriority.normal;
  bool _includeActions = true;
  AdwPortalResult<dynamic>? _permissionResult = _cachedPermissionResult;
  final List<String> _eventLog = <String>[];
  StreamSubscription<AdwNotificationEvent>? _subscription;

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_bodyInitialized) {
      _bodyInitialized = true;
      _bodyController.text = AppLocalizations.of(context)!.notifDefaultBody;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  String _localizedPriority(
    AdwNotificationPriority priority,
    AppLocalizations l10n,
  ) {
    return switch (priority) {
      AdwNotificationPriority.low => l10n.notifPriorityLow,
      AdwNotificationPriority.normal => l10n.notifPriorityNormal,
      AdwNotificationPriority.high => l10n.notifPriorityHigh,
      AdwNotificationPriority.urgent => l10n.notifPriorityUrgent,
    };
  }

  void _onNotificationEvent(AdwNotificationEvent event) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final kind = event.isDefaultAction
        ? l10n.notifEventTappedBody
        : l10n.notifEventClickedAction(event.actionId ?? '');
    final payloadInfo =
        event.payload != null ? ' (payload: ${event.payload})' : '';
    setState(() {
      _eventLog.insert(
          0, '[$ts] $kind — id: ${event.notificationId}$payloadInfo');
      if (_eventLog.length > 10) {
        _eventLog.removeLast();
      }
    });
  }

  String _localizedPermissionStatus(AppLocalizations l10n) {
    final result = _permissionResult;
    if (result == null) return l10n.notifStatusNotRequested;
    final base = switch (result.status) {
      AdwPortalStatus.granted => l10n.notifStatusGranted,
      AdwPortalStatus.denied => l10n.notifStatusDenied,
      AdwPortalStatus.cancelled => l10n.notifStatusCancelled,
      AdwPortalStatus.unsupported => l10n.notifStatusUnsupported,
      AdwPortalStatus.error => l10n.notifStatusError,
    };
    if (result.isGranted) return base;
    final detail =
        result.errorMessage != null ? ' (${result.errorMessage})' : '';
    return '$base$detail';
  }

  Future<void> _requestPermission(BuildContext context) async {
    final result = await AdwPortal.requestNotificationPermission();
    if (!mounted) return;
    _cachedPermissionResult = result;
    setState(() {
      _permissionResult = result;
    });
    if (context.mounted) {
      final l10n = AppLocalizations.of(context)!;
      AdwToastOverlay.maybeOf(context)?.addToast(
        AdwToast(
          title: Text(l10n.notifStatusLabel(_localizedPermissionStatus(l10n))),
        ),
      );
    }
  }

  Future<void> _sendNotification(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final title = _titleController.text.trim().isEmpty
        ? l10n.appTitle
        : _titleController.text.trim();
    final body = _bodyController.text.trim();

    final result = await AdwPortal.sendNotification(
      id: _notificationId,
      title: title,
      body: body.isEmpty ? null : body,
      priority: _priority,
      payload: 'demo-payload',
      actions: (!kIsWeb && _includeActions)
          ? [
              AdwNotificationAction(id: 'open', label: l10n.notifActionOpen),
              AdwNotificationAction(id: 'ack', label: l10n.notifActionAck),
            ]
          : const [],
    );
    if (!mounted) return;
    if (result.isGranted || result.isDenied) {
      _cachedPermissionResult = result;
      setState(() {
        _permissionResult = result;
      });
    }
    if (!mounted || !context.mounted) return;
    final currentL10n = AppLocalizations.of(context)!;
    final message = result.isGranted
        ? currentL10n.notifSentToast
        : currentL10n.notifErrorToast(
            result.status.name,
            result.errorMessage ?? '',
          );
    AdwToastOverlay.maybeOf(context)?.addToast(
      AdwToast(title: Text(message)),
    );
  }

  Future<void> _withdrawNotification(BuildContext context) async {
    final result = await AdwPortal.withdrawNotification(_notificationId);
    if (!mounted || !context.mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final message = result.isGranted
        ? l10n.notifWithdrawnToast
        : l10n.notifWithdrawErrorToast(result.status.name);
    AdwToastOverlay.maybeOf(context)?.addToast(
      AdwToast(title: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);

    return Builder(
      builder: (toastContext) => AdwPreferencesPage(
        icon: const AdwIcon(
          AdwIcons.preferences_system_notifications_symbolic,
          size: 128,
        ),
        title: Text(l10n.pageNotifications),
        description: Text(l10n.notificationsDesc),
        children: [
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
              AdwComboRow<AdwNotificationPriority>(
                title: Text(l10n.notifPriority),
                items: _priorities,
                selectedItem: _priority,
                itemTitleBuilder: (p) => _localizedPriority(p, l10n),
                onSelected: (value) => setState(() => _priority = value),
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
