import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

class BoxedListsPage extends StatefulWidget {
  const BoxedListsPage({super.key});

  @override
  State<BoxedListsPage> createState() => _BoxedListsPageState();
}

class _BoxedListsPageState extends State<BoxedListsPage> {
  bool _switchRowValue = false;
  double _spinValue = 50.0;
  String _selectedComboOption = 'Foo';
  String _selectedEnumComboOption = 'unknown';
  int _selectedPrefixOption = 0;

  void _showToast(BuildContext context, String message) {
    AdwToastOverlay.of(context).addToast(AdwToast(title: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwPreferencesPage(
      icon: const DemoWidgetIcon(DemoIconType.boxedList, size: 128),
      title: Text(l10n.pageBoxedLists),
      description: Text(l10n.boxedListsDesc),
      padding: const EdgeInsets.fromLTRB(0, 36, 0, 36),
      maxWidth: 400.0,
      minimumMargin: 14.0,
      groupSpacing: 46.0,
      children: [
        AdwPreferencesGroup(
          children: [
            const AdwActionRow(
              title: Text('Rows Have a Title'),
              subtitle: Text('They also have a subtitle'),
            ),
            AdwActionRow(
              title: Text(l10n.boxedRowSuffixTitle),
              suffix: AdwButton(
                onPressed: () {
                  AdwToastOverlay.of(context).addToast(
                    AdwToast(title: Text(l10n.boxedRowActionClicked)),
                  );
                },
                child: Text(l10n.boxedRowAction),
              ),
            ),
          ],
        ),
        AdwPreferencesGroup(
          children: [
            AdwActionRow(
              prefix: AdwRadio<int>(
                value: 0,
                groupValue: _selectedPrefixOption,
                onChanged: (val) =>
                    setState(() => _selectedPrefixOption = val ?? 0),
              ),
              title: Text(l10n.boxedRowPrefixTitle),
              onPressed: () => setState(() => _selectedPrefixOption = 0),
            ),
            AdwActionRow(
              prefix: AdwRadio<int>(
                value: 1,
                groupValue: _selectedPrefixOption,
                onChanged: (val) =>
                    setState(() => _selectedPrefixOption = val ?? 1),
              ),
              title: Text(l10n.boxedRowPrefixTitle),
              onPressed: () => setState(() => _selectedPrefixOption = 1),
            ),
          ],
        ),
        AdwPreferencesGroup(
          title: Text(l10n.boxedEntryRows),
          separated: true,
          children: [
            AdwEntryRow(
              title: Text(l10n.boxedEntryRow),
              editIcon: const Icon(AdwIcons.document_edit_symbolic, size: 16),
            ),
            AdwEntryRow(
              title: Text(l10n.boxedEntryConfirm),
              showApplyButton: true,
              editIcon: const Icon(AdwIcons.document_edit_symbolic, size: 16),
              onApply: (val) {
                AdwToastOverlay.of(context).addToast(
                  AdwToast(title: Text(l10n.boxedEntryApplied(val))),
                );
              },
            ),
            AdwEntryRow(
              title: Text(l10n.boxedEntrySuffix),
              editIcon: const Icon(AdwIcons.document_edit_symbolic, size: 16),
              suffix: AdwButton.flat(
                padding: const EdgeInsets.all(6),
                onPressed: () {
                  AdwToastOverlay.of(context).addToast(
                    AdwToast(title: Text(l10n.boxedEntrySuffixTriggered)),
                  );
                },
                child: const Icon(
                  AdwIcons.edit_copy_symbolic,
                  size: 16,
                ),
              ),
            ),
            AdwPasswordEntryRow(
              title: Text(l10n.boxedPasswordEntry),
              editIcon: const Icon(AdwIcons.document_edit_symbolic, size: 16),
              revealIcon: const Icon(AdwIcons.view_reveal_symbolic, size: 16),
              concealIcon: const Icon(AdwIcons.view_conceal_symbolic, size: 16),
            ),
          ],
        ),
        AdwPreferencesGroup(
          title: Text(l10n.boxedSpinRows),
          children: [
            AdwSpinRow(
              title: Text(l10n.boxedSpinRow),
              value: _spinValue,
              min: 0,
              max: 100,
              step: 1,
              onChanged: (val) => setState(() => _spinValue = val),
            ),
          ],
        ),
        AdwPreferencesGroup(
          title: Text(l10n.boxedSwitchRows),
          children: [
            AdwSwitchRow(
              title: Text(l10n.boxedSwitchRow),
              value: _switchRowValue,
              onChanged: (val) => setState(() => _switchRowValue = val),
            ),
          ],
        ),
        AdwPreferencesGroup(
          title: Text(l10n.boxedComboRows),
          children: [
            AdwComboRow<String>(
              title: Text(l10n.boxedComboRow),
              items: const ['Foo', 'Bar', 'Baz'],
              selectedItem: _selectedComboOption,
              onSelected: (val) => setState(() => _selectedComboOption = val),
            ),
            AdwComboRow<String>(
              title: Text(l10n.boxedEnumComboRow),
              subtitle: Text(l10n.boxedEnumComboSubtitle),
              enableSearch: true,
              items: const [
                'unknown',
                'custom',
                'gpl-2-0',
                'gpl-3-0',
                'lgpl-2-1',
                'lgpl-3-0',
                'bsd',
                'mit-x11',
                'artistic',
                'gpl-2-0-only',
                'gpl-2-0-or-later',
                'gpl-3-0-only',
                'gpl-3-0-or-later',
                'lgpl-2-1-only',
                'lgpl-2-1-or-later',
                'bsd-3-clause',
                'apache-2-0',
                'mpl-2-0',
              ],
              selectedItem: _selectedEnumComboOption,
              onSelected: (val) =>
                  setState(() => _selectedEnumComboOption = val),
            ),
          ],
        ),
        AdwPreferencesGroup(
          title: const Text('Expander Rows'),
          children: [
            const AdwExpanderRow(
              title: Text('Expander Row'),
              children: [
                AdwActionRow(title: Text('A Nested Row')),
                AdwActionRow(title: Text('Another Nested Row')),
              ],
            ),
            AdwExpanderRow(
              title: const Text('Expander Row With an Action'),
              suffix: AdwButton.flat(
                padding: const EdgeInsets.all(6),
                onPressed: () {
                  AdwToastOverlay.of(context).addToast(
                    const AdwToast(title: Text('Expander action triggered')),
                  );
                },
                child: const Icon(
                  AdwIcons.edit_copy_symbolic,
                  size: 16,
                ),
              ),
              children: const [
                AdwActionRow(title: Text('A Nested Row')),
                AdwActionRow(title: Text('Another Nested Row')),
              ],
            ),
            const AdwExpanderRow(
              title: Text('Toggleable Expander Row'),
              showEnableSwitch: true,
              enabled: false,
              children: [
                AdwActionRow(title: Text('A Nested Row')),
                AdwActionRow(title: Text('Another Nested Row')),
              ],
            ),
          ],
        ),
        const AdwPreferencesGroup(
          title: Text('Property Rows'),
          children: [
            AdwActionRow.property(
              title: Text('Property Row'),
              subtitle: Text('Value'),
            ),
          ],
        ),
        AdwPreferencesGroup(
          title: const Text('Groups With Suffix'),
          headerSuffix: AdwButton.flat(
            onPressed: () => _showToast(context, 'Group suffix clicked'),
            child: const AdwButtonContent(
              icon: Icon(AdwIcons.list_add_symbolic, size: 16),
              label: 'Suffix',
            ),
          ),
          children: const [
            AdwActionRow(
              title: Text('Groups Can Have a Header Suffix'),
            ),
          ],
        ),
        AdwPreferencesGroup(
          title: const Text('Button Rows'),
          separated: true,
          separatedSpacing: 14.0,
          children: [
            AdwButtonRow(
              startIcon: const Icon(AdwIcons.list_add_symbolic, size: 16),
              title: const Text('Add Input Source'),
              onPressed: () {
                AdwToastOverlay.of(context).addToast(
                  const AdwToast(title: Text('Add Input Source')),
                );
              },
            ),
            AdwButtonRow(
              title: const Text('Add Calendar'),
              endIcon: const Icon(AdwIcons.go_next_symbolic, size: 16),
              onPressed: () {
                AdwToastOverlay.of(context).addToast(
                  const AdwToast(title: Text('Add Calendar')),
                );
              },
            ),
            AdwButtonRow.destructive(
              title: const Text('Delete Event'),
              onPressed: () {
                AdwToastOverlay.of(context).addToast(
                  const AdwToast(title: Text('Delete Event')),
                );
              },
            ),
            AdwButtonRow.suggested(
              title: const Text('Search'),
              onPressed: () {
                AdwToastOverlay.of(context).addToast(
                  const AdwToast(title: Text('Search')),
                );
              },
            ),
          ],
        ),
      ],
    );
  }
}
