import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../l10n/generated/app_localizations.dart';
import 'adwaitter_logo.dart';

void showDemoShortcutsDialog(BuildContext dialogContext) {
  final l10n = AppLocalizations.of(dialogContext)!;
  showAdwShortcutsDialog(
    context: dialogContext,
    searchPlaceholder: l10n.shortcutsSearchPlaceholder,
    sections: [
      AdwShortcutsSection(
        title: l10n.shortcutsSectionGeneral,
        items: [
          AdwShortcutsItem(
            title: l10n.shortcutsOpenMenu,
            accelerator: 'F10',
          ),
          AdwShortcutsItem(
            title: l10n.shortcutsPreferences,
            accelerator: '<Control>comma',
          ),
          AdwShortcutsItem(
            title: l10n.shortcutsKeyboardShortcuts,
            accelerator: '<Control>question',
          ),
          AdwShortcutsItem(
            title: l10n.shortcutsCloseWindow,
            accelerator: '<Control>W',
          ),
          AdwShortcutsItem(
            title: l10n.shortcutsQuit,
            accelerator: '<Control>Q',
          ),
        ],
      ),
      AdwShortcutsSection(
        title: l10n.shortcutsSectionTabView,
        items: [
          AdwShortcutsItem(
            title: l10n.shortcutsNewTab,
            accelerator: '<Control>T',
          ),
          AdwShortcutsItem(
            title: l10n.shortcutsNewWindow,
            accelerator: '<Control>N',
          ),
          AdwShortcutsItem(
            title: l10n.shortcutsCloseTab,
            accelerator: '<Control>W',
          ),
        ],
      ),
      AdwShortcutsSection(
        items: [
          AdwShortcutsItem(
            title: l10n.shortcutsPreviousTab,
            accelerator: '<Shift><Ctrl>Tab <Ctrl>Page_Up',
          ),
          AdwShortcutsItem(
            title: l10n.shortcutsNextTab,
            accelerator: '<Ctrl>Tab <Ctrl>Page_Down',
          ),
          AdwShortcutsItem(
            title: l10n.shortcutsFirstTab,
            accelerator: '<Ctrl>Home',
          ),
          AdwShortcutsItem(
            title: l10n.shortcutsLastTab,
            accelerator: '<Ctrl>End',
          ),
        ],
      ),
      AdwShortcutsSection(
        items: [
          AdwShortcutsItem(
            title: l10n.shortcutsMoveTabLeft,
            accelerator: '<Shift><Ctrl>Page_Up',
            direction: TextDirection.ltr,
          ),
          AdwShortcutsItem(
            title: l10n.shortcutsMoveTabRight,
            accelerator: '<Shift><Ctrl>Page_Down',
            direction: TextDirection.ltr,
          ),
          AdwShortcutsItem(
            title: l10n.shortcutsMoveTabRight,
            accelerator: '<Shift><Ctrl>Page_Up',
            direction: TextDirection.rtl,
          ),
          AdwShortcutsItem(
            title: l10n.shortcutsMoveTabLeft,
            accelerator: '<Shift><Ctrl>Page_Down',
            direction: TextDirection.rtl,
          ),
        ],
      ),
      AdwShortcutsSection(
        items: [
          AdwShortcutsItem(
            title: l10n.shortcutsSwitchTab1to9,
            accelerator: '<Alt>1...9',
          ),
          AdwShortcutsItem(
            title: l10n.shortcutsSwitchTab10,
            accelerator: '<Alt>0',
          ),
        ],
      ),
    ],
  );
}

void showDemoAboutAppDialog(BuildContext dialogContext) {
  final l10n = AppLocalizations.of(dialogContext)!;
  showAdwAboutDialog(
    context: dialogContext,
    applicationIcon: const AdwaitterAppLogo(size: 140),
    applicationName: l10n.appTitle,
    developerName: 'Claudio Carrasco',
    version: const String.fromEnvironment(
      'APP_VERSION',
      defaultValue: '1.0.0-alpha',
    ),
    comments: l10n.aboutComments,
    website: 'https://github.com/CarrsterX/Libadwaitter',
    issueUrl: 'https://github.com/CarrsterX/Libadwaitter/issues',
    copyright: '© 2026 Claudio Carrasco',
    license: 'BSD 3-Clause License',
    developers: const ['Claudio Carrasco'],
    artists: const ['GNOME Design Team'],
    acknowledgements: [
      AdwAboutAcknowledgement(
        title: l10n.aboutSpecialThanks,
        people: const ['Flutter Team', 'Dart Team'],
      ),
    ],
    otherAppsTitle: l10n.aboutInspiredBy,
    labels: AdwAboutDialogLabels(
      copiedToClipboardLabel: l10n.aboutCopiedToClipboard,
      detailsLabel: l10n.aboutDetails,
      supportQuestionsLabel: l10n.aboutSupportQuestions,
      reportIssueLabel: l10n.aboutReportIssue,
      creditsLabel: l10n.aboutCredits,
      legalLabel: l10n.aboutLegal,
      acknowledgementsLabel: l10n.aboutAcknowledgements,
      otherAppsLabel: l10n.aboutOtherApps,
      websiteLabel: l10n.aboutWebsite,
      developedByLabel: l10n.aboutDevelopedBy,
      artworkByLabel: l10n.aboutArtworkBy,
      translatedByLabel: l10n.aboutTranslatedBy,
      legalNoWarrantyPrefix: l10n.aboutLegalNoWarrantyPrefix,
      legalNoWarrantySuffix: l10n.aboutLegalNoWarrantySuffix,
      whatsNewLabel: l10n.aboutWhatsNew,
    ),
    onOpenUrl: (url) => AdwPortal.openUri(url),
    otherApps: [
      AdwAboutOtherApp(
        appId: 'dev.flutter.Flutter',
        name: 'Flutter',
        summary: l10n.aboutFlutterSummary,
        icon: const FlutterLogo(size: 32),
        url: 'https://flutter.dev',
      ),
      AdwAboutOtherApp(
        appId: 'org.gnome.Adwaita1.Demo',
        name: 'Libadwaita',
        summary: l10n.aboutLibadwaitaSummary,
        icon: const LibadwaitaAppLogo(size: 32),
        url: 'https://gnome.pages.gitlab.gnome.org/libadwaita/',
      ),
    ],
  );
}
