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
      child: AdwClamp(
        maximumSize: 400,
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
                            AdwToastOverlay.of(context)
                                .dismissToast(_undoToast!);
                            setState(() => _undoToast = null);
                          },
                    child:
                        const AdwIcon(AdwIcons.user_trash_symbolic, size: 16),
                  ),
                  const SizedBox(width: 6),
                  AdwButton(
                    onPressed: () {
                      _toastUndoCount++;
                      final prevToast = _undoToast;
                      final toast = AdwToast(
                        title: Text(
                          _toastUndoCount == 1
                              ? l10n.toastsDeletedSingle
                              : l10n.toastsDeletedMultiple(_toastUndoCount),
                        ),
                        action: AdwButton(
                          onPressed: () {
                            final count = _toastUndoCount;
                            setState(() {
                              _toastUndoCount = 0;
                              _undoToast = null;
                            });
                            AdwToastOverlay.of(context).addToast(
                              AdwToast(
                                title: Text(
                                  count == 1
                                      ? l10n.toastsUndoSingle
                                      : l10n.toastsUndoMultiple(count),
                                ),
                                timeout: const Duration(seconds: 2),
                              ),
                            );
                          },
                          child: Text(l10n.toastsUndo),
                        ),
                      );
                      setState(() => _undoToast = toast);
                      AdwToastOverlay.of(context).replaceOrAddToast(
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
                child: const Text('Show'),
              ),
            ),
            AdwActionRow(
              title: const Text('Dismiss all Toasts'),
              trailing: AdwButton(
                onPressed: () {
                  AdwToastOverlay.of(context).dismissAll();
                  setState(() => _undoToast = null);
                },
                child: const Text('Dismiss'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
