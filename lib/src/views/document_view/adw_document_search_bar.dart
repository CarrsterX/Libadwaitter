import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_document_view_config.dart';
import 'adw_document_view_controller.dart';
import 'adw_document_view_scope.dart';

/// Collapsible search bar for [AdwDocumentView].
class AdwDocumentSearchBar extends StatefulWidget {
  final AdwDocumentViewController? controller;
  final AdwDocumentViewConfig? config;

  const AdwDocumentSearchBar({
    super.key,
    this.controller,
    this.config,
  });

  @override
  State<AdwDocumentSearchBar> createState() => _AdwDocumentSearchBarState();
}

class _AdwDocumentSearchBarState extends State<AdwDocumentSearchBar> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AdwDocumentViewScope.maybeOf(context);
    final effectiveController = widget.controller ?? scope!.controller;
    final effectiveConfig =
        widget.config ?? scope?.config ?? const AdwDocumentViewConfig();
    final theme = AdwTheme.of(context);

    return ListenableBuilder(
      listenable: effectiveController,
      builder: (context, _) {
        if (_textController.text != effectiveController.searchQuery) {
          _textController.text = effectiveController.searchQuery;
        }
        return AdwSearchBar(
          revealed: effectiveController.searchOpen,
          controller: _textController,
          focusNode: _focusNode,
          maxWidth: 560,
          placeholder: effectiveConfig.labels.searchPlaceholder,
          onChanged: effectiveController.setSearchQuery,
          onClose: () {
            _textController.clear();
            effectiveController.setSearchOpen(false);
          },
          trailing: effectiveController.searchQuery.isNotEmpty
              ? Text(
                  '${effectiveController.matchCount} ${effectiveConfig.labels.matchesLabel}',
                  style: theme.typography.caption.copyWith(
                    color: theme.colors.windowForeground.withValues(
                      alpha: 0.65,
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }
}
