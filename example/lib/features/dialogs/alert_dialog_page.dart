import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

class AlertDialogPage extends StatefulWidget {
  const AlertDialogPage({super.key});

  @override
  State<AlertDialogPage> createState() => _AlertDialogPageState();
}

class _AlertDialogPageState extends State<AlertDialogPage> {
  AdwToast? _lastToast;

  void _showResponseToast(String response) {
    if (!mounted) return;
    final overlay = AdwToastOverlay.of(context);
    final prevToast = _lastToast;
    late final AdwToast toast;
    toast = AdwToast(
      title: Text(AppLocalizations.of(context)!.alertDialogResponse(response)),
      onDismissed: () {
        if (mounted && identical(_lastToast, toast)) {
          _lastToast = null;
        }
      },
    );
    _lastToast = toast;
    overlay.replaceOrAddToast(toast, replacing: prevToast);
  }

  Future<void> _openDemoAlertDialog(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final response = await showAdwAlertDialog<String>(
      context: context,
      barrierDismissible: false,
      heading: Text(l10n.alertDialogHeading),
      body: Text(l10n.alertDialogBody),
      actions: [
        Builder(
          builder: (dialogContext) => AdwButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              l10n.alertDialogCancel.toLowerCase(),
            ),
            child: Text(l10n.alertDialogCancel),
          ),
        ),
        Builder(
          builder: (dialogContext) => AdwButton.destructive(
            onPressed: () => Navigator.of(dialogContext).pop(
              l10n.alertDialogDiscard.toLowerCase(),
            ),
            child: Text(l10n.alertDialogDiscard),
          ),
        ),
        Builder(
          builder: (dialogContext) => AdwButton.suggested(
            onPressed: () => Navigator.of(dialogContext).pop(
              l10n.alertDialogSave.toLowerCase(),
            ),
            child: Text(l10n.alertDialogSave),
          ),
        ),
      ],
    );
    if (!mounted || response == null) return;
    _showResponseToast(response);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.alertDialog, size: 128),
      title: Text(l10n.pageAlertDialog),
      description: Text(l10n.alertDialogDesc),
      child: Center(
        child: AdwButton.pill(
          onPressed: () => _openDemoAlertDialog(context),
          child: Text(l10n.commonRunDemo),
        ),
      ),
    );
  }
}
