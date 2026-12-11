import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

/// User choice when closing a modified document.
enum AdwUnsavedChangesAction { cancel, discard, save }

/// Prompts the user to save, discard, or cancel closing [documentTitle].
Future<AdwUnsavedChangesAction> showAdwUnsavedChangesDialog(
  BuildContext context, {
  required String documentTitle,
}) async {
  final result = await showAdwAlertDialog<AdwUnsavedChangesAction>(
    context: context,
    heading: const Text('Save Changes?'),
    body: Text(
      'Document "$documentTitle" contains unsaved changes. '
      'Changes which are not saved will be permanently lost.',
    ),
    actions: [
      AdwButton(
        onPressed: () =>
            Navigator.of(context, rootNavigator: true).pop(AdwUnsavedChangesAction.cancel),
        child: const Text('Cancel'),
      ),
      AdwButton.destructive(
        onPressed: () =>
            Navigator.of(context, rootNavigator: true).pop(AdwUnsavedChangesAction.discard),
        child: const Text('Discard'),
      ),
      AdwButton.suggested(
        onPressed: () =>
            Navigator.of(context, rootNavigator: true).pop(AdwUnsavedChangesAction.save),
        child: const Text('Save'),
      ),
    ],
  );
  return result ?? AdwUnsavedChangesAction.cancel;
}
