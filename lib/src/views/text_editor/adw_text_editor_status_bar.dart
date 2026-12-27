import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_text_editor_config.dart';
import 'adw_text_editor_controller.dart';
import 'adw_text_editor_scope.dart';

/// Atomic compact bottom status bar for [AdwTextEditorView].
///
/// {@category Universal Views}
class AdwTextEditorStatusBar extends StatelessWidget {
  final AdwTextEditorController? controller;
  final AdwTextEditorConfig? config;

  const AdwTextEditorStatusBar({
    super.key,
    this.controller,
    this.config,
  });

  @override
  Widget build(BuildContext context) {
    final scope = AdwTextEditorScope.maybeOf(context);
    final effectiveController = controller ?? scope!.controller;
    final effectiveConfig =
        config ?? scope?.config ?? const AdwTextEditorConfig();

    return ListenableBuilder(
      listenable: effectiveController,
      builder: (context, _) {
        final activeTab = effectiveController.activeTab;
        if (activeTab == null) return const SizedBox.shrink();

        return ListenableBuilder(
          listenable: activeTab,
          builder: (context, _) {
            final theme = AdwTheme.of(context);
            final pos = activeTab.cursorPosition;
            final indentLabel =
                (effectiveConfig.labels.indentationLabelBuilder ??
                    (useSpaces, tabWidth) =>
                        useSpaces ? 'Spaces: $tabWidth' : 'Tabs: $tabWidth')(
              effectiveConfig.insertSpacesInsteadOfTabs,
              effectiveConfig.tabWidth,
            );
            final cursorLabel =
                (effectiveConfig.labels.cursorPositionLabelBuilder ??
                    (line, column) => 'Ln $line, Col $column')(
              pos.line,
              pos.column,
            );

            return Container(
              height: 28.0,
              padding: const EdgeInsets.symmetric(horizontal: 12.0),
              decoration: BoxDecoration(
                color: theme.colors.headerBarBackground,
                border: Border(
                  top: BorderSide(color: theme.colors.borderColor, width: 1.0),
                ),
              ),
              child: Row(
                children: [
                  Text(
                    cursorLabel,
                    style: theme.typography.caption.copyWith(
                      color: theme.colors.secondaryForeground,
                    ),
                  ),
                  const SizedBox(width: 16.0),
                  Text(
                    indentLabel,
                    style: theme.typography.caption.copyWith(
                      color: theme.colors.secondaryForeground,
                    ),
                  ),
                  const Spacer(),
                  if (activeTab.isModified) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6.0,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colors.accentColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(4.0),
                      ),
                      child: Text(
                        effectiveConfig.labels.modifiedLabel,
                        style: theme.typography.caption.copyWith(
                          color: theme.colors.accentColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 11.0,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10.0),
                  ],
                  Text(
                    'UTF-8',
                    style: theme.typography.caption.copyWith(
                      color: theme.colors.secondaryForeground,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
