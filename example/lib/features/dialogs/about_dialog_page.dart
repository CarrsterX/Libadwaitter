import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../app/adwaitter_logo.dart';

class AboutDialogPage extends StatelessWidget {
  const AboutDialogPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AdwStatusPage(
      title: const Text('About Dialog'),
      description: const Text('A dialog showing information about an app.'),
      child: Center(
        child: AdwButton.pill(
          onPressed: () => _showExampleAboutDialog(context),
          child: const Text('Open About Dialog'),
        ),
      ),
    );
  }

  void _showExampleAboutDialog(BuildContext context) {
    showAdwAboutDialog(
      context: context,
      applicationIcon: const AdwaitterAppLogo(size: 140),
      applicationName: 'Example App',
      developerName: 'Example Developer',
      version: '1.2.3',
      comments: 'A brief description of the example application.',
      website: 'https://github.com/CarrsterX/Libadwaitter',
      issueUrl: 'https://github.com/CarrsterX/Libadwaitter/issues',
      copyright: '© 2026 Example Developer',
      license: 'GPL-3.0-or-later',
      developers: const [
        'Alice Example',
        'Bob Contributor',
      ],
      artists: const [
        'GNOME Art Team',
      ],
      acknowledgements: const [
        AdwAboutAcknowledgement(
          title: 'Supported by',
          people: ['GNOME Foundation', 'Flutter Community'],
        ),
      ],
      legalSections: const [
        AdwAboutLegalSection(
          title: 'Additional Component',
          copyright: '© 2025 Third Party Author',
          license: 'MIT License',
        ),
      ],
      releaseNotes:
          '<p>Version 1.2.3 brings major improvements:</p>'
          '<ul>'
          '<li>Adaptive mobile &amp; desktop layout</li>'
          '<li>Complete GNOME HIG typography</li>'
          '<li>Full keyboard navigation support</li>'
          '</ul>',
      onOpenUrl: (url) => AdwPortal.openUri(url),
    );
  }
}
