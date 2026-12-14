import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

class SpinnerPage extends StatelessWidget {
  const SpinnerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = AdwTheme.of(context);
    return AdwStatusPage(
      icon: const AdwSpinner(size: 64),
      title: Text(
        l10n.pageSpinner,
        style: theme.typography.title2,
      ),
      description: Text(l10n.spinnerDesc),
    );
  }
}
