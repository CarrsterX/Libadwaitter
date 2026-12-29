import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

/// Displays the demo Preferences modal (`AdwDemoPreferencesDialog`) matching
/// `adw-demo-preferences-dialog.ui` / `adw-demo-preferences-dialog.c`.
Future<void> showAdwDemoPreferencesDialog(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return showAdwPreferencesDialog<void>(
    context: context,
    searchPlaceholder: l10n.prefsSearchPlaceholder,
    contentWidth: 640,
    contentHeight: 920,
    pages: [
      AdwPreferencesDialogPage(
        title: l10n.prefsPageLayout,
        icon: const AdwPreferencesLayoutIcon(size: 16),
        description: Text(l10n.prefsPageLayoutDesc),
        banner: AdwBanner(
          title: Text(l10n.prefsPageLayoutBanner),
          revealed: true,
        ),
        children: [
          AdwPreferencesGroup(
            title: Text(l10n.prefsGroupPages),
            description: Text(l10n.prefsGroupPagesDesc),
            children: [
              AdwActionRow(
                title: Text(l10n.prefsPageLayout),
                isActivatable: false,
              ),
              AdwActionRow(
                title: Text(l10n.prefsPageSearch),
                isActivatable: false,
              ),
            ],
          ),
          AdwPreferencesGroup(
            title: Text(l10n.prefsGroupGroups),
            description: Text(l10n.prefsGroupGroupsDesc),
            children: [
              AdwActionRow(
                title: Text(l10n.prefsUntitledGroup),
                isActivatable: false,
              ),
              AdwActionRow(
                title: Text(l10n.prefsGroupPages),
                isActivatable: false,
              ),
              AdwActionRow(
                title: Text(l10n.prefsGroupGroups),
                isActivatable: false,
              ),
              AdwActionRow(
                title: Text(l10n.prefsGroupPreferences),
                isActivatable: false,
              ),
            ],
          ),
          Builder(
            builder: (groupContext) {
              final theme = AdwTheme.of(groupContext);
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AdwPreferencesGroup(
                    title: Text(l10n.prefsGroupPreferences),
                    children: [
                      AdwActionRow(
                        title: Text(l10n.prefsRowAppended),
                        isActivatable: false,
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      l10n.prefsOtherWidgets,
                      overflow: TextOverflow.ellipsis,
                      style: theme.typography.body.copyWith(
                        color: theme.colors.secondaryForeground,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          AdwPreferencesGroup(
            title: Text(l10n.prefsGroupToasts),
            children: [
              Builder(
                builder: (rowContext) => AdwActionRow(
                  title: Text(l10n.prefsShowToast),
                  isActivatable: false,
                  trailing: AdwButton(
                    onPressed: () {
                      AdwPreferencesDialogScope.maybeOf(rowContext)?.addToast(
                        AdwToast(title: Text(l10n.prefsExampleToast)),
                      );
                    },
                    child: Text(l10n.prefsShow),
                  ),
                ),
              ),
            ],
          ),
          Builder(
            builder: (subpageContext) => AdwPreferencesGroup(
              title: Text(l10n.prefsGroupSubpages),
              description: Text(l10n.prefsGroupSubpagesDesc),
              children: [
                AdwActionRow(
                  title: Text(l10n.prefsOpenSubpage),
                  trailing: const AdwIcon(AdwIcons.go_next_symbolic, size: 16),
                  onPressed: () => _pushSubpage1(subpageContext),
                ),
                AdwActionRow(
                  title: Text(l10n.prefsOpenAnotherSubpage),
                  trailing: const AdwIcon(AdwIcons.go_next_symbolic, size: 16),
                  onPressed: () => _pushSubpage2(subpageContext),
                ),
              ],
            ),
          ),
        ],
      ),
      AdwPreferencesDialogPage(
        title: l10n.prefsPageSearch,
        icon: const AdwIcon(AdwIcons.edit_find_symbolic, size: 16),
        children: [
          AdwPreferencesGroup(
            title: Text(l10n.prefsGroupSearching),
            description: Text(l10n.prefsGroupSearchingDesc),
            children: [
              AdwActionRow(
                title: Text(l10n.prefsSearchActivateButton),
                isActivatable: false,
              ),
              const Padding(
                padding: EdgeInsets.all(12),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AdwShortcutLabel(accelerator: '<ctrl>f'),
                ),
              ),
              AdwActionRow(
                title: Text(l10n.prefsSearchTypeDirectly),
                isActivatable: false,
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

void _pushSubpage1(BuildContext context) {
  final scope = AdwPreferencesDialogScope.maybeOf(context);
  if (scope == null) return;
  final l10n = AppLocalizations.of(context)!;
  scope.pushSubpage(
    AdwNavigationPage(
      title: l10n.prefsSubpageTitle,
      child: AdwToolbarView(
        topBar: const AdwHeaderBar(isFlat: true),
        content: AdwStatusPage(
          title: Text(l10n.prefsThisIsSubpage),
          child: Builder(
            builder: (subpageContext) => AdwButton.pill(
              onPressed: () => _pushSubpage2(subpageContext),
              child: Text(
                AppLocalizations.of(subpageContext)!.prefsOpenAnotherSubpage,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void _pushSubpage2(BuildContext context) {
  final scope = AdwPreferencesDialogScope.maybeOf(context);
  if (scope == null) return;
  final l10n = AppLocalizations.of(context)!;
  scope.pushSubpage(
    AdwNavigationPage(
      title: l10n.prefsAnotherSubpageTitle,
      child: AdwToolbarView(
        topBar: const AdwHeaderBar(isFlat: true),
        content: AdwStatusPage(
          title: Text(l10n.prefsThisIsAnotherSubpage),
        ),
      ),
    ),
  );
}
