import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import 'adwaitter_logo.dart';

void showDemoShortcutsDialog(BuildContext dialogContext) {
  showAdwShortcutsDialog(
    context: dialogContext,
    sections: const [
      AdwShortcutsSection(
        title: 'General',
        items: [
          AdwShortcutsItem(
            title: 'Open Menu',
            accelerator: 'F10',
          ),
          AdwShortcutsItem(
            title: 'Preferences',
            accelerator: '<Control>comma',
          ),
          AdwShortcutsItem(
            title: 'Keyboard Shortcuts',
            accelerator: '<Control>question',
          ),
          AdwShortcutsItem(
            title: 'Close Current Window',
            accelerator: '<Control>W',
          ),
          AdwShortcutsItem(
            title: 'Quit',
            accelerator: '<Control>Q',
          ),
        ],
      ),
      AdwShortcutsSection(
        title: 'Tab View',
        items: [
          AdwShortcutsItem(
            title: 'New Tab',
            accelerator: '<Control>T',
          ),
          AdwShortcutsItem(
            title: 'New Window',
            accelerator: '<Control>N',
          ),
          AdwShortcutsItem(
            title: 'Close Tab',
            accelerator: '<Control>W',
          ),
        ],
      ),
      AdwShortcutsSection(
        items: [
          AdwShortcutsItem(
            title: 'Previous Tab',
            accelerator: '<Shift><Ctrl>Tab <Ctrl>Page_Up',
          ),
          AdwShortcutsItem(
            title: 'Next Tab',
            accelerator: '<Ctrl>Tab <Ctrl>Page_Down',
          ),
          AdwShortcutsItem(
            title: 'First Tab',
            accelerator: '<Ctrl>Home',
          ),
          AdwShortcutsItem(
            title: 'Last Tab',
            accelerator: '<Ctrl>End',
          ),
        ],
      ),
      AdwShortcutsSection(
        items: [
          AdwShortcutsItem(
            title: 'Move Tab Left',
            accelerator: '<Shift><Ctrl>Page_Up',
            direction: TextDirection.ltr,
          ),
          AdwShortcutsItem(
            title: 'Move Tab Right',
            accelerator: '<Shift><Ctrl>Page_Down',
            direction: TextDirection.ltr,
          ),
          AdwShortcutsItem(
            title: 'Move Tab Right',
            accelerator: '<Shift><Ctrl>Page_Up',
            direction: TextDirection.rtl,
          ),
          AdwShortcutsItem(
            title: 'Move Tab Left',
            accelerator: '<Shift><Ctrl>Page_Down',
            direction: TextDirection.rtl,
          ),
        ],
      ),
      AdwShortcutsSection(
        items: [
          AdwShortcutsItem(
            title: 'Switch to Tab 1–9',
            accelerator: '<Alt>1...9',
          ),
          AdwShortcutsItem(
            title: 'Switch to Tab 10',
            accelerator: '<Alt>0',
          ),
        ],
      ),
    ],
  );
}

void showDemoAboutAppDialog(BuildContext dialogContext) {
  showAdwAboutDialog(
    context: dialogContext,
    applicationIcon: const AdwaitterAppLogo(size: 140),
    applicationName: 'Adwaitter Demo',
    developerName: 'Claudio Carrasco',
    version: const String.fromEnvironment(
      'APP_VERSION',
      defaultValue: '1.0.0-alpha',
    ),
    comments: 'Tour of the features in Adwaitter.',
    website: 'https://github.com/CarrsterX/Libadwaitter',
    issueUrl: 'https://github.com/CarrsterX/Libadwaitter/issues',
    copyright: '© 2026 Claudio Carrasco',
    license: 'BSD 3-Clause License',
    developers: const ['Claudio Carrasco'],
    artists: const ['GNOME Design Team'],
    acknowledgements: const [
      AdwAboutAcknowledgement(
        title: 'Special thanks to',
        people: ['Flutter Team', 'Dart Team'],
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
}
