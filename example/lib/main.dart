import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:libadwaitter/libadwaitter.dart';

import 'app/demo_window.dart';
import 'l10n/generated/app_localizations.dart';

void main() {
  if (AdwSystemIcons.isSupported) {
    AdwIcon.systemResolver = (
      context,
      iconName, {
      size,
      color,
      required fallback,
    }) {
      return AdwIconBridge.resolveByXdgName(
        context,
        iconName,
        size: size,
        color: color,
        fallback: fallback,
      );
    };
    AdwWindowControlButton.iconResolver = (
      context,
      iconName, {
      required size,
      required color,
      required fallback,
    }) {
      return AdwIconBridge.resolveByXdgName(
        context,
        iconName,
        size: size,
        color: color,
        fallback: fallback,
      );
    };
  }
  runApp(const AdwaitaDemoApplication());
}

class AdwaitaDemoApplication extends StatefulWidget {
  const AdwaitaDemoApplication({super.key});

  @override
  State<AdwaitaDemoApplication> createState() => _AdwaitaDemoApplicationState();
}

class _AdwaitaDemoApplicationState extends State<AdwaitaDemoApplication> {
  AdwThemeMode _themeMode = AdwThemeMode.system;
  AdwAccentColor? _accentColor;

  void _setThemeMode(AdwThemeMode mode) {
    setState(() {
      _themeMode = mode;
    });
  }

  void _changeAccent(AdwAccentColor? color) {
    setState(() {
      _accentColor = color;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AdwApplication(
      title: 'Adwaitter Demo',
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      localeListResolutionCallback: (locales, supportedLocales) {
        if (locales != null) {
          for (final locale in locales) {
            if (locale.languageCode == 'es') return const Locale('es');
            if (locale.languageCode == 'en') return const Locale('en');
          }
        }
        return const Locale('en');
      },
      themeMode: _themeMode,
      accentColor: _accentColor,
      home: AdwaitaDemoWindow(
        currentThemeMode: _themeMode,
        currentAccent: _accentColor,
        onThemeModeChanged: _setThemeMode,
        onAccentChanged: _changeAccent,
      ),
    );
  }
}
