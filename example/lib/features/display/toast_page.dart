import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

class ToastPage extends StatefulWidget {
  const ToastPage({super.key});

  @override
  State<ToastPage> createState() => _ToastPageState();
}

class _ToastPageState extends State<ToastPage> {
  int _toastUndoCount = 0;
  AdwToast? _undoToast;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.toasts, size: 128),
      title: Text(l10n.pageToasts),
      description: Text(l10n.toastsDesc),
      maxWidth: 400.0,
      child: AdwPreferencesGroup(
        children: [
          AdwActionRow(
            title: Text(l10n.toastsSimple),
            trailing: AdwButton(
              onPressed: () {
                AdwToastOverlay.of(context).addToast(
                  AdwToast(title: Text(l10n.toastsSimple)),
                );
              },
              child: Text(l10n.prefsShow),
            ),
          ),
          AdwActionRow(
            title: Text(l10n.toastsWithAction),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AdwButton.flat(
                  padding: const EdgeInsets.all(6),
                  onPressed: _undoToast == null
                      ? null
                      : () {
                          AdwToastOverlay.of(context).dismissToast(_undoToast!);
                          setState(() {
                            _undoToast = null;
                            _toastUndoCount = 0;
                          });
                        },
                  child: const AdwIcon(AdwIcons.user_trash_symbolic, size: 16),
                ),
                const SizedBox(width: 6),
                AdwButton(
                  onPressed: () {
                    final overlay = AdwToastOverlay.of(context);
                    final deletedCount = _toastUndoCount + 1;
                    final prevToast = _undoToast;
                    var undone = false;
                    late final AdwToast toast;
                    toast = AdwToast(
                      title: Text(
                        deletedCount == 1
                            ? l10n.toastsDeletedSingle
                            : l10n.toastsDeletedMultiple(deletedCount),
                      ),
                      onDismissed: () {
                        if (mounted && identical(_undoToast, toast)) {
                          setState(() {
                            _undoToast = null;
                            _toastUndoCount = 0;
                          });
                        }
                      },
                      action: AdwButton(
                        onPressed: () {
                          if (undone) return;
                          undone = true;
                          if (mounted) {
                            setState(() {
                              _toastUndoCount = 0;
                              _undoToast = null;
                            });
                          }
                          overlay.replaceOrAddToast(
                            AdwToast(
                              title: Text(
                                deletedCount == 1
                                    ? l10n.toastsUndoSingle
                                    : l10n.toastsUndoMultiple(deletedCount),
                              ),
                              timeout: const Duration(seconds: 2),
                            ),
                            replacing: toast,
                          );
                        },
                        child: Text(l10n.toastsUndo),
                      ),
                    );
                    setState(() {
                      _toastUndoCount = deletedCount;
                      _undoToast = toast;
                    });
                    overlay.replaceOrAddToast(
                      toast,
                      replacing: prevToast,
                    );
                  },
                  child: Text(l10n.prefsShow),
                ),
              ],
            ),
          ),
          AdwActionRow(
            title: Text(l10n.toastsLongTitle),
            trailing: AdwButton(
              onPressed: () {
                AdwToastOverlay.of(context).addToast(
                  const AdwToast(
                    title: Text(
                      'Lorem ipsum dolor sit amet, consectetur adipiscing elit, '
                      'sed do eiusmod tempor incididunt ut labore et dolore.',
                    ),
                  ),
                );
              },
              child: Text(l10n.prefsShow),
            ),
          ),
          AdwActionRow(
            title: Text(l10n.toastsDismissAll),
            trailing: AdwButton(
              onPressed: () {
                AdwToastOverlay.of(context).dismissAll();
                setState(() {
                  _undoToast = null;
                  _toastUndoCount = 0;
                });
              },
              child: Text(l10n.toastsDismiss),
            ),
          ),
        ],
      ),
    );
  }
}
