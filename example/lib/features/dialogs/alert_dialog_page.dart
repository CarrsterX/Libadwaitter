import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

class AlertDialogPage extends StatelessWidget {
  const AlertDialogPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AdwStatusPage(
      title: const Text('Alert Dialog'),
      description: const Text(
        'A dialog presenting a message or question, with one or more responses.',
      ),
      child: Center(
        child: AdwButton.pill(
          onPressed: () => _showDemoAlertDialog(context),
          child: const Text('Open Alert Dialog'),
        ),
      ),
    );
  }

  void _showDemoAlertDialog(BuildContext context) {
    showAdwAlertDialog<String>(
      context: context,
      heading: const Text('Save Changes?'),
      body: const Text(
        'Open document contains unsaved changes. Changes which are not saved will be permanently lost.',
      ),
      actions: [
        AdwButton(
          onPressed: () {
            Navigator.of(context).pop('cancel');
          },
          child: const Text('Cancel'),
        ),
        AdwButton.destructive(
          onPressed: () {
            Navigator.of(context).pop('discard');
            AdwToastOverlay.of(context).addToast(
              const AdwToast(title: Text('Changes discarded')),
            );
          },
          child: const Text('Discard'),
        ),
        AdwButton.suggested(
          onPressed: () {
            Navigator.of(context).pop('save');
            AdwToastOverlay.of(context).addToast(
              const AdwToast(title: Text('Changes saved')),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
