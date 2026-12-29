import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../app/adwaitter_logo.dart';
import '../../demo_icons.dart';
import '../../l10n/generated/app_localizations.dart';

class AboutDialogPage extends StatelessWidget {
  const AboutDialogPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwStatusPage(
      icon: const DemoWidgetIcon(DemoIconType.aboutDialog, size: 128),
      title: Text(l10n.pageAboutDialog),
      description: Text(l10n.aboutDialogDesc),
      child: Center(
        child: AdwButton.pill(
          onPressed: () {
            showAdwAboutDialog(
              context: context,
              applicationIcon: const AdwaitterAppLogo(size: 140),
              applicationName: 'Adwaitter',
              developerName: 'Claudio Carrasco',
              version: '1.2.3',
              releaseNotesVersion: '1.2.0',
              releaseNotes: l10n.aboutDialogReleaseNotes,
              comments: l10n.aboutDialogComments,
              website: 'https://example.org',
              issueUrl: 'https://example.org',
              supportUrl: 'https://example.org',
              copyright: '© 2026 Claudio Carrasco',
              license: 'GNU Lesser General Public License v2.1',
              developers: const ['Claudio Carrasco <claudio@example.com>'],
              artists: const ['GNOME Design Team'],
              translatorCredits: 'GNOME Translation Project',
              links: [
                AdwAboutLink(
                  title: l10n.aboutDialogDocs,
                  url:
                      'https://gnome.pages.gitlab.gnome.org/libadwaita/doc/main/class.AboutDialog.html',
                ),
              ],
              legalSections: [
                AdwAboutLegalSection(
                  title: l10n.aboutDialogFonts,
                  license: l10n.aboutDialogFontsLicense,
                ),
              ],
              acknowledgements: [
                AdwAboutAcknowledgement(
                  title: l10n.aboutSpecialThanks,
                  people: [l10n.aboutDialogMyCat],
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
          },
          child: Text(l10n.aboutDialogRunDemo),
        ),
      ),
    );
  }
}
