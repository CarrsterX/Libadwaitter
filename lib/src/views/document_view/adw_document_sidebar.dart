import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_document_view_config.dart';
import 'adw_document_view_controller.dart';
import 'adw_document_view_scope.dart';

/// Atomic sidebar for [AdwDocumentView] showing the document list (when
/// multiple documents are loaded) and the Table of Contents outline.
class AdwDocumentSidebar extends StatelessWidget {
  final AdwDocumentViewController? controller;
  final AdwDocumentViewConfig? config;
  final ValueChanged<String>? onSelectHeading;
  final bool showCloseButton;

  const AdwDocumentSidebar({
    super.key,
    this.controller,
    this.config,
    this.onSelectHeading,
    this.showCloseButton = false,
  });

  @override
  Widget build(BuildContext context) {
    final scope = AdwDocumentViewScope.maybeOf(context);
    final effectiveController = controller ?? scope!.controller;
    final effectiveConfig =
        config ?? scope?.config ?? const AdwDocumentViewConfig();
    final theme = AdwTheme.of(context);

    return ListenableBuilder(
      listenable: effectiveController,
      builder: (context, _) {
        final docs = effectiveController.documents;
        final headings = effectiveController.headings;
        final activeHeadingId = effectiveController.activeHeadingId;

        final body = SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (docs.length > 1) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    effectiveConfig.labels.documentsTitle,
                    style: theme.typography.sectionTitle,
                  ),
                ),
                for (var i = 0; i < docs.length; i++)
                  _SidebarItemButton(
                    leading: effectiveConfig.icons.resolveDocument(
                      context,
                      size: 15,
                    ),
                    label: docs[i].title,
                    selected: i == effectiveController.currentIndex,
                    onPressed: () => effectiveController.selectDocument(i),
                  ),
                if (effectiveConfig.showOutline) const SizedBox(height: 16),
              ],
              if (effectiveConfig.showOutline) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 6),
                  child: Text(
                    effectiveConfig.labels.outlineTitle,
                    style: theme.typography.sectionTitle,
                  ),
                ),
                if (headings.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Text(
                      effectiveConfig.labels.noOutline,
                      style: theme.typography.caption.copyWith(
                        color: theme.colors.windowForeground.withValues(
                          alpha: 0.6,
                        ),
                      ),
                    ),
                  )
                else
                  for (final heading in headings)
                    _SidebarItemButton(
                      indent: (heading.level - 1).clamp(0, 4) * 12.0,
                      label: heading.title,
                      selected: heading.id == activeHeadingId,
                      onPressed: () {
                        effectiveController.setActiveHeading(heading.id);
                        onSelectHeading?.call(heading.id);
                      },
                    ),
              ],
            ],
          ),
        );

        if (!showCloseButton) {
          return body;
        }

        return Column(
          children: [
            SizedBox(
              height: 46,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        effectiveConfig.labels.outlineTitle,
                        style: theme.typography.title4,
                      ),
                    ),
                    AdwButton.flat(
                      padding: const EdgeInsets.all(6),
                      onPressed: () => effectiveController.setShowSidebar(false),
                      child: effectiveConfig.icons.resolveClose(context),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: body),
          ],
        );
      },
    );
  }
}

class _SidebarItemButton extends StatelessWidget {
  final Widget? leading;
  final String label;
  final bool selected;
  final double indent;
  final VoidCallback onPressed;

  const _SidebarItemButton({
    this.leading,
    required this.label,
    required this.selected,
    this.indent = 0.0,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    return Padding(
      padding: EdgeInsets.only(left: indent, bottom: 2),
      child: AdwButton.flat(
        isChecked: selected,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        onPressed: onPressed,
        child: Row(
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.typography.body.copyWith(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected
                      ? theme.colors.accentColor
                      : theme.colors.windowForeground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
