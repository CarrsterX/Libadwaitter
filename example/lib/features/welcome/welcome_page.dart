import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../app/adwaitter_logo.dart';
import '../../l10n/generated/app_localizations.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdwStatusPage(
      icon: const AdwaitterSymbolicLogo(size: 128, strokeWidth: 1.1),
      title: Text(l10n.welcomeTitle),
      description: Text(l10n.welcomeDescription),
    );
  }
}

