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
    final overlay = AdwToastOverlay.of(context);
    if (_lastToast != null) {
      overlay.dismissToast(_lastToast!);
    }
    final toast = AdwToast(
      title: Text(AppLocalizations.of(context)!.alertDialogResponse(response)),
    );
    _lastToast = toast;
    overlay.addToast(toast);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.alertDialog, size: 134),
      title: Text(l10n.pageAlertDialog),
      description: Text(l10n.alertDialogDesc),
      child: Center(
        child: AdwButton.pill(
          onPressed: () {
            showAdwAlertDialog(
              context: context,
              barrierDismissible: false,
              heading: Text(l10n.alertDialogHeading),
              body: Text(l10n.alertDialogBody),
              actions: [
                AdwButton(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10.5,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).pop();
                    _showResponseToast(l10n.alertDialogCancel.toLowerCase());
                  },
                  child: Text(l10n.alertDialogCancel),
                ),
                AdwButton.destructive(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10.5,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).pop();
                    _showResponseToast(l10n.alertDialogDiscard.toLowerCase());
                  },
                  child: Text(l10n.alertDialogDiscard),
                ),
                AdwButton.suggested(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10.5,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).pop();
                    _showResponseToast(l10n.alertDialogSave.toLowerCase());
                  },
                  child: Text(l10n.alertDialogSave),
                ),
              ],
            );
          },
          child: Text(l10n.pageAlertDialog),
        ),
      ),
    );
  }
}
