import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_text_editor_config.dart';
import 'adw_text_editor_scope.dart';

/// User choice when closing a modified document.
enum AdwUnsavedChangesAction { cancel, discard, save }

/// Prompts the user to save, discard, or cancel closing [documentTitle].
Future<AdwUnsavedChangesAction> showAdwUnsavedChangesDialog(
  BuildContext context, {
  required String documentTitle,
}) async {
  final labels = (AdwTextEditorScope.maybeOf(context)?.config ??
          const AdwTextEditorConfig())
      .labels;
  final result = await showAdwAlertDialog<AdwUnsavedChangesAction>(
    context: context,
    heading: Text(labels.saveChangesTitle),
    body: Text(
      'Document "$documentTitle" contains unsaved changes. '
      'Changes which are not saved will be permanently lost.',
    ),
    actions: [
      AdwButton(
        onPressed: () => Navigator.of(context, rootNavigator: true)
            .pop(AdwUnsavedChangesAction.cancel),
        child: Text(labels.cancelLabel),
      ),
      AdwButton.destructive(
        onPressed: () => Navigator.of(context, rootNavigator: true)
            .pop(AdwUnsavedChangesAction.discard),
        child: Text(labels.discardLabel),
      ),
      AdwButton.suggested(
        onPressed: () => Navigator.of(context, rootNavigator: true)
            .pop(AdwUnsavedChangesAction.save),
        child: Text(labels.saveLabel),
      ),
    ],
  );
  return result ?? AdwUnsavedChangesAction.cancel;
}
