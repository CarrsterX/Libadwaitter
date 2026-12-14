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
              otherAppsTitle: 'Inspired by',
              onOpenUrl: (url) => AdwPortal.openUri(url),
              otherApps: const [
                AdwAboutOtherApp(
                  appId: 'dev.flutter.Flutter',
                  name: 'Flutter',
                  summary: 'Build apps for any screen',
                  icon: FlutterLogo(size: 32),
                  url: 'https://flutter.dev',
                ),
                AdwAboutOtherApp(
                  appId: 'org.gnome.Adwaita1.Demo',
                  name: 'Libadwaita',
                  summary: 'Building blocks for modern GNOME apps',
                  icon: LibadwaitaAppLogo(size: 32),
                  url: 'https://gnome.pages.gitlab.gnome.org/libadwaita/',
                ),
              ],
            );
          },
          child: const Text('Run Demo'),
        ),
      ),
    );
  }
}
