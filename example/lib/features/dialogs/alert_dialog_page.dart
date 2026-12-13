import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';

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
    final toast = AdwToast(title: Text('Dialog response: $response'));
    _lastToast = toast;
    overlay.addToast(toast);
  }

  @override
  Widget build(BuildContext context) {
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.alertDialog, size: 134),
      title: const Text('Alert Dialog'),
      description: const Text('Adaptive alert dialog'),
      child: Center(
        child: AdwButton.pill(
          onPressed: () {
            showAdwAlertDialog(
              context: context,
              barrierDismissible: false,
              heading: const Text('Save Changes?'),
              body: const Text(
                'Open document contains unsaved changes. '
                'Changes which are not saved will be permanently lost.',
              ),
              actions: [
                AdwButton(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10.5,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).pop();
                    _showResponseToast('cancel');
                  },
                  child: const Text('Cancel'),
                ),
                AdwButton.destructive(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10.5,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).pop();
                    _showResponseToast('discard');
                  },
                  child: const Text('Discard'),
                ),
                AdwButton.suggested(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10.5,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).pop();
                    _showResponseToast('save');
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
          child: const Text('Alert Dialog'),
        ),
      ),
    );
  }
}
